import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'held_credentials.dart';

/// Something on this computer that a credential can be carried from to a host.
///
/// Never holds the value: only what a person needs to tell one from another.
sealed class CarrySource {
  const CarrySource({this.whyNot, this.instead = const <HostSignIn>[]});

  /// Why this one cannot be carried, null when it can. Shown beside it, greyed.
  final String? whyNot;

  /// Who can sign in on the host instead, should it turn out to be a subscription sign-in.
  final List<HostSignIn> instead;

  /// What it is, in a few words.
  String get label;

  /// What else is known of it: kind, account, age or expiry, as far as known.
  String get facts;

  /// Its key among the dialog's rows.
  String get id;
}

/// An agent of this computer that can sign in on the host itself, where its subscription sign-in here cannot go.
class HostSignIn {
  /// Constructor taking the agent and whether the host has it.
  const HostSignIn({required this.agent, required this.agentLabel, required this.installed});

  /// The agent's name, as porelo knows it.
  final String agent;

  /// Its name for a person.
  final String agentLabel;

  /// Whether the host has it installed; null where the host's agents were not read.
  final bool? installed;
}

/// A credential of this computer's porelo vault: a plain entry, or the record of a provider's.
class VaultEntrySource extends CarrySource {
  /// Constructor taking the entry's name and type.
  const VaultEntrySource({
    required this.name,
    required this.type,
    required this.characters,
    this.record = '',
    super.whyNot,
    super.instead,
  });

  /// The name it is sealed by, which is also what it goes under on the host: a plain entry's own, or the provider's.
  final String name;

  /// Its type, empty when it has none.
  final String type;

  /// How long it is: how somebody tells two apart without the value. 0 where the vault does not say.
  final int characters;

  /// The id of its record, which tells a provider's key from its subscription; empty for a plain entry.
  final String record;

  @override
  String get label => name;

  @override
  String get facts => <String>[if (type.isNotEmpty) type, if (characters > 0) '$characters characters'].join(' · ');

  @override
  String get id => 'vault ${record.isEmpty ? name : record}';
}

/// The API key a local agent holds, read from its files as the local import reads them.
class AgentKeySource extends CarrySource {
  /// Constructor taking the agent.
  const AgentKeySource({required this.agent, required this.agentLabel, super.instead});

  /// The agent's name, as porelo knows it.
  final String agent;

  /// Its name for a person.
  final String agentLabel;

  @override
  String get label => "$agentLabel's API key";

  @override
  String get facts => 'from its own files';

  @override
  String get id => 'agent $agent';
}

/// What this computer offers for a host's provider, and what of it stays here.
class CarryOffers {
  /// Constructor taking every field.
  const CarryOffers({
    this.sources = const <CarrySource>[],
    this.agentKeysRead = true,
    this.staying = const <String>[],
    this.signIns = const <HostSignIn>[],
  });

  /// What can go, and what cannot with its reason.
  final List<CarrySource> sources;

  /// Whether the list of the API keys the local agents hold was read: unread is never the same as none.
  final bool agentKeysRead;

  /// The local agents signed in with a subscription, by what to call them: that sign-in stays here.
  final List<String> staying;

  /// Who can sign in on the host in place of a subscription sign-in that stays here.
  final List<HostSignIn> signIns;
}

/// What carrying did, in words for a person.
class CarryOutcome {
  /// Constructor taking every field.
  const CarryOutcome({
    required this.stored,
    required this.exists,
    required this.words,
    this.name = '',
    this.signInInstead = false,
  });

  /// Whether the host now holds it.
  final bool stored;

  /// Whether the host already holds one under that name and kept it: asking again with replace overwrites it.
  final bool exists;

  /// One or two sentences.
  final String words;

  /// The vault key it went, or would go, under on the host.
  final String name;

  /// Whether nothing went because it is a subscription sign-in: the person signs in on the host instead.
  final bool signInInstead;
}

/// What of this computer's vault and local agents can go to the host [hostName] for [provider]: **API keys alone**. A
/// copied subscription sign-in could not be renewed, so it stays here, and an agent signs in on the host instead.
///
/// The vault keeps a provider's credentials as records, one for each kind; only where it has none, the plain entry of
/// the provider's own name is listed. An entry under any other name is not, since the vault does not say whose it is. An
/// agent is offered where porelo lists it holding an API key for the provider ([held], from `ImportableCredentials`);
/// where that list was not read, null, nothing is said of any agent. [hostAgents] are the agents installed on the host,
/// null where they were not read.
CarryOffers offersFor(
  Provider provider, {
  required String hostName,
  required VaultState? vault,
  required List<Agent> agents,
  required List<ImportableCredential>? held,
  required List<Agent>? hostAgents,
}) {
  final vaultShut = vault == null
      ? "This computer's vault could not be read."
      : vault.readable
      ? null
      : "This computer's vault is shut; open it here to carry from it.";
  final subscribers = held == null
      ? const <Agent>[]
      : agents.where((each) => holdsASubscription(each, provider.name, held)).toList();
  // An agent without a sign-in of its own cannot sign in on the host either.
  List<HostSignIn> signInsOf(Iterable<Agent> of) => <HostSignIn>[
    for (final agent in of)
      if (agent.canLogIn)
        HostSignIn(
          agent: agent.name,
          agentLabel: labelOf(agent.name, agents),
          installed: hostAgents?.any((each) => each.name == agent.name),
        ),
  ];
  // Whose sign-in the vault's is, as far as an agent here is signed in by it.
  final byTheVault = signInsOf(
    agents.where((each) => each.signedInThroughTheVault && each.foundProvider == provider.name),
  );
  final records = vault?.records.where((each) => _isKeptFor(provider, each)).toList() ?? const <CredentialRecord>[];
  final entries = <VaultEntrySource>[
    // A shut or unread vault lists nothing, which is not the same as holding nothing: its place stays, greyed.
    if (vaultShut != null)
      VaultEntrySource(name: provider.credentialName, type: provider.credentialType, characters: 0, whyNot: vaultShut)
    else if (records.isNotEmpty)
      for (final record in <CredentialRecord?>[
        records.where((each) => each.kind == _apiKey).firstOrNull,
        records.where((each) => _isASubscription(each.kind)).firstOrNull,
      ].nonNulls)
        VaultEntrySource(
          // The daemon finds a provider's record by the provider's name alone.
          name: provider.name,
          type: record.kind,
          // A record says no length.
          characters: 0,
          record: record.id,
          whyNot: _whyItStays(record.kind, hostName, signInThere: byTheVault.isNotEmpty),
          instead: byTheVault,
        )
    else
      for (final entry in vault!.credentials)
        if (entry.name == provider.credentialName)
          VaultEntrySource(
            name: entry.name,
            type: entry.type,
            characters: entry.characters,
            whyNot: _whyItStays(entry.type, hostName, signInThere: byTheVault.isNotEmpty),
            instead: byTheVault,
          ),
  ];
  return CarryOffers(
    agentKeysRead: held != null,
    sources: <CarrySource>[
      ...entries,
      // One row per agent: a seal names the agent and the provider only.
      for (final agent in <String>{for (final each in held ?? const <ImportableCredential>[]) each.agent})
        if (holdsAnApiKey(agent, provider.name, held!))
          AgentKeySource(
            agent: agent,
            agentLabel: labelOf(agent, agents),
            instead: signInsOf(agents.where((each) => each.name == agent)),
          ),
    ],
    staying: <String>[for (final agent in subscribers) labelOf(agent.name, agents)],
    signIns: signInsOnce(<HostSignIn>[
      ...signInsOf(subscribers),
      for (final entry in entries)
        if (_isASubscription(entry.type)) ...entry.instead,
    ]),
  );
}

/// [signIns] with each agent once, the first of it kept.
List<HostSignIn> signInsOnce(List<HostSignIn> signIns) =>
    <String, HostSignIn>{for (final each in signIns.reversed) each.agent: each}.values.toList().reversed.toList();

/// Whether [record] is the person's own credential for [provider], an API key or a subscription, for all its services
/// and with its value in the vault.
bool _isKeptFor(Provider provider, CredentialRecord record) =>
    record.instance.adapter == provider.name &&
    (record.kind == _apiKey || _isASubscription(record.kind)) &&
    record.holder.kind == CredentialHolder.person.kind &&
    record.exception == null &&
    record.source == 'VAULT' &&
    record.present;

/// The kind an API key is kept as.
const _apiKey = 'api-key';

/// The kinds a provider's subscription sign-in is kept as: one that is renewed, and one that is not.
bool _isASubscription(String type) => type == 'oauth' || type == 'access-token';

/// Why a vault entry of [type] stays on this computer, or null where it is an API key. [signInThere] says whether the
/// dialog knows an agent that can sign in on the host in place of a subscription.
String? _whyItStays(String type, String hostName, {required bool signInThere}) => switch (type) {
  _apiKey => null,
  '' => 'Only an API key can go to a host, and the vault does not say what this is.',
  _ when _isASubscription(type) =>
    'A subscription sign-in stays on this computer, since a copy could not be renewed.'
        '${signInThere ? ' Sign in on $hostName instead.' : ''}',
  _ => 'Only an API key can go to a host; this is kept as $type.',
};

/// Carries [source] from [here], this computer, to [host], porelo to porelo.
///
/// The host makes a one-use key, this computer seals the value to it, and the host opens it. The window holds only
/// the ciphertext, for the one call that hands it on: never shown, logged or kept. A host's key is gone after one
/// receipt, whatever its outcome, so asking again with [replace] seals afresh.
///
/// [wanted] is asked right before each step, and none starts once it says no; [handing] is told right before the host is
/// given it, after which nothing here can take it back.
Future<CarryOutcome> carry({
  required CarriesCredentials here,
  required CarriesCredentials host,
  required CarrySource source,
  required String provider,
  bool replace = false,
  bool Function()? wanted,
  void Function()? handing,
}) async {
  bool canceled() => !(wanted?.call() ?? true);
  const nothing = CarryOutcome(stored: false, exists: false, words: 'Canceled. The host was not given it.');
  if (canceled()) return nothing;
  final receiver = await host.credentialReceiver();
  // Nothing is taken from this computer for a host that could not store it.
  if (!receiver.isReady) {
    return CarryOutcome(
      stored: false,
      exists: false,
      words: receiver.outcome == 'VAULT_LOCKED'
          ? "The host's vault is shut, so it could not take it. It is opened at the host."
          : 'The host is not ready to take it: ${receiver.outcome}.',
    );
  }
  if (canceled()) return nothing;
  final sealed = switch (source) {
    VaultEntrySource(:final name) => await here.sealCredential(key: receiver.key, name: name),
    AgentKeySource(:final agent) => await here.sealCredential(key: receiver.key, agent: agent, provider: provider),
  };
  if (!sealed.isSealed) {
    return CarryOutcome(
      stored: false,
      exists: false,
      words: _sealWords(sealed),
      name: sealed.name,
      signInInstead: sealed.signInInstead,
    );
  }
  if (canceled()) return nothing;
  handing?.call();
  final received = await host.receiveCredential(
    sealed: sealed.sealed,
    name: sealed.name,
    kind: sealed.kind,
    replace: replace,
  );
  return CarryOutcome(
    stored: received.outcome == 'STORED',
    exists: received.outcome == 'EXISTS',
    words: _receiveWords(received, sealed.name),
    name: sealed.name,
  );
}

String _sealWords(SealedCredential said) {
  final words = switch (said.outcome) {
    'SIGN_IN_INSTEAD' => '$subscriptionNotTaken Sign in on the host instead.',
    'NO_SUCH_ENTRY' => "This computer's vault no longer holds that entry.",
    'VAULT_LOCKED' => "This computer's vault is shut, so nothing could be taken from it. Open it here first.",
    'TOO_LARGE' => 'That entry is too large to carry to a host.',
    'BAD_KEY' => "The host's key could not be used. Try again.",
    'NO_SUCH_AGENT' => 'That agent is not installed on this computer.',
    'NO_CONFIG_DIRECTORY' => 'That agent keeps its API key somewhere this computer could not find.',
    'NOTHING_TO_IMPORT' =>
      'That agent holds no API key on this computer, so there is nothing to carry. Sign in on the host instead.',
    'WRONG_PROVIDER' => "That agent's API key is for another provider.",
    'FAILED' => 'It could not be taken from this computer.',
    _ => '${said.outcome}.',
  };
  return '$words ${said.detail}'.trim();
}

String _receiveWords(ReceivedCredential said, String name) {
  final words = switch (said.outcome) {
    'STORED' => 'Carried: the host holds it as $name.',
    'EXISTS' => 'The host already holds $name and kept it. Carry it again to replace it.',
    'VAULT_LOCKED' => "The host's vault is shut, so it could not take it. It is opened at the host.",
    'NO_RECEIVER' => 'The host no longer waited for it. Try again.',
    'REFUSED' => 'The host refused it.',
    _ => '${said.outcome}.',
  };
  return '$words ${said.detail}'.trim();
}
