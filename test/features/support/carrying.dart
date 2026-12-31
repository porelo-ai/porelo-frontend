import 'dart:async';
import 'dart:convert';

import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

import 'world.dart';

/// A machine that carries credentials, porelo to porelo, acting on what it is told.
///
/// As a host it makes one-use keys and stores what was sealed to a live one, which is then what its `Providers` reads
/// as authenticated; as this computer it seals an API key of its vault, or one its agents hold, to a host's key.
/// What it seals names only the key, the entry's name and its kind: a stand-in has no value to hide, and none to leak.
class CarryingFakeBackend extends FakeBackend implements CarryingBackend {
  /// Constructor taking what the machine has on it.
  CarryingFakeBackend(super.tasks);

  /// Keys it made and no receipt has ended yet.
  final Set<String> _liveKeys = <String>{};
  int _keysMade = 0;

  /// How often a key to receive with was asked for.
  int receiversAsked = 0;

  /// Hold its answer until completed: to the key asked for, to a seal and to a receipt.
  Completer<void>? receiverHeld;
  Completer<void>? sealHeld;
  Completer<void>? receiptHeld;

  /// Every seal asked of it, as asked: by vault name, or by agent and provider.
  final List<({String key, String? name, String? agent, String? provider})> sealsAsked =
      <({String key, String? name, String? agent, String? provider})>[];

  /// The identities its vault keeps, by host; a host answers [identityFailure] instead where one is set.
  final Map<String, HostIdentity> identitiesKept = <String, HostIdentity>{};

  /// What every identity call fails with, where set: a shut vault, an older Porelo, a dropped connection.
  HostIdentityFailure? identityFailure;

  /// Every identity kept, as asked: the host and whether it replaced.
  final List<({String host, bool replace})> identityKeepsAsked = <({String host, bool replace})>[];

  /// Every whole identity read, by host.
  final List<String> identityReadsAsked = <String>[];

  HostIdentity _kept(String host) {
    if (identityFailure case final failure?) throw failure;
    return identitiesKept[host] ?? (throw HostIdentityUnknown(host));
  }

  @override
  Future<void> hostIdentityKeep(String host, HostIdentity identity, {bool replace = false}) async {
    if (identityFailure case final failure?) throw failure;
    identityKeepsAsked.add((host: host, replace: replace));
    identitiesKept[host] = identity;
  }

  @override
  Future<HostIdentity> hostIdentityRead(String host) async {
    identityReadsAsked.add(host);
    return _kept(host);
  }

  @override
  Future<HostIdentityPublic> hostIdentityPublic(String host) async => HostIdentityPublic.from(_kept(host).wire);

  /// How often the list of kept identities was asked for.
  int identityListsAsked = 0;

  @override
  Future<List<String>> hostIdentities() async {
    identityListsAsked++;
    if (identityFailure case final failure?) throw failure;
    return identitiesKept.keys.toList()..sort();
  }

  /// The ids of the records it keeps as they came from another machine, and not as its own.
  final Set<String> brought = <String>{};

  /// Every receipt asked of it, by name and whether it replaces, in order.
  final List<({String name, bool replace})> receiptsAsked = <({String name, bool replace})>[];

  @override
  Future<CredentialReceiver> credentialReceiver() async {
    receiversAsked++;
    await receiverHeld?.future;
    if (!theStoreIs.readable) return const CredentialReceiver(outcome: 'VAULT_LOCKED', key: '', until: '');
    // Thirty-two bytes, as an X25519 public half is, and a different one each time.
    final key = base64.encode(List<int>.filled(32, ++_keysMade));
    _liveKeys.add(key);
    return CredentialReceiver(key: key, until: '2099-01-01T00:00:00Z');
  }

  @override
  Future<SealedCredential> sealCredential({
    required String key,
    String? name,
    String? agent,
    String? provider,
    String? configDirectory,
  }) async {
    sealsAsked.add((key: key, name: name, agent: agent, provider: provider));
    await sealHeld?.future;
    SealedCredential refused(String outcome, {String named = '', String detail = ''}) =>
        SealedCredential(outcome: outcome, sealed: '', name: named, kind: '', detail: detail);
    const signIn = 'Sign in on the machine it was meant for.';
    if (name != null && (agent != null || provider != null)) return refused('FAILED');
    if (_isNotAKey(key)) return refused('BAD_KEY', named: name ?? '');
    final String sealedName;
    final String kind;
    if (name != null) {
      if (!theStoreIs.readable) return refused('VAULT_LOCKED');
      // A provider's credential is found by the provider's name alone, never by its record's id.
      final kinds = kindsOf(name);
      if (kinds.isEmpty) return refused('NO_SUCH_ENTRY');
      // An API key goes before a sign-in kept beside it.
      if (!kinds.contains('api-key')) {
        return refused('SIGN_IN_INSTEAD', named: name, detail: signIn);
      }
      (sealedName, kind) = (name, 'api-key');
    } else {
      if (!theAgentsItHas.any((each) => each.name == agent)) return refused('NO_SUCH_AGENT');
      final held = theSignInsItsAgentsHold.where((each) => each.agent == agent && each.provider == provider);
      if (held.isEmpty) return refused('NOTHING_TO_IMPORT');
      if (!held.first.isApiKey) return refused('SIGN_IN_INSTEAD', detail: signIn);
      // Under the provider's name, by which the host keeps it as that provider's record.
      (sealedName, kind) = (provider!, held.first.kind);
    }
    final sealed = base64.encode(
      utf8.encode(jsonEncode(<String, String>{'to': key, 'name': sealedName, 'kind': kind})),
    );
    return SealedCredential(outcome: 'SEALED', sealed: sealed, name: sealedName, kind: kind, detail: '');
  }

  @override
  Future<ReceivedCredential> receiveCredential({
    required String sealed,
    required String name,
    required String kind,
    required bool replace,
  }) async {
    receiptsAsked.add((name: name, replace: replace));
    await receiptHeld?.future;
    final opened = jsonDecode(utf8.decode(base64.decode(sealed))) as Map<String, dynamic>;
    // A key opens one entry at most, whatever became of it.
    if (!_liveKeys.remove(opened['to'])) return const ReceivedCredential(outcome: 'NO_RECEIVER', detail: '');
    if (opened['name'] != name || opened['kind'] != kind) {
      return const ReceivedCredential(outcome: 'REFUSED', detail: '');
    }
    if (!theStoreIs.readable) return const ReceivedCredential(outcome: 'VAULT_LOCKED', detail: '');
    final isAProvider = theProvidersItHas.providers.any((each) => each.name == name);
    // A provider keeps one record of each kind; a plain entry is one under its name, whatever its kind.
    final kept = isAProvider ? kindsOf(name).contains(kind) : kindsOf(name).isNotEmpty;
    if (kept && !replace) return const ReceivedCredential(outcome: 'EXISTS', detail: '');
    holds(name, kind);
    brought.add('$name-$kind');
    return const ReceivedCredential(outcome: 'STORED', detail: '');
  }

  static bool _isNotAKey(String key) {
    try {
      return base64.decode(key).length != 32;
    } on FormatException {
      return true;
    }
  }
}
