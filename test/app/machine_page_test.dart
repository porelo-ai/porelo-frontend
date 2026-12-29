import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/commands.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/host_readiness.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/machine_page.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/vault.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/world.dart';
import '../support/host_process.dart';
import '../support/said.dart';

const _machine = Machine(name: 'bench', socketPath: '/unused/bench.sock');

const _fine = Health(ready: true, probes: []);

VaultState _store({bool exists = true, bool readable = true}) =>
    VaultState(vault: '/unused', exists: exists, readable: readable, credentials: const []);

HostHolds get _restarted => HostHolds(
  holds: [StartsHold(kind: 'restart', id: 'r-1', since: DateTime.now().toUtc().toIso8601String())],
);

/// A machine whose daemon answers as it is told, and the page the window makes of it.
class _Bench {
  _Bench({this.machine = _machine, List<Task>? tasks, bool noProject = false, FakeBackend? answers})
    : backend = answers ?? FakeBackend(tasks ?? [World.aTask('porelo-demo-shell', 'demo')]) {
    fleet = FleetModel(backend, retryAfter: Duration.zero, noProject: noProject);
    addTearDown(backend.stop);
    addTearDown(fleet.dispose);
    addTearDown(readiness.dispose);
    addTearDown(vault.dispose);
  }

  final Machine machine;
  final FakeBackend backend;
  late final FleetModel fleet;
  final readiness = HostReadiness();
  final vault = Vault(keys: MemoryDeviceKeyStore());
  var checks = 0;
  var opened = 0;

  Future<void> read({Health? health = _fine, VaultState? store, bool askStore = true}) async {
    await fleet.connect();
    if (health != null) {
      backend.theHealthItReports = health;
      await readiness.look(backend);
    }
    if (askStore) {
      backend.theStoreIs = store ?? _store();
      await vault.lookAt(backend, machine.name);
    }
  }

  MachinePageModel page({List<Command> commands = const [], bool listedOnly = false, bool listed = true}) =>
      machinePage(
        machine: machine,
        fleet: listedOnly ? null : fleet,
        readiness: readiness,
        vault: vault,
        commands: commands,
        listed: listed,
        acts: MachinePageActs(
          checkAgain: () => checks++,
          open: (_) {},
          openProjects: () {},
          openMachines: () => opened++,
        ),
        projects: 1,
      );
}

Command _command(String id, {String? unavailable}) =>
    Command(id: id, label: id, group: 'Machine', unavailable: unavailable, run: () {});

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  // Harm: a person is invited to press on below a sentence that warns them not to connect, and learns to ignore it.
  test('another host key leaves trying again a plain button', () async {
    for (final (absent, filled) in [
      (const NotNow('It answers with another host key.', anotherKey: true), false),
      (const Disconnected('refused'), true),
    ]) {
      final bench = _Bench()..backend.absent = absent;
      await bench.fleet.connect();
      expect(bench.page().signal.filled, filled);
    }
  });

  // Harm: a person starts work on, or trusts, a machine the window knows nothing good of.
  group('a machine is called ready only when everything it needs was read and is fine', () {
    final notGood = <(String, MachineStanding, Future<MachinePageModel> Function())>[
      ('listed and not watched yet', MachineStanding.notRead, () async => _Bench().page(listedOnly: true)),
      ('asked for the first time', MachineStanding.notRead, () async => _Bench().page()),
      (
        'not reachable at the first try',
        MachineStanding.notAnswering,
        () async {
          final bench = _Bench()..backend.absent = const Disconnected('refused');
          await bench.fleet.connect();
          return bench.page();
        },
      ),
      (
        'gone after it answered',
        MachineStanding.notAnswering,
        () async {
          final bench = _Bench();
          await bench.read();
          bench.backend.absent = const Disconnected('gone');
          await bench.fleet.connect();
          return bench.page();
        },
      ),
      (
        'speaking another protocol',
        MachineStanding.incompatible,
        () async {
          final bench = _Bench();
          final speaksOther = FleetModel(_SpeaksOther(), retryAfter: Duration.zero);
          addTearDown(speaksOther.dispose);
          await speaksOther.connect();
          return machinePage(
            machine: bench.machine,
            fleet: speaksOther,
            readiness: bench.readiness,
            vault: bench.vault,
            commands: const [],
            acts: MachinePageActs(checkAgain: () {}, open: (_) {}, openProjects: () {}, openMachines: () {}),
            projects: 0,
          );
        },
      ),
      (
        'connected, with nothing asked yet',
        MachineStanding.beingChecked,
        () async {
          final bench = _Bench();
          await bench.read(health: null, askStore: false);
          return bench.page();
        },
      ),
      (
        'whose vault was not read',
        MachineStanding.beingChecked,
        () async {
          final bench = _Bench();
          await bench.read(askStore: false);
          return bench.page();
        },
      ),
      (
        'whose health could not be read',
        MachineStanding.notChecked,
        () async {
          final bench = _Bench();
          await bench.read(health: null);
          bench.readiness.problem = 'Refused: Busy.';
          return bench.page();
        },
      ),
      (
        'lacking what work needs',
        MachineStanding.cannotRun,
        () async {
          final bench = _Bench();
          await bench.read(
            health: const Health(
              ready: false,
              probes: [Probe(name: 'nft', state: 'MISSING', detail: 'not there', action: 'Install it')],
            ),
          );
          return bench.page();
        },
      ),
      (
        'with no vault',
        MachineStanding.noVault,
        () async {
          final bench = _Bench();
          await bench.read(store: _store(exists: false, readable: false));
          return bench.page();
        },
      ),
      (
        'whose vault is shut',
        MachineStanding.vaultShut,
        () async {
          final bench = _Bench();
          await bench.read(store: _store(readable: false));
          return bench.page();
        },
      ),
      ('prepared with no project', MachineStanding.noProject, () async => _Bench(noProject: true).page()),
      (
        'the person disconnected',
        MachineStanding.notConnected,
        () async => _Bench(
          machine: const Machine(name: 'bench', socketPath: '/unused', disconnected: true),
        ).page(),
      ),
    ];
    for (final (words, standing, make) in notGood) {
      test('one $words is ${standing.name}', () async {
        final signal = (await make()).signal;
        expect(signal.standing, standing);
        expect(signal.tone, isNot(MachineTone.good));
        expect(signal.standing.canStart, isFalse, reason: 'no work can start there');
        expect(signal.words, isNotEmpty);
        expect(signal.action!.label, isNotEmpty);
        expect(signal.action!.available, isTrue, reason: 'the one action is never one that cannot be taken');
      });
    }

    test('one with everything read and fine is ready', () async {
      final bench = _Bench();
      await bench.read();
      expect(bench.page().signal.standing, MachineStanding.ready);
      expect(bench.page().signal.tone, MachineTone.good);
      bench.page().signal.action!.run();
      expect(bench.checks, 1);
    });
  });

  // Harm: the page says that nothing is missing right above the protections that are.
  test('a ready machine says that nothing is missing only where it keeps every protection', () async {
    final whole = _Bench();
    await whole.read();
    expect(whole.page().signal.words, 'Connected, the vault is open and nothing is missing.');

    final lacking = _Bench();
    final was = lacking.backend.whatItIs;
    lacking.backend.whatItIs = ServiceInfo(
      product: was.product,
      version: was.version,
      vendor: was.vendor,
      contracts: was.contracts,
      capabilities: ContractCapabilities(functions: was.capabilities.functions, protections: const {'gate'}),
    );
    await lacking.read();
    expect(lacking.page().signal.words, 'Connected and the vault is open.');
  });

  // Harm: something that is not fine is rounded up to fine, and a run that behaves oddly has no cause to be found.
  test('a ready machine with something not fine names it', () async {
    final bench = _Bench();
    await bench.read(
      health: const Health(
        ready: true,
        probes: [Probe(name: 'disk', state: 'DEGRADED', detail: 'nearly full', action: 'Free some')],
      ),
    );
    expect(bench.page().signal.standing, MachineStanding.readyWithCaveats);
    expect(bench.page().signal.tone, MachineTone.waits);
    expect(bench.page().signal.standing.canStart, isTrue);
    expect(bench.page().signal.words, contains('Disk: nearly full. Free some.'));
  });

  // Harm: a new machine, which carries messages to no other, is told as one with a fault nobody can place.
  test('a machine without a way to carry messages is ready, and only Health says so', () async {
    final bench = _Bench();
    await bench.read(
      health: const Health(
        ready: true,
        probes: [
          Probe(
            name: 'transports',
            state: 'DEGRADED',
            detail: 'none installed, so a message reaches no peer',
            action: 'install a transport package',
          ),
        ],
      ),
    );
    expect(bench.page().signal.standing, MachineStanding.ready);
    expect(bench.page().signal.words, isNot(contains('transports')));
  });

  // Harm: a vault that did not answer is shown open from an earlier answer, and the machine called ready.
  test('a vault whose last read failed is not known, whatever it said before', () async {
    final answers = _Failing();
    final bench = _Bench(answers: answers);
    await bench.read();
    expect(bench.page().signal.standing, MachineStanding.ready);
    answers.vaultFails = true;
    await bench.vault.look(answers);
    expect(bench.page().signal.standing, MachineStanding.notChecked);
    expect(bench.page().signal.words, contains('Its vault could not be read'));
    expect(bench.page().figures.last.value, 'Not read');
  });

  // Harm: the page warns that the work could not be read while it is being read for the first time.
  test('a machine being read for the first time is not said to have refused', () async {
    final answers = _Failing()..limitsHeld = Completer<void>();
    final bench = _Bench(answers: answers);
    final connecting = bench.fleet.connect();
    await pumpEventQueue();
    expect(bench.fleet.reachability, Reachability.connected);
    expect(bench.page().signal.standing, MachineStanding.notRead);
    answers.limitsHeld!.complete();
    await connecting;
    expect(bench.page().signal.standing, isNot(MachineStanding.notRead));
  });

  // Harm: a machine that is not on the list is said to be asked, by a button that asks nothing.
  test('a machine this window does not watch says so and leads to the machines', () {
    final bench = _Bench();
    final signal = bench.page(listedOnly: true, listed: false).signal;
    expect(signal.standing, MachineStanding.notConnected);
    expect(signal.words, isNot(contains('asking')));
    signal.action!.run();
    expect(bench.opened, 1);
  });

  // Harm: time limits nobody read are told as the usual ones.
  test('time limits are not known before they were read', () async {
    const unread = Machine(name: 'never-read', socketPath: '/unused/never.sock');
    final bench = _Bench(machine: unread);
    String limits() => bench.page().details.singleWhere((each) => each.label == 'Time limits').value;
    expect(limits(), 'not read yet');
  });

  // Harm: the figures of a machine that went away read as its state now, or a machine never read is said to hold none.
  test('figures are the last known of a machine that went away, and none of one never read', () async {
    final bench = _Bench();
    expect(bench.page().figures, isEmpty);
    await bench.read();
    expect(bench.page().figuresAreOld, isFalse);
    bench.backend.absent = const Disconnected('gone');
    await bench.fleet.connect();
    expect(bench.page().figures.first.value, '1 running');
    expect(bench.page().figuresAreOld, isTrue);
    expect(bench.page().signal.words, contains('not known'), reason: 'whether its work goes on');
  });

  // Harm: a vault another machine's answer speaks of is called this machine's, and open.
  test("another machine's vault says nothing of this one", () async {
    final bench = _Bench();
    await bench.read(askStore: false);
    bench.backend.theStoreIs = _store();
    await bench.vault.lookAt(bench.backend, 'elsewhere');
    expect(bench.page().signal.standing, MachineStanding.beingChecked);
    expect(bench.page().figures.last.value, 'Not read');
  });

  // Harm: held work is hidden by the machine being fine, or a task no restart stopped is named as one it did.
  test('held work is said, with the tasks the restart stopped and no other', () async {
    final held = Task.from(
      said(contract.Task.fromJson, {
        ...wire(World.aTask('porelo-demo-held', 'demo')),
        'running': false,
        'afterRestart': 'HELD',
      }),
    );
    final bench = _Bench(tasks: [World.aTask('porelo-demo-shell', 'demo'), held]);
    bench.backend.sayHolds(_restarted);
    await bench.read();
    expect(bench.page().signal.standing, MachineStanding.held);
    expect(bench.page().heldTasks.map((task) => task.name), ['porelo-demo-held']);
  });

  // Harm: a person presses what cannot be done and nothing happens, or what takes something away stands in a menu.
  test('only what can be done is on the page, and what takes something away in no menu', () async {
    final bench = _Bench();
    await bench.read();
    final page = bench.page(
      commands: [
        _command('machine.addUser'),
        _command('machine.addDrive', unavailable: 'no way to it'),
        _command('machine.disconnect', unavailable: 'not now'),
        _command('machine.panic'),
        _command('machine.clear', unavailable: 'not now'),
        _command('machine.takeDown', unavailable: 'no way to run as root'),
        _command('machine.forget'),
      ],
    );
    expect(page.menu, isEmpty);
    // What can be added and taking Porelo off stand there with their reason where they cannot be done.
    expect(page.adds.map((each) => each.command.id), ['machine.addUser', 'machine.addDrive']);
    expect(page.adds.last.command.unavailable, 'no way to it');
    expect(page.dangers.map((danger) => danger.command.id), ['machine.panic', 'machine.forget', 'machine.takeDown']);
    expect(page.dangers.last.command.unavailable, 'no way to run as root');
  });

  // Harm: the finder leads to the machine's page for an action the page does not show, so it can be run nowhere.
  test('every action whose place is the machine page stands there once it can be taken', () async {
    final settings = Settings(MemorySettingsStore());
    addTearDown(settings.dispose);
    for (final answering in [true, false]) {
      final bench = _Bench();
      if (answering) await bench.read();
      final commands = [
        connectionCommand(machine: bench.machine, run: () {}),
        ...machineCommands(
          fleet: bench.fleet,
          canForget: true,
          reachedOverSsh: true,
          checkTheMachine: () {},
          showTheProviders: () {},
          showTheVault: () {},
          showConnections: () {},
          showDestinations: () {},
          showAgents: () {},
          startTheDaemon: () {},
          stopTheDaemon: () {},
          forget: () {},
          clearTheMachine: () {},
          vault: bench.vault,
          actOnTheVault: (_) {},
          addAUser: () {},
        ),
        giveUpHostCommand(host: 'bench', run: (_) {}, unavailable: (_) => null),
        hostProtocolCommand(project: 'demo', open: () {}, home: Home.machineMenu),
      ];
      final placed = [
        for (final command in commands)
          if (const {Home.machineMenu, Home.machineTitle}.contains(command.home) && command.available) command.id,
      ];
      expect(placed, contains(answering ? 'machine.clear' : 'machine.start'), reason: 'something is looked for');
      final page = bench.page(commands: commands);
      final shown = {
        page.signal.action!.id,
        for (final command in page.menu) command.id,
        for (final each in page.adds) each.command.id,
        for (final danger in page.dangers) danger.command.id,
      };
      expect(placed.where((id) => !shown.contains(id)), isEmpty, reason: 'answering: $answering');
      expect(page.menu.where((command) => command.danger), isEmpty);
      expect(page.dangers.where((danger) => !danger.command.danger), isEmpty, reason: 'drawn as one in the finder too');
    }
  });

  // Harm: a picture of the page shown to somebody else names the person's account and socket on the machine.
  test('the socket stands only among what the information button shows', () async {
    final bench = _Bench();
    await bench.read();
    final page = bench.page();
    expect(page.details.map((detail) => detail.value), contains(_machine.socketPath));
    final shown = [
      page.name,
      page.kind,
      page.signal.title,
      page.signal.words,
      for (final each in page.figures) each.detail,
    ];
    expect(shown.join(' '), isNot(contains(_machine.socketPath)));
  });

  // Harm: a setup that stopped reads as still going on, so nobody moves it on; or Porelo cannot be taken off its server.
  test('a setup that goes on is watched, and one that stopped is moved on or taken down', () async {
    final process = HostProcess();
    final session = HostSession(executable: 'fake', arguments: const [], start: (_, _) async => process);
    final run = HostPreparation(
      project: 'demo',
      session: session,
      record: const HostUpRecord(hostName: 'bench', givenAddress: '203.0.113.7', givenHostKey: 'ssh-ed25519 AAAA'),
    );
    addTearDown(session.dispose);
    final commands = [_command('host.protocol'), _command('host.retry'), _command('host.takeDown')];
    final running = session.up();
    await pumpEventQueue();
    process
      ..line(
        const host.Step(
          'plan',
          host.StepState.plan,
          steps: [host.PlannedStep('install', 'Install what it needs'), host.PlannedStep('agent', 'Install Porelo')],
        ),
      )
      ..line(const host.Step('install', host.StepState.started, words: 'Install what it needs'));
    await pumpEventQueue();
    var page = preparationPage(run, commands: commands);
    expect(page.signal.standing, MachineStanding.preparing);
    expect(page.menu, isEmpty, reason: 'a machine being prepared has no small menu');
    expect(page.signal.action!.id, 'host.protocol');
    expect(page.dangers, isEmpty);
    expect(page.steps.map((step) => step.done), [false, null]);
    process
      ..line(const host.Step('install', host.StepState.refused, words: 'No room left'))
      ..end(65);
    await running;
    page = preparationPage(run, commands: commands);
    expect(page.signal.standing, MachineStanding.preparationStopped);
    expect(page.signal.tone, MachineTone.bad);
    expect(page.signal.action!.id, 'host.retry');
    expect(page.dangers.map((danger) => danger.command.id), ['host.takeDown']);
  });
}

/// A daemon whose vault can fail to answer, and whose limits can be slow.
class _Failing extends FakeBackend {
  _Failing() : super([World.aTask('porelo-demo-shell', 'demo')]);

  bool vaultFails = false;
  Completer<void>? limitsHeld;

  @override
  Future<VaultState> credentials() => vaultFails ? Future.error(const Disconnected('gone')) : super.credentials();

  @override
  Future<String> limitsLine() async {
    await limitsHeld?.future;
    return super.limitsLine();
  }
}

/// A daemon that answers in a way this window does not know.
class _SpeaksOther extends FakeBackend {
  _SpeaksOther() : super(const []);

  @override
  Future<ServiceInfo> open() => throw StateError('speaks another protocol');
}
