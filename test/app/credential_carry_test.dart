import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/credential_carry.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

const _cipher = 'c2VhbGVkLXRvLXRoZS1ob3N0';

/// One end of a carry, writing down what it was asked.
class _End implements CarriesCredentials {
  _End(this.name, this.calls);

  final String name;
  final List<String> calls;
  int receivers = 0;
  SealedCredential seals = const SealedCredential(
    outcome: 'SEALED',
    sealed: _cipher,
    name: 'anthropic',
    kind: 'api-key',
    detail: '',
  );
  List<String> receives = <String>['STORED'];
  String receiverOutcome = 'READY';

  @override
  Future<CredentialReceiver> credentialReceiver() async {
    receivers++;
    calls.add('$name receiver');
    return CredentialReceiver(outcome: receiverOutcome, key: 'key$receivers', until: '2026-11-14T16:30:00Z');
  }

  @override
  Future<SealedCredential> sealCredential({
    required String key,
    String? name,
    String? agent,
    String? provider,
    String? configDirectory,
  }) async {
    calls.add('${this.name} seal to $key name=$name agent=$agent provider=$provider');
    return seals;
  }

  @override
  Future<ReceivedCredential> receiveCredential({
    required String sealed,
    required String name,
    required String kind,
    required bool replace,
  }) async {
    calls.add('${this.name} receive $sealed as $name/$kind replace=$replace');
    return ReceivedCredential(outcome: receives.removeAt(0), detail: '');
  }
}

/// The provider as the host reads it, holding a credential of [kind] for it; empty where it holds none.
Provider _providerHolding(String kind) => Provider(
  name: 'anthropic',
  label: 'Anthropic',
  upstream: 'api.anthropic.com',
  dialects: const <String>[],
  authenticated: kind.isNotEmpty,
  credentialType: kind,
  credentialName: 'anthropic',
  storeCommand: '',
);

VaultState _vault(List<Credential> credentials, {List<CredentialRecord> records = const <CredentialRecord>[]}) =>
    VaultState(vault: 'vault', exists: true, readable: true, credentials: credentials, records: records);

/// A record of [kind] as porelo keeps the person's own for a provider, but for what is given.
CredentialRecord _record(
  String kind, {
  String adapter = 'anthropic',
  CredentialHolder holder = CredentialHolder.person,
  CredentialException? exception,
  String source = 'VAULT',
  bool present = true,
}) => CredentialRecord(
  id: '$adapter-$kind',
  instance: CredentialInstance(adapter: adapter, address: 'https://api.$adapter.com/'),
  exception: exception,
  holder: holder,
  kind: kind,
  source: source,
  protected: source == 'VAULT',
  present: present,
);

/// An installed agent, signed in to [signedInTo] where that is given: by its own files, or by what [foundVia] names.
Agent _agent(String name, {String label = '', String signedInTo = '', String? foundVia, bool canLogIn = true}) => Agent(
  name: name,
  label: label,
  binary: name,
  version: '',
  from: '',
  allowedDomains: const <String>['api.anthropic.com'],
  canLogIn: canLogIn,
  found: signedInTo.isEmpty ? 'NOT_SIGNED_IN' : 'SIGNED_IN',
  foundProvider: signedInTo,
  foundVia: foundVia,
);

CarryOffers _offers({
  required VaultState? vault,
  List<Agent> agents = const <Agent>[],
  List<ImportableCredential>? held = const <ImportableCredential>[],
  List<Agent>? hostAgents = const <Agent>[],
  String hostHolds = 'api-key',
}) => offersFor(
  _providerHolding(hostHolds),
  hostName: 'host-1',
  vault: vault,
  agents: agents,
  held: held,
  hostAgents: hostAgents,
);

void main() {
  late List<String> calls;
  late _End here;
  late _End host;
  setUp(() {
    calls = <String>[];
    here = _End('here', calls);
    host = _End('host', calls);
  });

  // Harm: the value is sealed to a stale or wrong key, or the host is handed something other than what was sealed.
  test('a vault entry is sealed here to the host key and opened there', () async {
    final said = await carry(
      here: here,
      host: host,
      source: const VaultEntrySource(name: 'anthropic', type: 'api-key', characters: 51),
      provider: 'anthropic',
    );
    expect(calls, <String>[
      'host receiver',
      'here seal to key1 name=anthropic agent=null provider=null',
      'host receive $_cipher as anthropic/api-key replace=false',
    ]);
    expect(said.stored, isTrue);
    expect(said.words, 'Carried: the host holds it as anthropic.');
  });

  // Harm: an agent's key is asked for by a vault name, or without the provider it is for.
  test("an agent's own API key is sealed by agent and provider", () async {
    await carry(
      here: here,
      host: host,
      source: const AgentKeySource(agent: 'claude', agentLabel: 'Claude Code'),
      provider: 'anthropic',
    );
    expect(calls[1], 'here seal to key1 name=null agent=claude provider=anthropic');
  });

  // Harm: a refusal to seal still reaches the host, or the person is told nothing they can act on.
  test('nothing to seal never reaches the host and says what to do', () async {
    here.seals = const SealedCredential(outcome: 'NOTHING_TO_IMPORT', sealed: '', name: '', kind: '', detail: '');
    final said = await carry(
      here: here,
      host: host,
      source: const AgentKeySource(agent: 'claude', agentLabel: 'Claude Code'),
      provider: 'anthropic',
    );
    expect(calls.where((c) => c.startsWith('host receive ')), isEmpty);
    expect(said.stored, isFalse);
    expect(said.words, contains('Sign in on the host instead'));
  });

  // Harm: replacing reuses the host's spent one-use key, so the replace can never work.
  test('a kept entry is replaced with a fresh key and a fresh seal', () async {
    host.receives = <String>['EXISTS', 'STORED'];
    const source = VaultEntrySource(name: 'anthropic', type: 'api-key', characters: 51);
    final first = await carry(here: here, host: host, source: source, provider: 'anthropic');
    expect(first.exists, isTrue);
    expect(first.stored, isFalse);
    final again = await carry(here: here, host: host, source: source, provider: 'anthropic', replace: true);
    expect(again.stored, isTrue);
    expect(calls.where((c) => c.startsWith('host receiver')), hasLength(2));
    expect(calls.last, 'host receive $_cipher as anthropic/api-key replace=true');
    expect(calls[4], startsWith('here seal to key2'));
  });

  // Harm: the words a person reads, or a printed answer, carry the ciphertext.
  test('neither the value nor the ciphertext is in any words', () async {
    for (final outcome in <String>['STORED', 'EXISTS', 'VAULT_LOCKED', 'NO_RECEIVER', 'REFUSED']) {
      host.receives = <String>[outcome];
      final said = await carry(
        here: here,
        host: host,
        source: const VaultEntrySource(name: 'anthropic', type: 'api-key', characters: 51),
        provider: 'anthropic',
      );
      expect(said.words, isNot(contains(_cipher)));
    }
    expect('${here.seals}', isNot(contains(_cipher)));
  });

  // Harm: another provider's entries are offered, or an agent's key is offered for a provider it is not for.
  test("the sources are this provider's vault entries and the agents that hold a key for it", () {
    final offers = _offers(
      vault: _vault(const <Credential>[
        Credential(name: 'anthropic', type: 'api-key', characters: 51, settings: <String, String>{}),
        Credential(name: 'git.example.org', type: 'token', characters: 40, settings: <String, String>{}),
      ]),
      agents: <Agent>[
        _agent('claude', label: 'Claude Code'),
        _agent('codex'),
        _agent('pi'),
      ],
      held: const <ImportableCredential>[
        ImportableCredential(agent: 'claude', provider: 'anthropic', kind: 'api-key'),
        ImportableCredential(agent: 'codex', provider: 'openai', kind: 'api-key'),
      ],
    );
    expect(offers.sources.map((s) => s.id), <String>['vault anthropic', 'agent claude']);
    expect(offers.sources.map((s) => s.whyNot), <String?>[null, null]);
    expect(offers.sources[0].facts, 'api-key · 51 characters');
    expect(offers.sources[1].label, "Claude Code's API key");
  });

  // Harm: a key goes to a host it was not meant for, and the window says it was carried while the provider keeps its old
  // one.
  test('an entry under another name is not listed, whatever the host holds for the provider', () {
    for (final held in <String>['', 'api-key', 'oauth']) {
      final offers = _offers(
        hostHolds: held,
        vault: _vault(const <Credential>[
          Credential(name: 'mistral-key', type: 'api-key', characters: 51),
          Credential(name: 'anthropic-work', type: 'api-key', characters: 108),
          Credential(name: 'a-sign-in', type: 'oauth', characters: 40),
          Credential(name: 'some-token', type: 'token', characters: 40),
        ]),
      );
      expect(offers.sources.map((each) => each.id), isEmpty, reason: 'the host holds "$held"');
    }
  });

  // Harm: the key a person means to carry is no longer offered.
  test("the entry under the provider's own name is offered, whatever the host holds for the provider", () {
    for (final held in <String>['', 'api-key', 'oauth']) {
      final offers = _offers(
        hostHolds: held,
        vault: _vault(const <Credential>[
          Credential(name: 'anthropic-work', type: 'token', characters: 108),
          Credential(name: 'anthropic', type: 'api-key', characters: 51),
        ]),
      );
      expect(offers.sources.map((each) => (each.id, each.whyNot)), <(String, String?)>[
        ('vault anthropic', null),
      ], reason: 'the host holds "$held"');
    }
  });

  // Harm: a subscription sign-in reaches a host, where it ends by itself after some hours.
  test('a subscription sign-in is never among what can be carried, from the vault or from an agent', () {
    for (final type in <String>['oauth', 'access-token']) {
      final offers = _offers(
        vault: _vault(<Credential>[
          Credential(name: 'anthropic', type: type, characters: 40, settings: const <String, String>{}),
        ]),
        agents: <Agent>[_agent('claude', label: 'Claude Code', signedInTo: 'anthropic')],
        held: <ImportableCredential>[ImportableCredential(agent: 'claude', provider: 'anthropic', kind: type)],
        hostAgents: <Agent>[_agent('claude')],
      );
      expect(offers.sources.map((s) => s.id), <String>['vault anthropic'], reason: type);
      expect(offers.sources.single.whyNot, contains('stays on this computer'));
      expect(offers.staying, <String>['Claude Code']);
      expect(offers.signIns.map((each) => (each.agent, each.installed)), <(String, bool?)>[('claude', true)]);
    }
  });

  // Harm: a person is told that there is no key, and types it again; or the key is asked for by a name porelo does not
  // find it by.
  test("a provider's API key the vault keeps as a record is offered once, by the provider's name", () async {
    const plain = Credential(name: 'anthropic', type: 'api-key', characters: 51);
    for (final credentials in <List<Credential>>[
      <Credential>[],
      <Credential>[plain],
    ]) {
      final offers = _offers(vault: _vault(credentials, records: <CredentialRecord>[_record('api-key')]));
      final source = offers.sources.single;
      expect((source.label, source.facts, source.whyNot), ('anthropic', 'api-key', null));
      calls.clear();
      await carry(here: here, host: host, source: source, provider: 'anthropic');
      expect(calls[1], startsWith('here seal to key'));
      expect(calls[1], endsWith('name=anthropic agent=null provider=null'));
      host.receives = <String>['STORED'];
    }
  });

  const stays = 'A subscription sign-in stays on this computer, since a copy could not be renewed.';

  // Harm: a person who signed in here is told that there is nothing, and does not learn that signing in on the host is
  // the way; or a sign-in that ends by itself reaches a host.
  test("a provider's subscription the vault keeps is listed gray, with the sign-in on the host", () {
    final claude = _agent('claude', label: 'Claude Code', signedInTo: 'anthropic', foundVia: 'vault');
    for (final kind in <String>['oauth', 'access-token']) {
      for (final beside in <CredentialRecord>[_record('api-key'), _record('api-key', adapter: 'openai')]) {
        final offers = _offers(
          vault: _vault(const <Credential>[], records: <CredentialRecord>[_record(kind), beside]),
          agents: <Agent>[claude],
          hostAgents: <Agent>[_agent('claude')],
        );
        final keyToo = beside.instance.adapter == 'anthropic';
        expect(offers.sources.map((each) => each.whyNot), <String?>[
          if (keyToo) null,
          '$stays Sign in on host-1 instead.',
        ], reason: kind);
        expect(offers.sources.map((each) => each.id).toSet(), hasLength(offers.sources.length));
        expect(offers.signIns.map((each) => (each.agentLabel, each.installed)), <(String, bool?)>[
          ('Claude Code', true),
        ]);
      }
    }
  });

  // Harm: a person is sent to a sign-in on the host the dialog has no way to.
  test('a subscription no agent here uses, or can sign in for, names no sign-in on the host', () {
    for (final agents in <List<Agent>>[
      <Agent>[],
      <Agent>[_agent('claude')],
      <Agent>[_agent('claude', signedInTo: 'openai', foundVia: 'vault')],
      <Agent>[_agent('claude', signedInTo: 'anthropic', foundVia: 'vault', canLogIn: false)],
    ]) {
      final offers = _offers(
        vault: _vault(const <Credential>[], records: <CredentialRecord>[_record('oauth')]),
        agents: agents,
        hostAgents: <Agent>[_agent('claude')],
      );
      expect(offers.sources.single.whyNot, stays);
      expect(offers.signIns, isEmpty);
    }
  });

  // Harm: a host whose agents were not read, or that lacks this one, reads as one where no sign-in is possible.
  test('a host that lacks the agent, or was not read, is still where to sign in', () {
    for (final (hostAgents, installed) in <(List<Agent>?, bool?)>[(<Agent>[], false), (null, null)]) {
      final offers = _offers(
        vault: _vault(const <Credential>[], records: <CredentialRecord>[_record('oauth')]),
        agents: <Agent>[_agent('claude', signedInTo: 'anthropic', foundVia: 'vault')],
        hostAgents: hostAgents,
      );
      expect(offers.sources.single.whyNot, '$stays Sign in on host-1 instead.');
      expect(offers.signIns.single.installed, installed);
    }
  });

  // Harm: a key goes to a host it was not meant for.
  test("a record that is not the person's own for this provider, whole and in the vault, is not offered", () {
    for (final kind in <String>['api-key', 'oauth']) {
      for (final (what, record) in <(String, CredentialRecord)>[
        ("another provider's", _record(kind, adapter: 'openai')),
        ("a forge's", _record('token', adapter: 'github')),
        (
          "a task's",
          _record(
            kind,
            holder: const CredentialHolder(kind: 'TASK', identity: 'work'),
          ),
        ),
        (
          "a project's",
          _record(
            kind,
            holder: const CredentialHolder(kind: 'PROJECT', identity: 'app'),
          ),
        ),
        ('for one service alone', _record(kind, exception: const CredentialException(service: 'models'))),
        ('in a file', _record(kind, source: 'FILE')),
        ('without its value', _record(kind, present: false)),
      ]) {
        final offers = _offers(vault: _vault(const <Credential>[], records: <CredentialRecord>[record]));
        expect(offers.sources, isEmpty, reason: '$kind, $what');
      }
    }
  });

  // Harm: a sign-in the vault gives no kind for passes as an API key, and reaches a host.
  test('an entry whose kind the vault does not say cannot be carried', () {
    final offers = _offers(
      vault: _vault(const <Credential>[
        Credential(name: 'anthropic', type: '', characters: 40, settings: <String, String>{}),
      ]),
    );
    expect(offers.sources.single.whyNot, contains('does not say what this is'));
  });

  // Harm: a shut vault reads as one holding nothing for the provider, so nobody thinks to open it.
  test("a shut vault keeps the provider's place, greyed with why", () {
    const shut = VaultState(
      vault: 'vault',
      exists: true,
      readable: false,
      credentials: <Credential>[],
      records: <CredentialRecord>[],
    );
    final offers = _offers(vault: shut);
    expect(offers.sources.single.id, 'vault anthropic');
    expect(offers.sources.single.whyNot, contains('shut'));
    expect(_offers(vault: null).sources.single.whyNot, contains('could not be read'));
  });

  // Harm: a refusal here is said in words that do not tell the person what to do.
  test("each refusal to seal says what to do, in the daemon's words too", () async {
    here.seals = const SealedCredential(
      outcome: 'VAULT_LOCKED',
      sealed: '',
      name: 'anthropic',
      kind: '',
      detail: 'Run porelo vault unlock.',
    );
    final said = await carry(
      here: here,
      host: host,
      source: const VaultEntrySource(name: 'anthropic', type: 'api-key', characters: 51),
      provider: 'anthropic',
    );
    expect(
      said.words,
      "This computer's vault is shut, so nothing could be taken from it. Open it here first. Run porelo vault unlock.",
    );
  });

  // Harm: this computer's credential is sealed for a host whose shut vault cannot take it.
  test("a host's shut vault takes nothing, and nothing is sealed here", () async {
    host.receiverOutcome = 'VAULT_LOCKED';
    final said = await carry(
      here: here,
      host: host,
      source: const VaultEntrySource(name: 'anthropic', type: 'api-key', characters: 51),
      provider: 'anthropic',
    );
    expect(calls, <String>['host receiver']);
    expect(said.words, contains("The host's vault is shut"));
  });

  // Harm: an entry too large to carry reads as an unknown code, not as why it cannot go.
  test('an entry too large to carry says so', () async {
    here.seals = const SealedCredential(outcome: 'TOO_LARGE', sealed: '', name: 'anthropic', kind: '', detail: '');
    final said = await carry(
      here: here,
      host: host,
      source: const VaultEntrySource(name: 'anthropic', type: 'api-key', characters: 51),
      provider: 'anthropic',
    );
    expect(said.words, 'That entry is too large to carry to a host.');
  });
}
