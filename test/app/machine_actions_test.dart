import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machine_actions.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart';
import 'package:porelo_frontend/src/app/machine_tools.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/new_connection.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/start_agents.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/vault_unlock.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_host/porelo_host.dart' show HostFilesRefused;

import '../features/support/world.dart';
import '../support/said.dart';

/// A window that records what it was asked, and goes away when the test says so.
class _Window implements MachineWindow {
  final asked = <String>[];
  bool there = true;

  /// What each terminal's program exits with.
  int? exitCode = 0;

  /// The terminals whose login reply was forwarded to the machine.
  final forwarded = <String>[];

  /// How many more times it answers that it is still there before it goes, where set.
  int? goesAfter;

  /// Called at each terminal, before it answers: a test closes the window there.
  void Function()? onTerminal;

  @override
  bool stillThere(Machine machine) {
    if (goesAfter case final left?) {
      if (left == 0) there = false;
      goesAfter = left - 1;
    }
    return there;
  }

  @override
  void notWatchedYet(Machine machine) => asked.add('not watched ${machine.name}');

  @override
  void say(String words, Machine machine) => asked.add('say $words');

  @override
  Future<int?> inATerminal(
    Machine machine, {
    required String title,
    required String explanation,
    required List<String> command,
    bool forwardsALoginReply = false,
  }) async {
    asked.add('terminal $title: ${command.join(' ')}');
    if (forwardsALoginReply) forwarded.add(command.join(' '));
    onTerminal?.call();
    return exitCode;
  }
}

/// The dialogs of forgetting, answering as the test set them and recording each.
class _Asks implements ForgetAsks {
  _Asks(this.window, {this.warning = ForgetWarning.forget, this.confirms = true, this.entry});

  final _Window window;
  final ForgetWarning warning;
  final bool confirms;
  final bool? entry;
  final asked = <String>[];

  /// Called at each question, before it answers: a test closes the window there.
  void Function()? onAsk;

  @override
  Future<ForgetWarning> warn(Machine machine) async {
    asked.add('warn');
    onAsk?.call();
    return warning;
  }

  @override
  void takeDown(Machine machine) => asked.add('take down');

  @override
  Future<bool> confirm(Machine machine) async {
    asked.add('confirm');
    onAsk?.call();
    return confirms;
  }

  @override
  Future<bool?> confirmWithTheEntry(Machine machine) async {
    asked.add('confirm with the entry');
    onAsk?.call();
    return entry;
  }

  @override
  void leave(Machine machine) => asked.add('leave');
}

/// A setup whose store command is recorded instead of run, answering [fails] where set.
class _Setup extends MachineSetup {
  _Setup({super.home, this.fails});

  final String? fails;
  final stored = <(List<String>, String)>[];

  @override
  Future<String?> storeOnTheMachine(List<String> command, String value) async {
    stored.add((command, value));
    return fails;
  }
}

/// A machine that records, in [log], each read of its vault and each read of its projects, which every read of the
/// machine starts with.
class _Logged extends FakeBackend {
  _Logged(this.log) : super(World.work);

  final List<String> log;

  @override
  Future<VaultState> credentials() {
    log.add('vault read');
    return super.credentials();
  }

  @override
  Future<List<Project>> projects() {
    log.add('machine read');
    return super.projects();
  }
}

/// A start form whose asking again is recorded.
class _StartWork extends StartWork {
  var askedAgain = 0;

  @override
  Future<void> askAgain() async => askedAgain++;
}

/// A wizard's state whose opening is recorded.
class _StartAgents extends StartAgents {
  final opened = <String>[];

  @override
  Future<void> open(FleetBackend backend, Project project) async => opened.add(project.name);
}

typedef _Open = ({
  FakeBackend backend,
  Machines machines,
  Operations operations,
  _Window window,
  MachineActions actions,
  _Setup setup,
});

Future<_Open> _open({String? home, String? storeFails, FakeBackend? on}) async {
  final backend = (on ?? FakeBackend(World.work))..nodeId = 'here';
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final setup = _Setup(home: home, fails: storeFails);
  final machines = Machines(settings, reach: (_) => backend, tunnels: FakeTunnels(), setup: setup);
  await machines.of(machines.current).untilAsked();
  final operations = Operations();
  final window = _Window();
  addTearDown(() {
    operations.dispose();
    machines.dispose();
    settings.dispose();
  });
  return (
    backend: backend,
    machines: machines,
    operations: operations,
    window: window,
    actions: MachineActions(machines: machines, operations: operations, window: window),
    setup: setup,
  );
}

const _other = Machine(name: 'other', socketPath: '/tmp/other.sock');
const _host = Machine(name: 'a-host', socketPath: '/tmp/a-host.sock', kind: 'host');
const _tunnelled = Machine(
  name: 'box',
  socketPath: '/tmp/box.sock',
  host: 'box',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);

bool _listed(Machines machines, Machine machine) => machines.all.any((each) => each.name == machine.name);

const _privateKey = '-----BEGIN OPENSSH PRIVATE KEY-----\nAAAA\n-----END OPENSSH PRIVATE KEY-----';

const _forge = CredentialInstance(adapter: 'github', address: 'https://forge.example.test/');

void main() {
  group('forgetting a machine', () {
    // Harm: the last machine forgotten leaves a frame with nothing to act on.
    test('the only machine is never forgotten, and nothing is asked', () async {
      final o = await _open();
      final asks = _Asks(o.window);

      await o.actions.forget(o.machines.current, warns: false, asks: asks);

      expect(asks.asked, isEmpty);
      expect(o.machines.all, hasLength(1));
    });

    test('a machine confirmed is left for the list first, then forgotten', () async {
      final o = await _open();
      await o.machines.add(_other);
      final asks = _Asks(o.window);

      await o.actions.forget(_other, warns: false, asks: asks);

      expect(asks.asked, <String>['confirm', 'leave']);
      expect(_listed(o.machines, _other), isFalse);
    });

    test('a machine not confirmed stays listed', () async {
      final o = await _open();
      await o.machines.add(_other);
      final asks = _Asks(o.window, confirms: false);

      await o.actions.forget(_other, warns: false, asks: asks);

      expect(asks.asked, <String>['confirm']);
      expect(_listed(o.machines, _other), isTrue);
    });

    // Harm: a step run after the person left.
    test('nothing is forgotten once the window went while it asked', () async {
      final o = await _open();
      await o.machines.add(_other);
      final asks = _Asks(o.window)..onAsk = () => o.window.there = false;

      await o.actions.forget(_other, warns: false, asks: asks);

      expect(asks.asked, <String>['confirm']);
      expect(_listed(o.machines, _other), isTrue);
    });

    test('a host without a warning or a written entry is forgotten without a question', () async {
      final o = await _open();
      await o.machines.add(_host);
      final asks = _Asks(o.window);

      await o.actions.forget(_host, warns: false, asks: asks);

      expect(asks.asked, <String>['leave']);
      expect(_listed(o.machines, _host), isFalse);
    });

    // Harm: a machine forgotten while its take-down was what the person chose.
    test('a warned host taken down instead stays listed', () async {
      final o = await _open();
      await o.machines.add(_host);
      final asks = _Asks(o.window, warning: ForgetWarning.takeDown);

      await o.actions.forget(_host, warns: true, asks: asks);

      expect(asks.asked, <String>['warn', 'take down']);
      expect(_listed(o.machines, _host), isTrue);
    });

    test('nothing is forgotten or taken down once the window went during the warning', () async {
      final o = await _open();
      await o.machines.add(_host);
      final asks = _Asks(o.window, warning: ForgetWarning.takeDown)..onAsk = () => o.window.there = false;

      await o.actions.forget(_host, warns: true, asks: asks);

      expect(asks.asked, <String>['warn']);
      expect(_listed(o.machines, _host), isTrue);
    });

    test('a warning left unanswered does nothing', () async {
      final o = await _open();
      await o.machines.add(_host);
      final asks = _Asks(o.window, warning: ForgetWarning.cancel);

      await o.actions.forget(_host, warns: true, asks: asks);

      expect(asks.asked, <String>['warn']);
      expect(_listed(o.machines, _host), isTrue);
    });

    test('a warned host forgotten all the same goes without a second question', () async {
      final o = await _open();
      await o.machines.add(_host);
      final asks = _Asks(o.window);

      await o.actions.forget(_host, warns: true, asks: asks);

      expect(asks.asked, <String>['warn', 'leave']);
      expect(_listed(o.machines, _host), isFalse);
    });

    group('with an ssh entry written here', () {
      late Directory home;
      late File config;
      const entry =
          'Host box\n    HostName box.example.test\n    User person\n'
          '    IdentityFile ~/.ssh/porelo-box\n    IdentitiesOnly yes\n';

      setUp(() {
        home = Directory.systemTemp.createTempSync('machine-actions-');
        Directory('${home.path}/.ssh').createSync();
        config = File('${home.path}/.ssh/config')
          ..writeAsStringSync('Host kept\n    HostName kept.example.test\n\n$entry');
      });
      tearDown(() => home.deleteSync(recursive: true));

      test('the entry goes only when chosen, in an operation after the machine is forgotten', () async {
        final o = await _open(home: home.path);
        await o.machines.add(_tunnelled);
        final asks = _Asks(o.window, entry: true);

        await o.actions.forget(_tunnelled, warns: false, asks: asks);
        // The entry is taken out in an operation that awaits the file system; it ends on its own time, not the queue's.
        final forgetting = o.operations.all.single;
        for (var waited = 0; forgetting.running && waited < 500; waited++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(forgetting.running, isFalse, reason: 'the operation that takes the entry out did not end');

        expect(asks.asked, <String>['confirm with the entry', 'leave']);
        expect(_listed(o.machines, _tunnelled), isFalse);
        expect(o.operations.all.single.title, 'Forget box');
        expect(config.readAsStringSync(), isNot(contains('Host box')));
        expect(config.readAsStringSync(), contains('Host kept'));
      });

      test('the entry stays when not chosen', () async {
        final o = await _open(home: home.path);
        await o.machines.add(_tunnelled);
        final asks = _Asks(o.window, entry: false);

        await o.actions.forget(_tunnelled, warns: false, asks: asks);

        expect(_listed(o.machines, _tunnelled), isFalse);
        expect(o.operations.all, isEmpty);
        expect(config.readAsStringSync(), contains('Host box'));
      });

      test('nothing is forgotten when the question was left', () async {
        final o = await _open(home: home.path);
        await o.machines.add(_tunnelled);
        final asks = _Asks(o.window);

        await o.actions.forget(_tunnelled, warns: false, asks: asks);

        expect(asks.asked, <String>['confirm with the entry']);
        expect(_listed(o.machines, _tunnelled), isTrue);
        expect(config.readAsStringSync(), contains('Host box'));
      });

      test('nothing is forgotten once the window went while it asked', () async {
        final o = await _open(home: home.path);
        await o.machines.add(_tunnelled);
        final asks = _Asks(o.window, entry: true)..onAsk = () => o.window.there = false;

        await o.actions.forget(_tunnelled, warns: false, asks: asks);

        expect(_listed(o.machines, _tunnelled), isTrue);
        expect(config.readAsStringSync(), contains('Host box'));
      });
    });

    test('only a host warns, and one without an organization read does', () async {
      final settings = Settings(MemorySettingsStore());
      await settings.load();
      addTearDown(settings.dispose);

      expect(MachineActions.warnsOnForgetting(_other, null, settings), isFalse);
      expect(MachineActions.warnsOnForgetting(_host, null, settings), isTrue);
    });
  });

  group('adding a connection', () {
    Future<(_Open, FleetModel, MachineTools)> openTools({String? storeFails}) async {
      final o = await _open(storeFails: storeFails);
      final tools = MachineTools(MemoryDeviceKeyStore());
      addTearDown(tools.dispose);
      return (o, o.machines.watching(o.machines.current)!, tools);
    }

    NewCredential asked(Storing storing, {String kind = 'token', String? key}) => NewCredential(
      id: 'cred-forge-example-test',
      instance: _forge,
      kind: kind,
      source: 'VAULT',
      storing: storing,
      key: key,
    );

    test('the wizard is given a dry run of the declaration as its check', () async {
      final (o, fleet, tools) = await openTools();

      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        ask: (check) async {
          await check(asked(Storing.nothing));
          return null;
        },
      );

      expect(o.backend.dryRuns.single.instance, _forge);
      expect(o.backend.declared, isEmpty);
    });

    // Harm: the page of the credentials reports a missing function the wizard only asked for by itself.
    test('the adapters are not asked for where the machine has no gate', () async {
      final (o, fleet, tools) = await openTools();
      o.backend.offersOnly({'Vault'});
      await fleet.connect();
      // The connection made before may still have asked for something it offered then.
      o.backend.askedBeyond.clear();
      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        ask: (_) async => null,
      );
      expect(o.backend.askedBeyond, isEmpty);
      expect(tools.connections.problem, isNull);
    });

    // Harm: a credential declared on a machine the person left.
    test('nothing is declared once the machine was left while the wizard asked', () async {
      final (o, fleet, tools) = await openTools();

      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => false,
        ask: (_) async => asked(Storing.inATerminal),
      );

      expect(o.backend.declared, isEmpty);
      expect(o.window.asked, isEmpty);
    });

    // Harm: a sign-in declares a record before the forge granted anything, or its browser cannot answer the machine.
    test(
      'a sign-in runs at the machine with its reply forwarded, declares nothing itself, and names what it stored',
      () async {
        final (o, fleet, tools) = await openTools();
        o.window.onTerminal = () => o.backend.theRecords = [
          const CredentialRecord(
            id: 'cred-forge-example-test',
            instance: _forge,
            holder: CredentialHolder.person,
            account: CredentialAccount(login: 'ada'),
            kind: 'token',
            source: 'VAULT',
            present: true,
          ),
        ];

        await o.actions.addAConnection(
          o.machines.current,
          fleet: fleet,
          tools: tools,
          stillWatching: () => true,
          ask: (_) async => asked(Storing.signIn),
        );

        expect(o.backend.declared, isEmpty);
        expect(
          o.window.forwarded.single,
          endsWith(
            'porelo credentials sign-in --instance=github@https://forge.example.test/ --id=cred-forge-example-test',
          ),
        );
        expect(fleet.status, allOf(contains('Stored cred-forge-example-test'), contains('ada')));
      },
    );

    // Harm: a sign-in that failed is reported as stored, naming a credential that was there before.
    test('a sign-in that exits non-zero says nothing was stored, whatever the machine already held', () async {
      final (o, fleet, tools) = await openTools();
      o.backend.theRecords = [
        const CredentialRecord(
          id: 'cred-forge-example-test',
          instance: _forge,
          holder: CredentialHolder.person,
          kind: 'token',
          source: 'VAULT',
          present: true,
        ),
      ];
      o.window.exitCode = 1;

      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        ask: (_) async => asked(Storing.signIn),
      );

      expect(fleet.status, contains('ended without a credential'));
      expect(fleet.status, isNot(contains('Stored')));
    });

    test('a value typed in a terminal is stored there by the declared command, then read again', () async {
      final (o, fleet, tools) = await openTools();

      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        ask: (_) async => asked(Storing.inATerminal),
      );

      expect(o.backend.declared.single.instance, _forge);
      expect(o.window.asked.single, startsWith('terminal Store cred-forge-example-test on '));
      expect(o.window.asked.single, contains('porelo credentials declare --id=cred-forge-example-test'));
    });

    test('a value declared to need nothing stored opens nothing', () async {
      final (o, fleet, tools) = await openTools();

      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        ask: (_) async => asked(Storing.nothing),
      );

      expect(o.backend.declared, hasLength(1));
      expect(o.window.asked, isEmpty);
      expect(o.setup.stored, isEmpty);
    });

    // Harm: a public key stored as the private one fails far from where it was chosen.
    test('a key that is not a private one is refused in words, and nothing is sent', () async {
      final (o, fleet, tools) = await openTools();

      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        ask: (_) async => asked(Storing.sendTheKey, kind: 'ssh-key', key: 'ssh-ed25519 AAAA person@here'),
      );

      expect(o.setup.stored, isEmpty);
      expect(fleet.status, startsWith('That is the public half of a key.'));
    });

    test('a private key is sent on standard input with its line ended, and said stored', () async {
      final (o, fleet, tools) = await openTools();

      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        ask: (_) async => asked(Storing.sendTheKey, kind: 'ssh-key', key: _privateKey),
      );

      expect(o.setup.stored.single.$2, '$_privateKey\n');
      expect(o.setup.stored.single.$1, contains('porelo'));
      expect(fleet.status, 'The key cred-forge-example-test is stored on ${o.machines.current.name}.');
    });

    test('a key the machine would not store is said, and answered', () async {
      final (o, fleet, tools) = await openTools(storeFails: 'vault is shut');
      await tools.connections.declare(fleet.backend, asked(Storing.sendTheKey, kind: 'ssh-key'));

      final why = await o.actions.sendAKey(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        pasted: _privateKey,
      );

      expect(why, 'Storing the key did not work: vault is shut');
      expect(fleet.status, 'Storing the key did not work: vault is shut');
    });

    test('a key file that cannot be read is answered before anything is sent', () async {
      final (o, fleet, tools) = await openTools();
      await tools.connections.declare(fleet.backend, asked(Storing.sendTheKey, kind: 'ssh-key'));

      final why = await o.actions.sendAKey(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        file: '/nonexistent/porelo-key',
      );

      expect(why, startsWith('That key could not be read: '));
      expect(o.setup.stored, isEmpty);
    });

    test('nothing is sent while nothing is declared', () async {
      final (o, fleet, tools) = await openTools();

      final why = await o.actions.sendAKey(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        pasted: _privateKey,
      );

      expect(why, 'This machine is not one keys are sent to from here.');
      expect(o.setup.stored, isEmpty);
    });

    test('copying on the machine says whether it worked', () async {
      final (o, fleet, tools) = await openTools(storeFails: 'no such file');

      await o.actions.addAConnection(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        ask: (_) async => asked(Storing.onTheMachine),
      );

      expect(o.setup.stored.single.$2, '');
      expect(fleet.status, 'Copying the key into the vault did not work: no such file');
    });
  });

  group('storing the credential a start lacks', () {
    Readiness lacking({List<String> storeCommand = const <String>[], String provider = 'an-agent'}) => Readiness(
      ready: false,
      outcome: const StartOutcome('MISSING_CREDENTIAL'),
      agent: 'an-agent',
      provider: provider,
      credential: 'an-agent.oauth',
      detail: '',
      storeCommand: storeCommand,
    );

    test("the machine's own store command runs in a terminal, then the start is asked again", () async {
      final o = await _open();
      final starting = _StartWork()..readiness = lacking(storeCommand: const <String>['porelo', 'vault', 'put', 'x']);
      addTearDown(starting.dispose);

      await o.actions.storeTheCredentialToStart(o.machines.current, starting: starting, formStillOn: () => true);

      expect(o.window.asked, <String>['terminal Store an-agent.oauth: porelo vault put x']);
      expect(starting.askedAgain, 1);
    });

    // Harm: a start asked again on a form the person closed.
    test('the start is not asked again once the form was closed during the terminal', () async {
      final o = await _open();
      var open = true;
      o.window.onTerminal = () => open = false;
      final starting = _StartWork()..readiness = lacking(storeCommand: const <String>['porelo', 'vault', 'put', 'x']);
      addTearDown(starting.dispose);

      await o.actions.storeTheCredentialToStart(o.machines.current, starting: starting, formStillOn: () => open);

      expect(o.window.asked, hasLength(1));
      expect(starting.askedAgain, 0);
    });

    test("without a command of its own, the provider's line runs as the machine wrote it", () async {
      final o = await _open();
      final starting = _StartWork()..readiness = lacking(provider: 'other-provider');
      addTearDown(starting.dispose);

      await o.actions.storeTheCredentialToStart(o.machines.current, starting: starting, formStillOn: () => true);

      expect(o.window.asked.single, contains("sh -c porelo vault put other-provider --type oauth"));
      expect(starting.askedAgain, 1);
    });

    test('providers refused are said, and no terminal opens', () async {
      final o = await _open();
      o.backend.providersRefused = true;
      final starting = _StartWork()..readiness = lacking();
      addTearDown(starting.dispose);

      await o.actions.storeTheCredentialToStart(o.machines.current, starting: starting, formStillOn: () => true);

      expect(
        o.window.asked.single,
        startsWith('say The machine could not say how to store a credential for an-agent: '),
      );
      expect(starting.askedAgain, 0);
    });

    test('a provider the machine does not list is said, and no terminal opens', () async {
      final o = await _open();
      final starting = _StartWork()..readiness = lacking(provider: 'unknown-agent');
      addTearDown(starting.dispose);

      await o.actions.storeTheCredentialToStart(o.machines.current, starting: starting, formStillOn: () => true);

      expect(o.window.asked, isEmpty);
      expect(
        o.machines.watching(o.machines.current)!.status,
        contains('names no way to store a credential for unknown-agent.'),
      );
    });

    test('no terminal opens for a form closed while the machine answered', () async {
      final o = await _open();
      final starting = _StartWork()..readiness = lacking();
      addTearDown(starting.dispose);

      await o.actions.storeTheCredentialToStart(o.machines.current, starting: starting, formStillOn: () => false);

      expect(o.window.asked, isEmpty);
      expect(starting.askedAgain, 0);
    });
  });

  group('starting the agents', () {
    Project carried(String name) => Project.from(
      said(contract.Project.fromJson, <String, dynamic>{
        'name': name,
        'securityClass': 'guarded',
        'file': '',
        'carried': true,
      }),
    );

    test('a carried project is taken first, then the wizard opens on it and what it left is said', () async {
      final o = await _open();
      o.backend
        ..theProjectsItHas = <Project>[...o.backend.theProjectsItHas, carried('shared')]
        ..takeAnswers = const TakenProject(file: '/home/person/.local/state/porelo/shared/project.yml');
      final fleet = o.machines.watching(o.machines.current)!;
      final starting = _StartAgents();
      addTearDown(starting.dispose);
      final steps = <String>[];

      await o.actions.startTheAgents(
        o.machines.current,
        'shared',
        fleet: fleet,
        starting: starting,
        signInOn: (_) => steps.add('sign-in put on the machine'),
        openWizard: (wizard) async {
          steps.add('wizard opened on ${starting.opened.join()}');
          wizard.left = 'One agent was not started.';
        },
      );

      expect(o.backend.taken, <String>['shared']);
      expect(steps, <String>['sign-in put on the machine', 'wizard opened on shared']);
      expect(o.window.asked, <String>['say One agent was not started.']);
      expect(starting.left, isNull);
      expect(starting.signing.attachHere, isNull);
    });

    test('a project that cannot be taken is said, and no wizard opens', () async {
      final o = await _open();
      o.backend
        ..theProjectsItHas = <Project>[...o.backend.theProjectsItHas, carried('shared')]
        ..takeAnswers = const TakenProject(words: 'the forge refused the token');
      final fleet = o.machines.watching(o.machines.current)!;
      final starting = _StartAgents();
      addTearDown(starting.dispose);
      var opened = false;

      await o.actions.startTheAgents(
        o.machines.current,
        'shared',
        fleet: fleet,
        starting: starting,
        signInOn: (_) {},
        openWizard: (_) async => opened = true,
      );

      expect(fleet.status, 'shared could not be taken on this machine: the forge refused the token');
      expect(opened, isFalse);
      expect(starting.opened, isEmpty);
    });

    test('a project whose agents cannot be started at one click is said, and no wizard opens', () async {
      final o = await _open();
      final fleet = o.machines.watching(o.machines.current)!;
      final starting = _StartAgents();
      addTearDown(starting.dispose);
      var opened = false;

      await o.actions.startTheAgents(
        o.machines.current,
        'checkout',
        fleet: fleet,
        starting: starting,
        signInOn: (_) {},
        openWizard: (_) async => opened = true,
      );

      expect(fleet.status, StartAgents.whyNot(MachineActions.listed(fleet, 'checkout')));
      expect(opened, isFalse);
    });

    // Harm: a step run after the person left.
    test('nothing is taken once the window went while the machine was read again', () async {
      final o = await _open();
      o.backend.theProjectsItHas = <Project>[...o.backend.theProjectsItHas, carried('shared')];
      o.window.there = false;
      final fleet = o.machines.watching(o.machines.current)!;
      final starting = _StartAgents();
      addTearDown(starting.dispose);

      await o.actions.startTheAgents(
        o.machines.current,
        'shared',
        fleet: fleet,
        starting: starting,
        signInOn: (_) {},
        openWizard: (_) async {},
      );

      expect(o.backend.taken, isEmpty);
      expect(starting.opened, isEmpty);
    });

    test('no wizard opens once the window went while the project was taken', () async {
      final o = await _open();
      o.backend
        ..theProjectsItHas = <Project>[...o.backend.theProjectsItHas, carried('shared')]
        ..takeAnswers = const TakenProject(file: '/home/person/.local/state/porelo/shared/project.yml');
      final fleet = o.machines.watching(o.machines.current)!;
      final starting = _StartAgents();
      addTearDown(starting.dispose);
      var opened = false;
      // There once, after the machine was read again; gone after the take.
      o.window.goesAfter = 1;

      await o.actions.startTheAgents(
        o.machines.current,
        'shared',
        fleet: fleet,
        starting: starting,
        signInOn: (_) {},
        openWizard: (_) async => opened = true,
      );

      expect(o.backend.taken, <String>['shared']);
      expect(opened, isFalse);
      expect(o.window.asked, isEmpty);
    });

    test('a machine too old to take a project says so', () async {
      final o = await _open();
      o.backend
        ..theProjectsItHas = <Project>[...o.backend.theProjectsItHas, carried('shared')]
        ..takesNoProject = true;
      final fleet = o.machines.watching(o.machines.current)!;
      await fleet.refresh(quietly: true);

      expect(
        await MachineActions.takeIfCarried(fleet, 'shared'),
        'This machine carries shared, and starting there from here needs a newer Porelo on it.',
      );
      expect(await MachineActions.takeIfCarried(fleet, 'checkout'), isNull);
    });
  });

  group('making the vault', () {
    Future<(_Open, FleetModel, MachineTools, List<String>)> openLogged() async {
      final log = <String>[];
      final o = await _open(on: _Logged(log));
      final tools = MachineTools(MemoryDeviceKeyStore());
      addTearDown(tools.dispose);
      o.window.onTerminal = () => log.add('terminal');
      await pumpEventQueue();
      log.clear();
      return (o, o.machines.watching(o.machines.current)!, tools, log);
    }

    // Harm: a rented server's vault, which its setup makes from the secrets file, made by hand here.
    test('a machine with no command to make it opens no terminal and reads nothing', () async {
      final (o, fleet, tools, log) = await openLogged();

      await o.actions.makeTheVault(_host, fleet: fleet, tools: tools, stillWatching: () => true);

      expect(o.window.asked, isEmpty);
      expect(log, isEmpty);
    });

    test('the vault is made in a terminal on the machine, then read again there', () async {
      final (o, fleet, tools, log) = await openLogged();
      final machine = o.machines.current;

      await o.actions.makeTheVault(machine, fleet: fleet, tools: tools, stillWatching: () => true);

      expect(o.window.asked, <String>['terminal Make the vault on ${machine.name}: porelo vault init']);
      expect(log, <String>['terminal', 'vault read']);
      expect(tools.vault.about, machine.name);
    });

    // Harm: a step run on tools the person left.
    test('nothing is read once the tools were left during the terminal', () async {
      final (o, fleet, tools, log) = await openLogged();
      var watching = true;
      o.window.onTerminal = () {
        log.add('terminal');
        watching = false;
      };

      await o.actions.makeTheVault(o.machines.current, fleet: fleet, tools: tools, stillWatching: () => watching);

      expect(log, <String>['terminal']);
      expect(tools.vault.state, isNull);
    });
  });

  group('unlocking the vault', () {
    Future<(_Open, FleetModel, MachineTools, List<String>)> openLogged() async {
      final log = <String>[];
      final o = await _open(on: _Logged(log));
      final tools = MachineTools(MemoryDeviceKeyStore());
      addTearDown(tools.dispose);
      await pumpEventQueue();
      log.clear();
      return (o, o.machines.watching(o.machines.current)!, tools, log);
    }

    test('a machine with no command to open it opens no terminal and reads nothing', () async {
      final (o, fleet, tools, log) = await openLogged();

      await o.actions.unlock(
        _host,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        unlockInATerminal: (command) async => log.add('terminal'),
      );

      expect(log, isEmpty);
      expect(o.window.asked, isEmpty);
    });

    test('the vault is opened in a terminal, then the vault is read, then the machine, quietly', () async {
      final (o, fleet, tools, log) = await openLogged();
      final machine = o.machines.current;
      final before = fleet.status;
      List<String>? given;

      await o.actions.unlock(
        machine,
        fleet: fleet,
        tools: tools,
        stillWatching: () => true,
        unlockInATerminal: (command) async {
          given = command;
          log.add('terminal');
        },
      );

      expect(log, <String>['terminal', 'vault read', 'machine read']);
      expect(given, unlockCommandFor(machine));
      expect(given!.join(' '), contains('porelo vault unlock'));
      expect(tools.vault.about, machine.name);
      expect(fleet.status, before, reason: 'a quiet read says nothing');
    });

    // Harm: why the vault cannot be opened escapes as an unhandled error, and the person is told nothing.
    for (final (what, refusal) in <(String, Exception)>[
      ('that cannot be written', const FormatException('The address of the machine cannot be read.')),
      ('whose files are refused', const HostFilesRefused('The folder of the keys belongs to another account.')),
    ]) {
      test('a command $what is said, opens no terminal and reads nothing', () async {
        final (o, fleet, tools, log) = await openLogged();
        final actions = MachineActions(
          machines: o.machines,
          operations: o.operations,
          window: o.window,
          unlockCommand: (_) => throw refusal,
        );

        await actions.unlock(
          o.machines.current,
          fleet: fleet,
          tools: tools,
          stillWatching: () => true,
          unlockInATerminal: (command) async => log.add('terminal'),
        );

        expect(fleet.status, switch (refusal) {
          FormatException(:final message) || HostFilesRefused(:final message) => message,
          _ => fail('no words to look for'),
        });
        expect(log, isEmpty);
        expect(tools.vault.state, isNull);
      });
    }

    // Harm: a step run on tools the person left.
    test('nothing is read once the tools were left during the terminal', () async {
      final (o, fleet, tools, log) = await openLogged();
      var watching = true;

      await o.actions.unlock(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => watching,
        unlockInATerminal: (command) async {
          log.add('terminal');
          watching = false;
        },
      );

      expect(log, <String>['terminal']);
      expect(tools.vault.state, isNull);
    });

    test('the machine is not read again once the tools were left while the vault was read', () async {
      final (o, fleet, tools, log) = await openLogged();
      // There after the terminal, gone after the vault was read.
      var asked = 0;

      await o.actions.unlock(
        o.machines.current,
        fleet: fleet,
        tools: tools,
        stillWatching: () => ++asked < 2,
        unlockInATerminal: (command) async => log.add('terminal'),
      );

      expect(log, <String>['terminal', 'vault read']);
      expect(asked, 2);
    });
  });
}
