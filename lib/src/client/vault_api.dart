import 'dart:async';
import 'dart:io';

import '../wire/backend.dart';
import '../wire/limit_factors.dart';
import '../wire/varlink_connection.dart';
import '../wire/varlink_exception.dart';
import 'host_identity.dart';
import 'models.dart';
import 'porelo_session.dart';
import 'refusals.dart';

/// The vault and what is signed in: credentials, keyslots, sign-ins, host identities and SSH keys.
///
/// Every call goes over the one [PoreloSession] it was given, and none opens a session of its own.
class VaultApi {
  /// Constructor taking the session its calls go over.
  VaultApi(this._session);

  final PoreloSession _session;

  /// What the vault holds, without any of it.
  Future<VaultState> credentials() async => VaultState.from(await _session.call('Credentials'));

  /// Each installed agent's sign-in state here, read from the vault once.
  Future<List<AgentSignIn>> agentSignIns() async =>
      AgentSignIn.allIn(await _session.call('AgentSignIns', const <String, dynamic>{}));

  /// How long [agentSignInStart] may go unanswered: the machine answers once the login container runs, and the
  /// first sign-in on a machine builds its login image before that, for which the contract names no bound.
  static Duration get signInStartWithin => serviceWait(const Duration(minutes: 15));

  /// Starts [agent]'s own login here, or answers the one that runs already: never a second. [force] signs in
  /// although the machine's own agent directory holds a sign-in; [remote] says the person reaches this machine from
  /// another one.
  ///
  /// **On a connection of its own, under [signInStartWithin] rather than the single call's deadline**, so a first
  /// sign-in is not cut off while the machine still builds its login image. Once [abandoned] completes, a start still
  /// waiting for a place gives it up and an open one's connection is closed, and it ends as [VarlinkDisconnected]; the
  /// machine's own login goes on.
  Future<SignInStarted> agentSignInStart(String agent, {bool? force, bool? remote, Future<void>? abandoned}) async {
    VarlinkConnection? connection;
    var left = false;
    unawaited(
      abandoned?.then<void>((_) {
        left = true;
        final open = connection;
        connection = null;
        unawaited(open?.close());
      }, onError: (Object _) {}),
    );
    final opened = await _session.backend.open(use: const RelayUse.stream(), abandoned: abandoned);
    if (left) {
      await opened.close();
      throw VarlinkDisconnected(
        'The sign-in start to ${_session.backend.label} was no longer wanted.',
        reason: DisconnectionReason.noLongerWanted,
      );
    }
    connection = opened;
    try {
      return SignInStarted.from(
        await opened.call('${_session.interfaceName}.AgentSignInStart', <String, dynamic>{
          'agent': agent,
          'force': ?force,
          'remote': ?remote,
        }, signInStartWithin),
      );
    } on VarlinkException catch (refusal) {
      if (refusal.isMethodNotFound) throw const FeatureNotSupported('AgentSignInStart');
      if (refusal.simpleName == 'SignInRefused') throw SignInRefused(refusal);
      rethrow;
    } finally {
      connection = null;
      await opened.close();
    }
  }

  /// How long [agentSignInWait] may go unanswered: the machine answers within 30 minutes, so a little past that.
  static Duration get signInWaitWithin => serviceWait(const Duration(minutes: 31));

  /// Waits until [agent]'s sign-in here ends, and answers whether the vault holds its credential then: one reply,
  /// at once where none runs.
  ///
  /// **On a connection of its own, under [signInWaitWithin] rather than the single call's deadline**, and that
  /// connection is closed when the wait is left (the subscription canceled), which does not end the sign-in.
  Stream<SignInWaited> agentSignInWait(String agent) {
    final waited = StreamController<SignInWaited>();
    VarlinkConnection? connection;
    var left = false;
    final leaving = Completer<void>();
    waited.onListen = () => unawaited(() async {
      try {
        final opened = await _session.backend.open(use: const RelayUse.stream(), abandoned: leaving.future);
        if (left) return unawaited(opened.close());
        connection = opened;
        final reply = await opened.call('${_session.interfaceName}.AgentSignInWait', <String, dynamic>{
          'agent': agent,
        }, signInWaitWithin);
        if (!left) waited.add(SignInWaited.from(reply));
      } on VarlinkException catch (ex) {
        if (!left) waited.addError(ex.isMethodNotFound ? const FeatureNotSupported('AgentSignInWait') : ex);
      } on Object catch (ex) {
        if (!left) waited.addError(ex);
      } finally {
        await connection?.close();
        connection = null;
        if (!left) await waited.close();
      }
    }());
    waited.onCancel = () async {
      left = true;
      if (!leaving.isCompleted) leaving.complete();
      final open = connection;
      connection = null;
      await open?.close();
    };
    return waited.stream;
  }

  /// Records a credential this machine may use. **No secret crosses this socket**: the answer says
  /// what to run on the machine to store the value.
  ///
  /// A value already somewhere ([source] `AGENT`, `FILE`, `ENVIRONMENT`, or a vault entry already present) is
  /// recorded here; a value still to be stored records nothing and answers `MISSING_VALUE` with the command that
  /// writes record and secret together, so an account the system refuses leaves nothing behind.
  Future<CredentialDeclared> credentialDeclare({
    required String id,
    required CredentialInstance instance,
    CredentialException? exception,
    CredentialHolder holder = CredentialHolder.person,
    String? account,
    required String kind,
    Map<String, String>? parameters,
    String? source,
    String? location,
    String? fromFile,
    bool? dryRun,
  }) async => CredentialDeclared.from(
    await _session.call('CredentialDeclare', {
      'id': id,
      'instance': instance.toWire(),
      'exception': ?exception?.toWire(),
      'holder': holder.toWire(),
      'account': ?account,
      'kind': kind,
      'parameters': ?parameters,
      'source': ?source,
      'location': ?location,
      'fromFile': ?fromFile,
      'dryRun': ?dryRun,
    }),
  );

  /// Forgets the credential [id]. The secret stays where it is; the answer says what still holds it.
  Future<CredentialForgotten> credentialForget(String id) async =>
      CredentialForgotten.from(await _session.call('CredentialForget', {'id': id}));

  /// Which credential [need] would use, and whether it would work, without touching the network.
  Future<CredentialChecked> credentialCheck(CredentialNeed need) async =>
      CredentialChecked.from(await _session.call('CredentialCheck', {'need': need.toWire()}));

  /// The ssh keys the account already has on the machine, never with a value.
  Future<List<SshKey>> sshKeys() async {
    final keys = (await _session.call('SshKeys', const <String, dynamic>{}))['keys'];
    return keys is List ? keys.whereType<Map<String, dynamic>>().map(SshKey.from).toList() : const <SshKey>[];
  }

  /// Shuts the vault.
  ///
  /// **There is deliberately no passphrase `Unlock`.** A daemon has no terminal to take a passphrase
  /// at, so it can shut the vault and never open it with one. A device that enrolled a keyslot opens
  /// it with a share instead — [unlockWithShare] — and the passphrase stays the recovery path at the
  /// machine.
  Future<Locked> lock() async => Locked.from(await _session.call('Lock'));

  /// Enrolls this device as a keyslot, sending its [share] once.
  ///
  /// **Proposed for Porelo's keyslots, not on `Tasks1` yet**: until it is built, this answers
  /// [FeatureNotSupported]. The share is base64 of 32 random bytes, is sent here and in
  /// [unlockWithShare] only, and appears in no reply.
  Future<Enrolled> enrollDevice({required String name, required String share, required KeyslotStorage storage}) async =>
      Enrolled.from(await _session.call('EnrollDevice', {'name': name, 'share': share, 'storage': storage.name}));

  /// Every credential that can open the vault. **Proposed for Porelo's keyslots.**
  Future<List<Keyslot>> keyslots() async {
    final reply = await _session.call('Keyslots');
    final slots = reply['slots'];
    return slots is List ? slots.whereType<Map<String, dynamic>>().map(Keyslot.from).toList() : const <Keyslot>[];
  }

  /// Revokes one keyslot by [id]. **Proposed for Porelo's keyslots.**
  Future<Revoked> revokeKeyslot(String id) async => Revoked.from(await _session.call('RevokeKeyslot', {'id': id}));

  /// Opens the vault with this device's [share], for [minutes] or the node's own bound.
  ///
  /// **As Porelo built it**: the share and an optional bound, and no keyslot id —
  /// the node finds the slot the share opens, so a device that lost its id still opens the vault.
  Future<UnlockedWithShare> unlockWithShare({required String share, int? minutes}) async =>
      UnlockedWithShare.from(await _session.call('UnlockWithShare', {'share': share, 'minutes': ?minutes}));

  /// Imports a credential an agent already holds on the machine.
  ///
  /// **No secret crosses this socket doing it**: the daemon reads the agent's own config file on
  /// its own disk, and only a name comes back. [agent] omitted means *the only one installed* —
  /// which is not the same as an empty string, and an empty string matches nothing.
  Future<Imported> importCredential({String? agent, String? configDirectory}) async =>
      Imported.from(await _session.call('ImportCredential', {'agent': ?agent, 'configDirectory': ?configDirectory}));

  /// The sign-ins this machine's installed agents hold, by name only. Not cheap: each agent is asked per provider.
  Future<List<ImportableCredential>> importableCredentials() async {
    final rows = (await _session.call('ImportableCredentials', const <String, dynamic>{}))['rows'];
    return rows is List
        ? rows.whereType<Map<String, dynamic>>().map(ImportableCredential.from).toList()
        : const <ImportableCredential>[];
  }

  /// A one-use key on this host to seal a credential to.
  Future<CredentialReceiver> credentialReceiver() async =>
      CredentialReceiver.from(await _session.call('CredentialReceiver', const <String, dynamic>{}));

  /// Seals one credential of this machine to a host's [key]: a vault entry by [name], or an agent's own sign-in.
  Future<SealedCredential> sealCredential({
    required String key,
    String? name,
    String? agent,
    String? provider,
    String? configDirectory,
  }) async => SealedCredential.from(
    await _session.call('SealCredential', {
      'key': key,
      'name': ?name,
      'agent': ?agent,
      'provider': ?provider,
      'configDirectory': ?configDirectory,
    }),
  );

  /// Opens what was sealed to this host's key and stores it under [name].
  Future<ReceivedCredential> receiveCredential({
    required String sealed,
    required String name,
    required String kind,
    required bool replace,
  }) async => ReceivedCredential.from(
    await _session.call('ReceiveCredential', {'sealed': sealed, 'name': name, 'kind': kind, 'replace': replace}),
  );

  /// Keeps [identity] in this computer's vault for [host]. Without [replace], only one that adds repositories to what
  /// is kept is taken; anything else is [HostIdentityExists], and nothing changes.
  Future<void> hostIdentityKeep(String host, HostIdentity identity, {bool replace = false}) => _aboutIdentities(
    () => _session.call('HostIdentityKeep', {'host': host, 'identity': identity.wire, 'replace': replace}),
  );

  /// The whole identity the vault keeps for [host], private halves included: only for the moment it is handed to the
  /// host's setup.
  Future<HostIdentity> hostIdentityRead(String host) => _aboutIdentities(
    () async => HostIdentity.read((await _session.call('HostIdentityRead', {'host': host}))['identity']),
  );

  /// What the vault keeps for [host], without any private half.
  Future<HostIdentityPublic> hostIdentityPublic(String host) => _aboutIdentities(
    () async => HostIdentityPublic.read((await _session.call('HostIdentityPublic', {'host': host}))['identity']),
  );

  /// The hosts whose identity the vault keeps, sorted.
  Future<List<String>> hostIdentities() => _aboutIdentities(() async {
    final hosts = (await _session.call('HostIdentities', const <String, dynamic>{}))['hosts'];
    if (hosts is! List) throw const FormatException('HostIdentities answered no list');
    return hosts.whereType<String>().toList();
  });

  /// Says each way a call about an identity fails as its own [HostIdentityFailure]: only the vault's own word that it
  /// keeps none is ever read as none.
  static Future<T> _aboutIdentities<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on FeatureNotSupported {
      throw const HostIdentityUnsupported();
    } on VarlinkDisconnected catch (ex) {
      throw HostIdentityUnreached(ex.message);
    } on SocketException catch (ex) {
      throw HostIdentityUnreached(ex.message);
    } on FormatException {
      // An answer that is no identity is refused as one, never taken for one or for none.
      throw const HostIdentityRefused(HostIdentityRefused.malformed, '');
    } on VarlinkException catch (ex) {
      final host = ex.parameters['host'];
      throw switch (ex.simpleName) {
        'HostIdentityUnknown' => HostIdentityUnknown(host is String ? host : ''),
        'HostIdentityExists' => HostIdentityExists(host is String ? host : ''),
        'VaultLocked' => const HostIdentityVaultShut(),
        final name => HostIdentityRefused(name, switch (ex.parameters['parameter']) {
          final String field => field,
          _ => '',
        }),
      };
    }
  }
}
