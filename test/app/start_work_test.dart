import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_agents.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart';
import '../support/said.dart';

/// A machine older than `CanStart`, which answers nothing about readiness.
class _Older extends FakeBackend {
  _Older() : super(const <Task>[]);

  @override
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    String? from,
    String? reviewOf,
    Future<void>? abandoned,
  }) async => throw const FeatureNotSupported('CanStart');
}

/// A machine that never met github.com until a key of it is trusted, as Porelo answers from run 279.
class _NeverMetGitHub extends FakeBackend {
  _NeverMetGitHub({bool? published}) : super(const <Task>[]) {
    hostsOffer['github.com'] = <HostKey>[
      const HostKey(type: 'ssh-rsa', fingerprint: 'SHA256:uNiVztksCsDhcc0u9e8BujQXVUpKZIDTMczCvj3tD2s'),
      HostKey(
        type: 'ssh-ed25519',
        fingerprint: 'SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU',
        published: published,
      ),
    ];
  }

  @override
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    String? from,
    String? reviewOf,
    Future<void>? abandoned,
  }) async => trustedHostKeys.containsKey('github.com')
      ? const Readiness(
          ready: true,
          outcome: StartOutcome('READY'),
          agent: '',
          provider: '',
          credential: '',
          detail: '',
        )
      : Readiness(
          ready: false,
          outcome: const StartOutcome('UNKNOWN_HOST_KEY'),
          agent: '',
          provider: '',
          credential: '',
          detail: 'this machine has never met github.com',
          host: 'github.com',
          hostKeys: hostsOffer['github.com']!,
        );
}

/// A machine that takes neither a key nor an allowance, and says [detail]: in its answer, or as a refusal.
class _RefusesAll extends _NeverMetGitHub {
  _RefusesAll(this.detail, {required this.refuses, this.name}) : super(published: true);

  final String detail;
  final bool refuses;

  /// The refusal's name, or the outcome's of whether work can start; where null, that is answered as for a new host.
  final String? name;

  DaemonRefusal get _refusal => DaemonRefusal(name ?? 'Failed', <String, dynamic>{'message': detail});

  @override
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    String? from,
    String? reviewOf,
    Future<void>? abandoned,
  }) async {
    final name = this.name;
    if (name == null) return super.canStart(project: project, agent: agent, task: task, repository: repository);
    if (refuses && agent == 'an-agent') throw _refusal;
    return Readiness(
      ready: false,
      outcome: StartOutcome(name),
      agent: agent ?? '',
      provider: '',
      credential: '',
      detail: '',
    );
  }

  @override
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint) async =>
      refuses ? throw _refusal : HostKeyTrusted(detail: detail);

  @override
  Future<SettingsAllowed> allowSettings(String repository, String hash) async =>
      refuses ? throw _refusal : SettingsAllowed(outcome: 'REFUSED', detail: detail);
}

/// A repository in `default` whose `porelo.yml` sets what the machine has not allowed, as Porelo answers it: only an
/// allowance of the text shown starts it, and a file changed since asks again.
class _SettingsToAllow extends FakeBackend {
  _SettingsToAllow() : super(const <Task>[]);

  /// What the file sets now, and the hash naming it.
  var setting = const SettingToAllow(key: 'egress.domains', value: 'repo.example.org', was: '');
  var hash = 'h1';

  /// The hash the machine holds as allowed.
  String allowedHash = '';

  @override
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    String? from,
    String? reviewOf,
    Future<void>? abandoned,
  }) async => allowedHash == hash
      ? const Readiness(ready: true, outcome: StartOutcome.ready, agent: '', provider: '', credential: '', detail: '')
      : Readiness(
          ready: false,
          outcome: StartOutcome.settingsNotAllowed,
          agent: '',
          provider: '',
          credential: '',
          detail: 'porelo.yml of x sets what is not allowed here',
          settingsToAllow: <SettingToAllow>[
            setting,
            const SettingToAllow(key: 'limits.memory', was: '4g', removed: true),
          ],
          settingsHash: hash,
        );

  @override
  Future<SettingsAllowed> allowSettings(String repository, String hash) async {
    await super.allowSettings(repository, hash);
    if (hash != this.hash) return const SettingsAllowed(outcome: 'CHANGED', detail: 'porelo.yml of x changed');
    allowedHash = hash;
    return const SettingsAllowed(outcome: 'ALLOWED');
  }
}

void main() {
  // Harm: a task reaching hosts or credentials the person never allowed, or an allowance of a text nobody was shown.
  test("a repository's settings are allowed by the hash that was shown, and asked about again", () async {
    final machine = _SettingsToAllow();
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first, repository: 'x');
    starting
      ..mode = Mode.agent
      ..callIt('work')
      ..chooseAgent(machine.theAgentsItHas.first.name);
    await starting.askAgain();
    expect(starting.readiness?.outcome, StartOutcome.settingsNotAllowed);
    expect(starting.readiness?.settingsToAllow.map((each) => each.key), <String>['egress.domains', 'limits.memory']);
    expect(starting.ready, isFalse, reason: 'nothing starts before the settings are allowed');

    await starting.allowTheSettings(starting.readiness!);

    expect(machine.settingsAllowedAsked, <(String, String)>[('x', 'h1')]);
    expect(starting.ready, isTrue, reason: 'the machine answered READY after the allowance');
  });

  // Harm: work started on a porelo.yml nobody who may sign it signed.
  test('a start refused for an unsigned porelo.yml is offered in no mode', () async {
    final machine = FakeBackend(const <Task>[])
      ..nextReadiness = const Readiness(
        ready: false,
        outcome: StartOutcome.settingsUnsigned,
        agent: '',
        provider: '',
        credential: '',
        detail: 'porelo.yml of x changed in abc123 without a signature',
        file: 'porelo.yml',
        commit: 'abc123',
      );
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    for (final mode in <Mode>[Mode.agent, Mode.shell]) {
      starting
        ..mode = mode
        ..callIt('work')
        ..chooseAgent(machine.theAgentsItHas.first.name);
      await starting.askAgain();
      expect(starting.ready, isFalse, reason: '$mode');
      expect(starting.whatItWouldCost, isNull, reason: 'no start is offered in spite of it in $mode');
    }
  });

  // Harm: a person clears up or stores a sign-in for a host key they only have to confirm.
  test('a host key nobody confirmed is said as that, and a missing sign-in still as what it costs', () async {
    final machine = _NeverMetGitHub();
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    starting
      ..callIt('work')
      ..chooseAgent(machine.theAgentsItHas.first.name);
    await starting.askAgain();
    expect(starting.readiness!.outcome.name, 'UNKNOWN_HOST_KEY');
    expect(starting.whatItWouldCost, allOf(contains('github.com'), contains('not confirmed')));
    expect(starting.whatItWouldCost, isNot(anyOf(contains('authenticate'), contains('container'))));
    starting.chooseMode(Mode.unattended);
    await starting.askAgain();
    expect(starting.whatItWouldCost, contains('not confirmed'), reason: 'said too where nobody watches');

    final locked = FakeBackend(const <Task>[])
      ..nextReadiness = const Readiness(
        ready: false,
        outcome: StartOutcome('VAULT_LOCKED'),
        agent: '',
        provider: '',
        credential: '',
        detail: '',
      );
    await starting.open(locked, locked.theProjectsItHas.first);
    starting
      ..callIt('work')
      ..chooseAgent(locked.theAgentsItHas.first.name);
    await starting.askAgain();
    expect(starting.whatItWouldCost, allOf(contains('authenticate'), contains('container')));
  });

  // Harm: a person starts a task the machine refuses, or clears up after a sign-in that was never missing.
  test('a start for which too little memory is free is offered in no mode', () async {
    final machine = FakeBackend(const <Task>[])
      ..nextReadiness = const Readiness(
        ready: false,
        outcome: StartOutcome.memoryShort,
        agent: '',
        provider: '',
        credential: '',
        detail: 'you may use 10 GB, 9.5 GB are in use, 0.5 GB are free',
      );
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    for (final mode in <Mode>[Mode.agent, Mode.shell, Mode.unattended]) {
      starting
        ..mode = mode
        ..callIt('work')
        ..prompt = 'Check the change'
        ..chooseAgent(machine.theAgentsItHas.first.name);
      await starting.askAgain();
      expect(starting.ready, isFalse, reason: '$mode');
      expect(starting.whatItWouldCost, isNull, reason: 'no start is offered in spite of it in $mode');
    }
  });

  // Harm: a start is offered on a machine whose host settings cannot be read, or refused with no reason given.
  test('a machine whose host settings cannot be read starts nothing, and says why', () async {
    final machine = FakeBackend(const <Task>[])
      ..nextReadiness = const Readiness(
        ready: false,
        outcome: StartOutcome('HOST_UNREAD'),
        agent: '',
        provider: '',
        credential: '',
        detail: '/etc/porelo-host/host.yml is not root\'s alone',
      );
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    for (final mode in <Mode>[Mode.agent, Mode.shell]) {
      starting
        ..mode = mode
        ..callIt('work')
        ..chooseAgent(machine.theAgentsItHas.first.name);
      await starting.askAgain();
      expect(starting.ready, isFalse, reason: '$mode');
      expect(starting.whatItWouldCost, isNull, reason: 'no start is offered in spite of it in $mode');
    }
    final readiness = machine.nextReadiness!;
    expect(readiness.outcome.recognized, isTrue);
    expect(
      readiness.whatToDo,
      'Whether this machine is a host cannot be read, so nothing starts here: '
      '/etc/porelo-host/host.yml is not root\'s alone',
    );
  });

  // Harm: content allowed that arrived after what the person read and pressed the button for.
  test('an answer that arrives after the one shown is not allowed in its place', () async {
    final machine = _SettingsToAllow();
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first, repository: 'x');
    final shown = starting.readiness!;
    machine
      ..setting = const SettingToAllow(key: 'egress.domains', value: 'elsewhere.example.org')
      ..hash = 'h2';
    await starting.askAgain();
    expect(starting.readiness?.settingsHash, 'h2');

    await starting.allowTheSettings(shown);

    expect(machine.settingsAllowedAsked, <(String, String)>[('x', 'h1')]);
    expect(machine.allowedHash, isEmpty);
  });

  // Harm: an allowance taken for a file that changed after it was shown.
  test('settings that changed after they were shown are not allowed, and the new ones are shown', () async {
    final machine = _SettingsToAllow();
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first, repository: 'x');
    starting
      ..mode = Mode.agent
      ..callIt('work')
      ..chooseAgent(machine.theAgentsItHas.first.name);
    await starting.askAgain();
    machine
      ..setting = const SettingToAllow(key: 'egress.domains', value: 'elsewhere.example.org')
      ..hash = 'h2';

    await starting.allowTheSettings(starting.readiness!);

    expect(machine.settingsAllowedAsked, <(String, String)>[('x', 'h1')]);
    expect(machine.allowedHash, isEmpty);
    expect(starting.ready, isFalse);
    expect(starting.readiness?.settingsHash, 'h2');
    expect(starting.readiness?.settingsToAllow.first.value, 'elsewhere.example.org');
    expect(starting.problem, contains('changed'));
  });

  test('a host the machine never met is trusted by the key the forge publishes, and asked about again', () async {
    final machine = _NeverMetGitHub(published: true);
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    expect(starting.readiness?.outcome.name, 'UNKNOWN_HOST_KEY');
    expect(starting.readiness?.whatToDo, contains('never met github.com'));
    expect(starting.publishedOffer?.fingerprint, 'SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU');

    await starting.trustThePublishedKey();

    expect(machine.trustedHostKeys, <String, List<String>>{
      'github.com': <String>['SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU'],
    });
    expect(starting.readiness?.ready, isTrue);
  });

  group('a machine\'s words on what it refused', () {
    final hidden = String.fromCharCode(0x202e);
    final detail = 'no${hidden}t here';
    const shown = r'no\u{202e}t here';

    // Harm: a character nobody sees hides or turns around why the machine refused.
    test('to trust or allow are written out, answered or refused', () async {
      for (final refuses in [false, true]) {
        final machine = _RefusesAll(detail, refuses: refuses);
        final starting = StartWork();
        addTearDown(starting.dispose);
        await starting.open(machine, machine.theProjectsItHas.first);
        await starting.trustThePublishedKey();
        expect(starting.problem, allOf(contains(shown), isNot(contains(hidden))));

        starting
          ..problem = null
          ..chooseRepository('shop');
        await starting.allowTheSettings(
          const Readiness(
            ready: false,
            outcome: StartOutcome.settingsNotAllowed,
            agent: '',
            provider: '',
            credential: '',
            detail: '',
            settingsHash: 'h1',
          ),
        );
        expect(starting.problem, allOf(contains(shown), isNot(contains(hidden))));
      }
    });

    // Harm: a name from outside forges the line around it where the machine gives no reason.
    test('without a reason are written out, and so is what was asked', () async {
      final machine = _RefusesAll('', refuses: true, name: 'Od${hidden}d');
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting.chooseRepository('sh${hidden}op');
      await starting.allowTheSettings(
        const Readiness(
          ready: false,
          outcome: StartOutcome.settingsNotAllowed,
          agent: '',
          provider: '',
          credential: '',
          detail: '',
          settingsHash: 'h1',
        ),
      );
      expect(starting.problem, r"The machine could not say allowing sh\u{202e}op's settings (Od\u{202e}d).");
    });

    test('on one agent of a project are written out', () async {
      final project = Project.from(
        said(contract.Project.fromJson, const <String, dynamic>{
          'name': 'shop',
          'file': '/srv/shop/project.yml',
          'repositories': <Map<String, dynamic>>[
            <String, dynamic>{'name': 'ledger', 'agent': 'an-agent', 'carriedHere': true},
          ],
        }),
      );
      for (final refuses in [false, true]) {
        final machine = _RefusesAll('', refuses: refuses, name: 'OD${hidden}D')..theProjectsItHas = <Project>[project];
        final starting = StartAgents();
        addTearDown(starting.dispose);
        await starting.open(machine, project);
        await pumpEventQueue();
        final row = starting.rows.single;
        expect(
          refuses ? row.askProblem : row.held,
          refuses ? r'The machine could not say whether work can start (OD\u{202e}D).' : r'od\u{202e}d',
        );
      }
    });

    test('as a name are written out', () async {
      final machine = FakeBackend(const <Task>[])
        ..nextReadiness = Readiness(
          ready: false,
          outcome: StartOutcome.badTaskName,
          agent: '',
          provider: '',
          credential: '',
          detail: detail,
        );
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting.callIt('work');
      await starting.askAgain();
      expect(starting.nameProblem, shown);
    });
  });

  // Harm: a key of another machine answering in the forge's place is trusted with one press.
  test('a key the forge does not publish, or of which nothing is known, is not offered to be trusted', () async {
    for (final published in <bool?>[false, null]) {
      final machine = _NeverMetGitHub(published: published);
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      expect(starting.readiness?.hostKeys, hasLength(2));
      expect(starting.publishedOffer, isNull, reason: 'published: $published');
      await starting.trustThePublishedKey();
      expect(machine.trustedHostKeys, isEmpty);
    }
  });

  // Harm: a form closed while its machine still answered takes that answer into the form opened next on another
  // machine, or asks the first machine about the second form.
  test(
    'an answer for a form closed since lands nowhere, and the machine it was opened on is asked nothing more',
    () async {
      final first = _Slow();
      final second = FakeBackend(const <Task>[])
        ..theAgentsItHas = <Agent>[
          Agent.from(said(contract.Agent.fromJson, const <String, dynamic>{'name': 'only-here', 'label': 'Only Here'})),
        ];
      final starting = StartWork();
      addTearDown(starting.dispose);
      final reading = starting.open(first, first.theProjectsItHas.first);
      starting.close();
      expect(starting.openedOn, isNull, reason: 'a closed form is on no machine');
      await starting.open(second, second.theProjectsItHas.first);
      final askedBefore = first.canStartAsked;
      first.answer.complete();
      await reading;
      await pumpEventQueue();
      expect(starting.agents.map((each) => each.name), <String>[
        'only-here',
      ], reason: 'the agents of the form open now');
      expect(first.canStartAsked, askedBefore, reason: 'nothing more is asked of the machine of a closed form');
      expect(starting.openedOn, same(second));
    },
  );

  test("opening on another project never keeps the last project's answer", () async {
    // An older machine answers nothing; the answer left from before disabled Start for the wrong project.
    final first = FakeBackend(const <Task>[])
      ..nextReadiness = const Readiness(
        ready: false,
        outcome: StartOutcome.unknownProvider,
        agent: '',
        provider: '',
        credential: '',
        detail: 'the first project names a provider this machine lacks',
      );
    final second = _Older();
    final starting = StartWork();
    addTearDown(starting.dispose);

    await starting.open(first, first.theProjectsItHas.first);
    expect(starting.readiness, isNotNull);
    await starting.open(second, second.theProjectsItHas.first);

    expect(starting.readiness, isNull);
  });

  test('a shell is not started either while the agent has nothing to sign in with', () async {
    // Wherever the form is shown, a shell is the one start Porelo lets through without a credential.
    final machine = FakeBackend(const <Task>[])
      ..nextReadiness = const Readiness(
        ready: false,
        outcome: StartOutcome.credentialMissing,
        agent: 'an-agent',
        provider: 'a-provider',
        credential: 'a-provider',
        detail: "the vault holds no credential for 'a-provider'",
      );
    machine.theAgentsItHas = <Agent>[
      Agent.from(
        said(contract.Agent.fromJson, const <String, dynamic>{
          'name': 'an-agent',
          'label': 'An Agent',
          'canLogIn': true,
        }),
      ),
    ];
    expect(machine.theAgentsItHas.single.canLogIn, isTrue, reason: 'the fixture declares a login');
    final starting = StartWork();
    addTearDown(starting.dispose);

    await starting.open(machine, machine.theProjectsItHas.first);
    starting
      ..chooseAgent('an-agent')
      ..chooseMode(Mode.shell);
    await starting.askAgain();

    expect(starting.needsASignIn, isTrue);
    expect(starting.ready, isFalse);
  });

  // Harm: a task started in a repository the organization's machine does not have, with nothing to work in.
  test('on a machine that said what it has taken, only those repositories are offered, and why not the rest', () async {
    final machine = FakeBackend(const <Task>[]);
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'porelo',
        'file': '/home/me/porelo/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'porelo-project'},
          <String, dynamic>{'name': 'core'},
          <String, dynamic>{'name': 'sluice'},
          <String, dynamic>{'name': 'frontend'},
          <String, dynamic>{'name': 'matrix'},
        ],
      }),
    );
    machine.theProjectsItHas = <Project>[project];
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, project);
    starting.chooseRepository('frontend');

    starting.offerOnly({'core', 'sluice'}, '2 repositories name no central address.');

    expect(starting.offeredRepositories, ['core', 'sluice']);
    expect(starting.repository, isNull, reason: 'the one chosen is not on the machine');
    expect(starting.notOfferedWords, '2 repositories name no central address.');
  });

  test('a start opened on a repository the machine has not taken is opened afresh, and one left is chosen', () async {
    final machine = FakeBackend(const <Task>[]);
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'porelo',
        'file': '/home/me/porelo/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'porelo-project'},
          <String, dynamic>{'name': 'core'},
          <String, dynamic>{'name': 'frontend'},
        ],
      }),
    );
    machine.theProjectsItHas = <Project>[project];
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, project, repository: 'frontend');

    starting.offerOnly({'core'}, '1 repository names no central address.');

    // Opened for frontend, the form showed it fixed; gone from the offer, it showed nothing and failed.
    expect(starting.openedForRepository, isNull);
    expect(starting.repository, 'core', reason: 'the only one offered needs no choosing');
  });

  test("a suggested name never reuses one of the project's tasks, and is one a task can have", () async {
    final machine = FakeBackend(<Task>[
      // As a machine lists them: the container's name, and the name a person gave it as `task`.
      Task.from(
        said(contract.Task.fromJson, const <String, dynamic>{
          'name': 'porelo-checkout-payments-api',
          'task': 'payments-api',
          'project': 'checkout',
        }),
      ),
      Task.from(
        said(contract.Task.fromJson, const <String, dynamic>{
          'name': 'porelo-checkout-payments-api-2',
          'task': 'payments-api-2',
          'project': 'checkout',
        }),
      ),
      Task.from(
        said(contract.Task.fromJson, const <String, dynamic>{
          'name': 'porelo-another-github',
          'task': 'github',
          'project': 'another',
        }),
      ),
    ]);
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'checkout',
        'file': '/home/me/checkout/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': '.github'},
          <String, dynamic>{'name': 'payments-api'},
        ],
      }),
    );
    machine.theProjectsItHas = <Project>[project];
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, project);

    starting.chooseRepository('.github');
    expect(starting.name, 'github', reason: "another project's task does not count");
    expect(starting.nameProblem, isNull);

    starting.chooseRepository('payments-api');
    expect(starting.name, 'payments-api-3');
  });

  // Harm: the machine cannot see a checkout here, and work on it would start from a branch the person is not on.
  group('a checkout on this computer', () {
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'checkout',
        'file': '/home/me/checkout/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'checkout', 'own': true, 'upstream': 'git@forge.example:me/checkout.git'},
          <String, dynamic>{'name': 'payments-api', 'upstream': 'git@forge.example:me/payments-api.git'},
          <String, dynamic>{'name': 'web', 'upstream': 'https://forge.example/me/web'},
        ],
      }),
    );

    Future<(FakeBackend, StartWork)> opened() async {
      final machine = FakeBackend(const <Task>[])..theProjectsItHas = <Project>[project];
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, project);
      return (machine, starting);
    }

    Future<String?> startedFrom(FakeBackend machine, StartWork starting) async {
      starting
        ..mode = Mode.shell
        ..callIt('work');
      await starting.askAgain();
      unawaited(starting.begin(machine).listen((_) {}).asFuture<void>());
      await pumpEventQueue();
      return machine.startedFrom.single;
    }

    CheckoutHere on(String? branch) => CheckoutHere(branch: branch, origin: 'git@elsewhere.example:me/x.git');

    test('names its branch for the repository it was put in as, and for no other', () async {
      final (machine, starting) = await opened();
      starting.takeInDefault(project, 'web', checkout: on('feature/x').putInAs('web'));
      expect(starting.checkoutBranch, 'feature/x');
      starting.chooseRepository('payments-api');
      expect(starting.checkoutBranch, isNull);
      starting.chooseRepository('web');
      expect(await startedFrom(machine, starting), 'feature/x');
    });

    test('a detached checkout names none', () async {
      final (_, starting) = await opened();
      starting.takeInDefault(project, 'web', checkout: on(null).putInAs('web'));
      expect(starting.checkoutBranch, isNull);
    });

    test('work opened another way names none', () async {
      final (machine, starting) = await opened();
      starting.chooseRepository('web');
      expect(await startedFrom(machine, starting), isNull);
    });
  });

  group('the agent the machine found', () {
    Future<StartWork> opened(FakeBackend machine) async {
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      return starting;
    }

    const found = Readiness(
      ready: true,
      outcome: StartOutcome.ready,
      agent: 'codex',
      provider: 'openai',
      credential: 'openai',
      detail: '',
      agentSource: 'SIGNED_IN',
      agentFoundIn: '/home/person/.codex/auth.json',
    );

    _Asked machineWith(Readiness answer, {List<Map<String, dynamic>> agents = const <Map<String, dynamic>>[]}) =>
        _Asked(
          agents.isEmpty
              ? <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'claude'},
                  <String, dynamic>{'name': 'codex'},
                ]
              : agents,
        )..nextReadiness = answer;

    test('nothing is filled in, and the form asks and starts with no agent', () async {
      // Harm: a person signed in to one agent gets Claude Code anyway, because the form named it first.
      final machine = machineWith(found);
      final starting = await opened(machine);
      starting
        ..mode = Mode.agent
        ..callIt('work');
      await starting.askAgain();

      expect(starting.agent, isNull);
      expect(machine.askedFor.toSet(), <String?>{null});
      expect(starting.ready, isTrue, reason: 'the machine chose');
      expect(starting.agentToRun, 'codex');
      unawaited(starting.begin(machine).listen((_) {}).asFuture<void>());
      await pumpEventQueue();
      expect(machine.starts.single.agent, isNull, reason: 'the start chooses as the question did');
    });

    test('an older machine names an agent with no source, and the person must pick one', () async {
      // Harm: a guess at an agent the machine never said it chose, started as if it had.
      final starting = await opened(
        machineWith(
          const Readiness(
            ready: true,
            outcome: StartOutcome.ready,
            agent: 'codex',
            provider: '',
            credential: '',
            detail: '',
          ),
        ),
      );
      starting
        ..mode = Mode.agent
        ..callIt('work');

      expect(starting.ready, isFalse);
      starting.chooseAgent('codex');
      expect(starting.ready, isFalse, reason: 'nothing starts before the machine has answered about the pick');
      await starting.askAgain();
      expect(starting.ready, isTrue);
    });

    test('several agents leave the choice to the person, the ones signed in first', () async {
      // Harm: starting with no agent where the machine asked which, or burying the one that works.
      final starting = await opened(
        machineWith(
          const Readiness(
            ready: false,
            outcome: StartOutcome.severalAgents,
            agent: '',
            provider: '',
            credential: '',
            detail: '',
            signedIn: <String>['codex'],
          ),
        ),
      );
      starting
        ..mode = Mode.agent
        ..callIt('work');

      expect(starting.ready, isFalse);
      expect(starting.agentsInOrder.map((each) => each.name), <String>['codex', 'claude']);
    });

    test('the sign-in the form asks for is that of the agent the machine chose', () async {
      // Harm: a start that fails signed out, because no agent was picked to sign in to.
      final starting = await opened(
        machineWith(
          const Readiness(
            ready: false,
            outcome: StartOutcome.credentialMissing,
            agent: 'codex',
            provider: 'openai',
            credential: 'openai',
            detail: '',
            agentSource: 'ONLY_ONE',
          ),
          agents: <Map<String, dynamic>>[
            <String, dynamic>{'name': 'codex', 'canLogIn': true},
          ],
        ),
      );

      expect(starting.chosenAgent?.name, 'codex');
      expect(starting.needsASignIn, isTrue);
    });

    test('an agent chosen before that is gone is not swapped for the one the machine would choose', () async {
      // Harm: a start opened again runs with another agent, because its own is gone and nobody was asked.
      final machine = machineWith(found);
      final project = machine.theProjectsItHas.first;
      final starting = await opened(machine);
      starting
        ..chooseAgent('claude')
        ..callIt('work');
      await starting.askAgain();
      final pressed = starting.press()!;
      starting.close();
      machine.theAgentsItHas = [
        for (final each in machine.theAgentsItHas)
          if (each.name != 'claude') each,
      ];
      await starting.openAgain(machine, project, pressed.choices, const DaemonRefusal('a.Refusal', {}));
      starting.tryAgainAsItIs();
      await pumpEventQueue();

      expect(starting.agent, isNull);
      expect(starting.agentToRun, isNull);
      expect(starting.ready, isFalse);
    });
  });

  group('the model', () {
    Future<String?> modelSent(FakeBackend machine, StartWork starting) async {
      starting.callIt(starting.name.isEmpty ? 'more-work' : starting.name);
      await starting.askAgain();
      expect(starting.ready, isTrue, reason: '${starting.problem ?? starting.readiness?.detail}');
      unawaited(starting.begin(machine).listen((_) {}).asFuture<void>());
      await pumpEventQueue();
      return machine.startedModels.single;
    }

    // Harm: a model meant for one provider is sent where another one runs, and means nothing there.
    test('a model typed for one provider is not sent after the agent changed to another', () async {
      final machine = FakeBackend(const <Task>[])
        ..readinessOf['other-agent'] = const Readiness(
          ready: true,
          outcome: StartOutcome.ready,
          agent: 'other-agent',
          provider: 'b-provider',
          credential: 'b-provider',
          detail: '',
        );
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting
        ..callIt('work')
        ..chooseAgent('an-agent');
      await starting.askAgain();
      starting
        ..chooseModel('big-model')
        ..chooseAgent('other-agent');
      await starting.askAgain();

      expect(await modelSent(machine, starting), isNull);
    });

    // Harm: the model the machine says a start runs on for the provider that runs is not filled in, and the
    // machine's own default is taken in its place, unseen.
    test('the model the machine names for the provider that runs is filled in and sent', () async {
      final machine = FakeBackend(const <Task>[])
        ..modelsOf = <String, List<ProviderModel>>{
          'checkout/checkout': const <ProviderModel>[
            ProviderModel(provider: 'a-provider', model: 'repo-model', from: 'repository'),
          ],
        };
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first, repository: 'checkout');
      starting.chooseAgent('an-agent');
      await starting.askAgain();

      expect(machine.modelsAsked.last, (project: 'checkout', repository: 'checkout'));
      expect(starting.model, 'repo-model');
      expect(await modelSent(machine, starting), 'repo-model');
    });

    // Harm: the model the machine names for one provider is filled in and sent where another provider runs.
    test("the model of another provider is not taken, and the agent's own default is sent as none", () async {
      final machine = FakeBackend(const <Task>[])
        ..readinessOf['other-agent'] = const Readiness(
          ready: true,
          outcome: StartOutcome.ready,
          agent: 'other-agent',
          provider: 'b-provider',
          credential: 'b-provider',
          detail: '',
        )
        ..modelsOf = <String, List<ProviderModel>>{
          'checkout': const <ProviderModel>[
            ProviderModel(provider: 'a-provider', model: 'a-model', from: 'project'),
            ProviderModel(provider: 'b-provider', model: '', from: 'agent'),
          ],
        };
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting.chooseAgent('an-agent');
      await starting.askAgain();
      expect(starting.model, 'a-model');

      starting.chooseAgent('other-agent');
      await starting.askAgain();

      expect(starting.model, isEmpty, reason: 'b-provider runs on the agent default');
      expect(await modelSent(machine, starting), isNull);
    });

    // Harm: a machine older than the models a start runs on leaves the form unable to start, or fills in a model.
    test('a machine that does not say which model a start runs on leaves the field empty and starts', () async {
      final machine = FakeBackend(const <Task>[]);
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first, repository: 'checkout');
      starting.chooseAgent('an-agent');
      await starting.askAgain();

      expect(starting.model, isEmpty);
      expect(await modelSent(machine, starting), isNull);
    });

    // Harm: a model typed while the new agent's answer is out is tagged with the old agent's provider and cleared,
    // or adopted by a provider it was not typed for.
    test('a model typed after the agent changed, before the machine answered, is kept for that agent', () async {
      final machine = FakeBackend(const <Task>[])
        ..readinessOf['other-agent'] = const Readiness(
          ready: true,
          outcome: StartOutcome.ready,
          agent: 'other-agent',
          provider: 'b-provider',
          credential: 'b-provider',
          detail: '',
        );
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting
        ..callIt('work')
        ..chooseAgent('an-agent');
      await starting.askAgain();
      starting.chooseAgent('other-agent');
      starting.chooseModel('b-model');
      await pumpEventQueue();

      expect(starting.model, 'b-model', reason: 'typed for the agent chosen, it is kept for its provider');
      expect(await modelSent(machine, starting), 'b-model');
    });

    // Harm: the model of the repository before is sent for another, while the machine has not said that one's.
    test("another repository's model waits for the machine's answer for it, and is never the one before", () async {
      final project = Project.from(
        said(contract.Project.fromJson, const <String, dynamic>{
          'name': 'checkout',
          'securityClass': 'guarded',
          'file': '/srv/checkout/project.yml',
          'repositories': <Map<String, dynamic>>[
            <String, dynamic>{'name': 'checkout', 'own': true},
            <String, dynamic>{'name': 'api'},
            <String, dynamic>{'name': 'docs'},
          ],
        }),
      );
      final machine = FakeBackend(const <Task>[])
        ..theProjectsItHas = <Project>[project]
        ..modelsOf = <String, List<ProviderModel>>{
          'checkout/api': const <ProviderModel>[
            ProviderModel(provider: 'a-provider', model: 'api-model', from: 'repository'),
          ],
          'checkout/docs': const <ProviderModel>[
            ProviderModel(provider: 'a-provider', model: 'docs-model', from: 'repository'),
          ],
        };
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, project, repository: 'api');
      starting
        ..callIt('work')
        ..chooseAgent('an-agent');
      await starting.askAgain();
      expect(starting.model, 'api-model');

      final held = machine.modelsHeld = Completer<void>();
      starting.chooseRepository('docs');
      await pumpEventQueue();

      expect(starting.model, isEmpty, reason: 'the model of api is not docs');
      expect(starting.ready, isFalse, reason: 'the model of docs is not said yet');
      held.complete();
      await pumpEventQueue();
      expect(starting.model, 'docs-model');
      expect(await modelSent(machine, starting), 'docs-model');
    });

    // Harm: a model typed for one agent is sent for another whose provider the machine does not name.
    test('a model typed for one agent is not sent for another whose provider is not named', () async {
      final machine = FakeBackend(const <Task>[])
        ..readinessOf['other-agent'] = const Readiness(
          ready: true,
          outcome: StartOutcome.ready,
          agent: 'other-agent',
          provider: '',
          credential: '',
          detail: '',
        );
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting
        ..callIt('work')
        ..chooseAgent('an-agent');
      await starting.askAgain();
      starting.chooseModel('big-model');
      starting.chooseAgent('other-agent');
      await starting.askAgain();

      expect(starting.model, isEmpty);
      expect(await modelSent(machine, starting), isNull);
    });

    test('a model typed for one agent is not kept for another when the machine could not say', () async {
      final machine = FakeBackend(const <Task>[]);
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting
        ..callIt('work')
        ..chooseAgent('an-agent');
      await starting.askAgain();
      starting.chooseModel('big-model');
      machine.canStartFails = 'the vault could not be read';
      starting.chooseAgent('other-agent');
      await starting.askAgain();

      expect(starting.model, isEmpty);
    });

    // Harm: the default of the agent before stays in the field, and is sent for an agent whose provider was not said.
    test('an unchosen default goes with its agent when another is chosen and the machine cannot say more', () async {
      final machine = FakeBackend(const <Task>[])
        ..modelsOf = <String, List<ProviderModel>>{
          'checkout': const <ProviderModel>[ProviderModel(provider: 'a-provider', model: 'a-model', from: 'project')],
        };
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first, repository: 'checkout');
      starting.chooseAgent('an-agent');
      await starting.askAgain();
      expect(starting.model, 'a-model');
      machine.canStartFails = 'the vault could not be read';
      starting.chooseAgent('other-agent');
      await starting.askAgain();

      expect(starting.model, isEmpty, reason: 'the default was for the agent before');
    });
  });

  // Harm: a branch sent to another repository, or none to the right one, where the machine's own match differs.
  group('two addresses of one repository', () {
    for (final same in <(String, String)>[
      ('git@gitlab.example:group/sub/repo.git', 'https://gitlab.example/group/sub/repo'),
      ('https://gitlab.example/group/sub/repo.git', 'https://GitLab.example/group/sub/repo/'),
      ('/path/to/repo.git', '/path/to/repo/'),
      ('ssh://git@forge.example:22/me/x.git', 'git@forge.example:me/x'),
      ('https://forge.example:443/me/x', 'https://forge.example/me/x.git'),
    ]) {
      test('are one: ${same.$1} and ${same.$2}', () => expect(sameAddress(same.$1, same.$2), isTrue));
    }
    for (final other in <(String, String)>[
      ('http://127.0.0.1:3001/acme/api.git', 'http://127.0.0.1:3002/acme/api.git'),
      ('git@forge.example:me/x.git', 'git@forge.example:you/x.git'),
      ('/path/to/repo', 'git@forge.example:path/to/repo'),
      ('', ''),
    ]) {
      test('are two: ${other.$1} and ${other.$2}', () => expect(sameAddress(other.$1, other.$2), isFalse));
    }
  });
}

/// A machine whose list of agents waits until the test lets it answer, and that counts what it was asked.
class _Slow extends FakeBackend {
  _Slow() : super(const <Task>[]);

  final answer = Completer<void>();

  @override
  Future<AgentsOnTheMachine> agentsOn() async {
    await answer.future;
    return super.agentsOn();
  }
}

/// A machine that lists the agents given and remembers which agent each question named.
class _Asked extends FakeBackend {
  _Asked(List<Map<String, dynamic>> listed) : super(const <Task>[]) {
    theAgentsItHas = listed.map((each) => Agent.from(said(contract.Agent.fromJson, each))).toList();
  }

  final askedFor = <String?>[];

  @override
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    String? from,
    String? reviewOf,
    Future<void>? abandoned,
  }) {
    askedFor.add(agent);
    return super.canStart(project: project, agent: agent, task: task, repository: repository, credentials: credentials);
  }
}
