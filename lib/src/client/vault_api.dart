import 'dart:async';
import 'dart:io';

import 'package:porelo_contracts_daemon/agents.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;

import '../wire/backend.dart';
import '../wire/limit_factors.dart';
import '../wire/daemon_exception.dart';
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
  Future<VaultState> credentials() async => VaultState.from(
    await _session.call(
      (transport) => contract.VaultClient(transport).credentials(const contract.CredentialsRequest()),
    ),
  );

  /// Each installed agent's sign-in state here, read from the vault once.
  Future<List<AgentSignIn>> agentSignIns() async {
    final said = await _session.call(
      (transport) => contract.AgentsClient(transport).agentSignIns(const contract.AgentSignInsRequest()),
    );
    return said.signIns.map(AgentSignIn.from).toList();
  }

  /// How long [agentSignInStart] may go unanswered: the machine answers once the login container runs, and the
  /// first sign-in on a machine builds its login image before that, for which the contract names no bound.
  static Duration get signInStartWithin => serviceWait(_signInStart);

  static const _signInStart = Duration(minutes: 15);

  /// Starts [agent]'s own login here, or answers the one that runs already: never a second. [force] signs in
  /// although the machine's own agent directory holds a sign-in; [remote] says the person reaches this machine from
  /// another one.
  ///
  /// **On a connection of its own, under [signInStartWithin] rather than the single call's deadline**, so a first
  /// sign-in is not cut off while the machine still builds its login image. Once [abandoned] completes, a start still
  /// waiting for a place gives it up and an open one's connection is closed, and it ends as [Disconnected]; the
  /// machine's own login goes on.
  Future<SignInStarted> agentSignInStart(String agent, {bool? force, bool? remote, Future<void>? abandoned}) async {
    try {
      return SignInStarted.from(
        await _session.call(
          (transport) =>
              contract.AgentsClient(transport)
                  .agentSignInStart(contract.AgentSignInStartRequest(agent: agent, force: force, remote: remote)),
          within: _signInStart,
          abandoned: abandoned,
          use: const RelayUse.stream(),
        ),
      );
    } on DaemonRefusal catch (refusal) {
      if (refusal.name == 'SignInRefused') throw SignInRefused(refusal);
      rethrow;
    }
  }

  /// How long [agentSignInWait] may go unanswered: the machine answers within 30 minutes, so a little past that.
  static Duration get signInWaitWithin => serviceWait(_signInWait);

  static const _signInWait = Duration(minutes: 31);

  /// Waits until [agent]'s sign-in here ends, and answers whether the vault holds its credential then: one reply,
  /// at once where none runs.
  ///
  /// **On a connection of its own, under [signInWaitWithin] rather than the single call's deadline**, and that
  /// connection is closed when the wait is left (the subscription canceled), which does not end the sign-in.
  Stream<SignInWaited> agentSignInWait(String agent) {
    final left = Completer<void>();
    final waited = StreamController<SignInWaited>();
    Future<void> wait() async {
      try {
        final said = await _session.call(
          (transport) =>
              contract.AgentsClient(transport).agentSignInWait(contract.AgentSignInWaitRequest(agent: agent)),
          within: _signInWait,
          abandoned: left.future,
          use: const RelayUse.stream(),
        );
        if (!left.isCompleted) waited.add(SignInWaited.from(said));
      } on Object catch (error) {
        if (!left.isCompleted) waited.addError(error);
      } finally {
        if (!left.isCompleted) await waited.close();
      }
    }

    waited.onListen = () => unawaited(wait());
    waited.onCancel = () {
      if (!left.isCompleted) left.complete();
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
    await _session.call(
      (transport) => contract.VaultClient(transport).credentialDeclare(
        contract.CredentialDeclareRequest(
          id: id,
          instance: instance.toWire(),
          exception: exception?.toWire(),
          holder: holder.toWire(),
          account: account,
          kind: kind,
          parameters: parameters,
          source: source,
          location: location,
          fromFile: fromFile,
          dryRun: dryRun,
        ),
      ),
    ),
  );

  /// Forgets the credential [id]. The secret stays where it is; the answer says what still holds it.
  Future<CredentialForgotten> credentialForget(String id) async => CredentialForgotten.from(
    await _session.call(
      (transport) => contract.VaultClient(transport).credentialForget(contract.CredentialForgetRequest(id: id)),
    ),
  );

  /// Removes the vault's entry [name] with its secret; `credential/<id>` only once its record is forgotten.
  Future<void> credentialRemove(String name) async => _session.call(
    (transport) => contract.VaultClient(transport).credentialRemove(contract.CredentialRemoveRequest(name: name)),
  );

  /// Which credential [need] would use, and whether it would work, without touching the network.
  Future<CredentialChecked> credentialCheck(CredentialNeed need) async => CredentialChecked.from(
    await _session.call(
      (transport) =>
          contract.VaultClient(transport).credentialCheck(contract.CredentialCheckRequest(need: need.toWire())),
    ),
  );

  /// The ssh keys the account already has on the machine, never with a value.
  Future<List<SshKey>> sshKeys() async {
    final said = await _session.call(
      (transport) => contract.VaultClient(transport).sshKeys(const contract.SshKeysRequest()),
    );
    return said.keys.map(SshKey.from).toList();
  }

  /// Shuts the vault.
  ///
  /// **There is deliberately no passphrase `Unlock`.** A daemon has no terminal to take a passphrase
  /// at, so it can shut the vault and never open it with one. A device that enrolled a keyslot opens
  /// it with a share instead — [unlockWithShare] — and the passphrase stays the recovery path at the
  /// machine.
  Future<Locked> lock() async => Locked.from(
    await _session.call((transport) => contract.VaultClient(transport).lock(const contract.LockRequest())),
  );

  /// Enrolls this device as a keyslot, sending its [share] once.
  ///
  /// The share is base64 of 32 random bytes, is sent here and in [unlockWithShare] only, and appears in no reply.
  Future<Enrolled> enrollDevice({required String name, required String share, required KeyslotStorage storage}) async =>
      Enrolled.from(
        await _session.call(
          (transport) =>
              contract.VaultClient(transport)
                  .enrollDevice(contract.EnrollDeviceRequest(name: name, share: share, storage: storage.name)),
        ),
      );

  /// Every credential that can open the vault. **Proposed for Porelo's keyslots.**
  Future<List<Keyslot>> keyslots() async {
    final said = await _session.call(
      (transport) => contract.VaultClient(transport).keyslots(const contract.KeyslotsRequest()),
    );
    return said.slots.map(Keyslot.from).toList();
  }

  /// Revokes one keyslot by [id]. **Proposed for Porelo's keyslots.**
  Future<Revoked> revokeKeyslot(String id) async => Revoked.from(
    await _session.call(
      (transport) => contract.VaultClient(transport).revokeKeyslot(contract.RevokeKeyslotRequest(id: id)),
    ),
  );

  /// Opens the vault with this device's [share], for [minutes] or the node's own bound.
  ///
  /// **As Porelo built it**: the share and an optional bound, and no keyslot id —
  /// the node finds the slot the share opens, so a device that lost its id still opens the vault.
  Future<UnlockedWithShare> unlockWithShare({required String share, int? minutes}) async => UnlockedWithShare.from(
    await _session.call(
      (transport) =>
          contract.VaultClient(transport)
              .unlockWithShare(contract.UnlockWithShareRequest(share: share, minutes: minutes)),
    ),
  );

  /// Imports the API key an agent already holds on the machine, for [provider] and stored under it.
  ///
  /// **No secret crosses this socket doing it**: the daemon reads the agent's own config file on
  /// its own disk, and only a name comes back. [agent] omitted means *the only one installed* —
  /// which is not the same as an empty string, and an empty string matches nothing. [provider] omitted means the one
  /// the agent answers, so an agent with keys for several has one alone taken over.
  Future<Imported> importCredential({String? agent, String? provider, String? configDirectory}) async => Imported.from(
    await _session.call(
      (transport) => contract.VaultClient(transport).importCredential(
        contract.ImportCredentialRequest(agent: agent, provider: provider, configDirectory: configDirectory),
      ),
    ),
  );

  /// The API keys this machine's installed agents hold, by name only. Not cheap: each agent is asked per provider.
  Future<List<ImportableCredential>> importableCredentials() async {
    final said = await _session.call(
      (transport) =>
          contract.VaultClient(transport).importableCredentials(const contract.ImportableCredentialsRequest()),
    );
    return said.rows.map(ImportableCredential.from).toList();
  }

  /// A one-use key on this host to seal a credential to.
  Future<CredentialReceiver> credentialReceiver() async => CredentialReceiver.from(
    await _session.call(
      (transport) => contract.VaultClient(transport).credentialReceiver(const contract.CredentialReceiverRequest()),
    ),
  );

  /// Seals one credential of this machine to a host's [key]: a vault entry by [name], or an agent's own sign-in.
  Future<SealedCredential> sealCredential({
    required String key,
    String? name,
    String? agent,
    String? provider,
    String? configDirectory,
  }) async => SealedCredential.from(
    await _session.call(
      (transport) => contract.VaultClient(transport).sealCredential(
        contract.SealCredentialRequest(
          key: key,
          name: name,
          agent: agent,
          provider: provider,
          configDirectory: configDirectory,
        ),
      ),
    ),
  );

  /// Opens what was sealed to this host's key and stores it under [name].
  Future<ReceivedCredential> receiveCredential({
    required String sealed,
    required String name,
    required String kind,
    required bool replace,
  }) async => ReceivedCredential.from(
    await _session.call(
      (transport) => contract.VaultClient(
        transport,
      ).receiveCredential(contract.ReceiveCredentialRequest(sealed: sealed, name: name, kind: kind, replace: replace)),
    ),
  );

  /// Keeps [identity] in this computer's vault for [host]. Without [replace], only one that adds repositories to what
  /// is kept is taken; anything else is [HostIdentityExists], and nothing changes.
  Future<void> hostIdentityKeep(String host, HostIdentity identity, {bool replace = false}) => _aboutIdentities(
    () => _session.call(
      (transport) => contract.VaultClient(transport)
          .hostIdentityKeep(contract.HostIdentityKeepRequest(host: host, identity: identity.wire, replace: replace)),
    ),
  );

  /// The whole identity the vault keeps for [host], private halves included: only for the moment it is handed to the
  /// host's setup.
  Future<HostIdentity> hostIdentityRead(String host) => _aboutIdentities(
    () async => HostIdentity.from(
      (await _session.call(
        (transport) => contract.VaultClient(transport).hostIdentityRead(contract.HostIdentityReadRequest(host: host)),
      )).identity,
    ),
  );

  /// What the vault keeps for [host], without any private half.
  Future<HostIdentityPublic> hostIdentityPublic(String host) => _aboutIdentities(
    () async => HostIdentityPublic.from(
      (await _session.call(
        (transport) =>
            contract.VaultClient(transport).hostIdentityPublic(contract.HostIdentityPublicRequest(host: host)),
      )).identity,
    ),
  );

  /// The hosts whose identity the vault keeps, sorted.
  Future<List<String>> hostIdentities() => _aboutIdentities(() async {
    final said = await _session.call(
      (transport) => contract.VaultClient(transport).hostIdentities(const contract.HostIdentitiesRequest()),
    );
    return said.hosts;
  });

  /// Says each way a call about an identity fails as its own [HostIdentityFailure]: only the vault's own word that it
  /// keeps none is ever read as none.
  static Future<T> _aboutIdentities<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on FeatureNotSupported {
      throw const HostIdentityUnsupported();
    } on UnreadableAnswer {
      // An answer that is no identity is refused as one, never taken for one or for none.
      throw const HostIdentityRefused(HostIdentityRefused.malformed, '');
    } on Disconnected catch (ex) {
      throw HostIdentityUnreached(ex.message);
    } on SocketException catch (ex) {
      throw HostIdentityUnreached(ex.message);
    } on FormatException {
      throw const HostIdentityRefused(HostIdentityRefused.malformed, '');
    } on DaemonRefusal catch (ex) {
      final host = ex.parameters['host'];
      throw switch (ex.name) {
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
