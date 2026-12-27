import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/central_release.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/installation.dart';
import 'package:porelo_frontend/src/app/installation_commands.dart';
import 'package:porelo_frontend/src/app/installation_run.dart';
import 'package:porelo_frontend/src/app/machine_watch.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart' show FakeBackend;
import '../support/entry_process.dart';

const _run = '20261213T080600Z-3f9a1c0b';

const _ubuntu = Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu');

/// A pause no other timer has, so a test can watch the timers of the new tries alone.
const _marked = Duration(minutes: 7, seconds: 3);

const _before = Installation(
  kind: InstallationKind.local,
  features: [Feature(name: 'matrix', state: FeatureState.installed)],
);

const _after = Installation(
  kind: InstallationKind.local,
  features: [Feature(name: 'matrix', state: FeatureState.absent)],
);

const _plan = {
  'state': 'plan',
  'steps': [
    {'task': 'one', 'text': 'Doing one', 'seconds': 1, 'part': 'matrix'},
  ],
};

/// A machine whose answer on its installation the test holds back, where it set [answer].
class _Held extends FakeBackend {
  _Held() : super(const []);

  Completer<Installation>? answer;

  /// Holds back the removal of a credential, where the test set it.
  Completer<void>? removal;

  @override
  Future<CredentialForgotten> credentialForget(String id) async {
    await removal?.future;
    return super.credentialForget(id);
  }

  @override
  Future<Installation> installation() => answer?.future ?? super.installation();
}

void main() {
  late _Held backend;
  late Machines machines;
  late MachineWatch watch;
  late List<EntryProcess> started;
  late bool open;

  List<EntryProcess> follows() => [
    for (final entry in started)
      if (entry.command.contains('follow')) entry,
  ];

  /// Waits for [what], however loaded this computer is.
  Future<void> until(bool Function() what, String words) async {
    final by = DateTime.now().add(const Duration(seconds: 20));
    while (!what()) {
      if (DateTime.now().isAfter(by)) fail('Timed out waiting for $words');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// Long enough for whatever would come on its own to come.
  Future<void> aWhile() => Future<void>.delayed(const Duration(milliseconds: 150));

  bool connected() => machines.fleet.reachability == Reachability.connected;

  Future<void> drops() async {
    backend.absent = const Disconnected('Connection refused');
    backend.lose();
    await until(() => !connected(), 'the loss');
  }

  Future<void> comesBack() async {
    backend.absent = null;
    await until(connected, 'the connection');
  }

  Future<void> watched([List<Duration>? pauses]) async {
    backend = _Held()..theInstallationItReports = _before;
    started = [];
    open = true;
    machines = Machines(
      Settings(MemorySettingsStore()),
      reach: (_) => backend,
      retryAfter: const Duration(milliseconds: 5),
    );
    final shell = ShellModel();
    watch = MachineWatch(
      machines: machines,
      shell: shell,
      keys: MemoryDeviceKeyStore.new,
      homeserversChanged: () {},
      centralReleases: CentralReleases(),
      leaveSignIns: () {},
      forgetPages: (_) {},
      sectionReadAt: {},
      identitiesHere: () => null,
      readIdentitiesHere: () async {},
      hostConnections: () => null,
      organization: () => null,
      dropOriginsNotOf: (_) {},
      leaveProjects: () {},
      leaveMachines: () {},
      changed: () {},
      afterTheFrame: (run) => run(),
      daemonLife: () => throw StateError('No daemon is started here.'),
      goToHealth: () {},
      notWatchedYet: (_) {},
      unlock: (_) async {},
      open: () => open,
      startEntry: (command) async {
        final entry = EntryProcess(command);
        started.add(entry);
        return entry;
      },
      pauses: pauses ?? const [Duration(milliseconds: 5), Duration(milliseconds: 10), Duration(milliseconds: 20)],
    );
    machines.addListener(watch.machineChanged);
    // A test may make them anew, and each is let go of once.
    final (listed, watching) = (machines, watch);
    addTearDown(() {
      open = false;
      listed.removeListener(watching.machineChanged);
      watching.dispose();
      for (final of in watching.tools.values) {
        watching.release(of);
      }
      listed.dispose();
      shell.dispose();
    });
    await until(connected, 'the first connection');
  }

  setUp(watched);

  Future<void> addsUbuntu() async {
    await machines.add(_ubuntu);
    await until(() => machines.watching(_ubuntu)?.reachability == Reachability.connected, 'the second machine');
  }

  /// Starts taking out the homeserver and leaves the run followed, not ended.
  Future<({Future<void> gone})> removing({Machine? on}) async {
    final machine = on ?? machines.current;
    await watch.readMachineSection(machine, MachineSection.installation);
    final planned = watch.planInstallation(machine, const RemoveFeature('matrix'));
    await until(() => started.length == 1, 'the plan');
    started.last
      ..line(_plan)
      ..end(0);
    await planned;
    final gone = watch.goInstallation(machine, null);
    await until(() => started.length == 2, 'the start');
    started.last
      ..line({'state': 'run', 'run': _run})
      ..end(0);
    await until(() => follows().length == 1, 'the follow');
    return (gone: gone);
  }

  void ends(EntryProcess entry) => entry
    ..line({'state': 'end', 'run': _run, 'exit': 0})
    ..end(0);

  // Harm: a host is asked as a computer of one's own, or a person is asked nothing about its set-up, on a guess.
  // Harm: rows nobody asked for again carry the time of now, and look fresh once the machine is gone.
  test('credentials looked at while one is removed are not dated anew', () async {
    await watched();
    const one = CredentialRecord(
      id: 'one',
      instance: CredentialInstance(adapter: 'git', address: 'https://one.example.org/'),
      kind: 'token',
      source: 'FILE',
      location: '/one',
    );
    backend.theRecords = [one];
    final machine = machines.current;
    await watch.readMachineSection(machine, MachineSection.credentials);
    expect(watch.sectionReadAt, hasLength(1), reason: 'the first look read them');
    watch.sectionReadAt.clear();
    backend.removal = Completer<void>();
    final removed = watch.toolsFor(machine).connections.remove(backend, one);
    await aWhile();
    await watch.readMachineSection(machine, MachineSection.credentials);
    expect(watch.sectionReadAt, isEmpty);
    backend.removal!.complete();
    await removed;
    await watch.readMachineSection(machine, MachineSection.credentials);
    expect(watch.sectionReadAt, hasLength(1));
  });

  test('no change is asked while the installation is not read', () async {
    final machine = machines.current;
    await watch.planInstallation(machine, const InstallFeature('matrix'));
    expect(started, isEmpty);
    expect(watch.installationRunOf(machine)!.problem, contains('is not read'));
  });

  // Harm: a run that restarts Porelo leaves the list of before standing as the present state, for ever.
  test('the installation a run changed is read once the machine is connected again', () async {
    final (:gone) = await removing();
    await drops();
    final asked = backend.installationAsked;
    backend.theInstallationItReports = _after;
    ends(follows().single);
    await gone;
    final installation = watch.toolsFor(machines.current).installation;
    expect(backend.installationAsked, asked, reason: 'nobody answers yet');
    expect(installation.said, isNull, reason: 'what was read before is not the present state');
    expect(installation.last, _before);
    await comesBack();
    await until(() => installation.said == _after, 'the new state');
    expect(installation.last, isNull);
    await aWhile();
    expect(backend.installationAsked, asked + 1);
  });

  // Harm: the one read after a run meets the daemon as it goes down, and is never made again.
  test('a read after a run that lost the connection stays awaited until it is made', () async {
    final (:gone) = await removing();
    backend.installationRefused = const Disconnected('the daemon went away');
    ends(follows().single);
    await gone;
    final installation = watch.toolsFor(machines.current).installation;
    expect(installation.awaited, isTrue);
    expect(installation.said, isNull);
    await drops();
    backend
      ..installationRefused = null
      ..theInstallationItReports = _after;
    await comesBack();
    await until(() => installation.said == _after, 'the new state');
    expect(installation.awaited, isFalse);
  });

  // Harm: the page goes on waiting for a read whose answer came and could not be read.
  test('a read after a run whose answer cannot be read is said, and nothing more is waited for', () async {
    final installation = MachineInstallation()..changedByARun();
    addTearDown(installation.dispose);

    await installation.look(FakeBackend(const <Task>[])..installationRefused = const UnreadableAnswer('cut short'));

    expect(installation.awaited, isFalse);
    expect(installation.said, isNull);
    expect(
      installation.problem,
      allOf(contains('cannot read'), contains('cut short'), isNot(contains('Lost contact'))),
    );
  });

  // Harm: an answer asked for before the run ended, or before the connection was lost, stands as the present state.
  test('an answer of before the run\'s end, or of a lost connection, is not taken for the new state', () async {
    final (:gone) = await removing();
    final installation = watch.toolsFor(machines.current).installation;
    final early = backend.answer = Completer<Installation>();
    final reading = watch.readMachineSection(machines.current, MachineSection.installation);
    await until(() => installation.busy, 'the read');
    await drops();
    ends(follows().single);
    await gone;
    early.complete(_before);
    await reading;
    expect(installation.said, isNull, reason: 'it was asked before the run ended');
    expect(installation.awaited, isTrue);

    final late = backend.answer = Completer<Installation>();
    await comesBack();
    await until(() => installation.busy, 'the read after the connection');
    await drops();
    backend
      ..answer = null
      ..theInstallationItReports = _after;
    await comesBack();
    await until(() => installation.said == _after, 'the new state');
    late.completeError(const Disconnected('the daemon went away'));
    await aWhile();
    expect(installation.said, _after);
    expect(installation.problem, isNull);
  });

  // Harm: a read porelo refused shows the features of before as if they still stood.
  test('a read after a run that is refused shows nothing of before', () async {
    final (:gone) = await removing();
    backend.installationRefused = const DaemonRefusal('org.porelo.machine.InstallationUnread', {'reason': 'x'});
    ends(follows().single);
    await gone;
    final installation = watch.toolsFor(machines.current).installation;
    expect(installation.last, isNull);
    expect(installation.awaited, isFalse);
    expect(installation.problem, contains('InstallationUnread'));
  });

  // Harm: the window starts one ssh after another without end, or never sees how a run as root ended.
  test('a run lost sight of is followed again on a new connection and on Read again, and never by itself', () async {
    final (:gone) = await removing();
    follows().last.end(255);
    await gone;
    await aWhile();
    expect(follows(), hasLength(1), reason: 'its own end follows nothing');

    await drops();
    await comesBack();
    await until(() => follows().length == 2, 'the follow after the connection');
    follows().last.end(255);
    await aWhile();
    expect(follows(), hasLength(2));

    await watch.readMachineSection(machines.current, MachineSection.installation);
    await until(() => follows().length == 3, 'the follow after Read again');
    ends(follows().last);
    final run = watch.installationRunOf(machines.current)!;
    await until(() => run.phase == InstallationRunPhase.done, 'the end');
    expect(machines.settings.installationRun(machines.current.name), isNull);

    await drops();
    await comesBack();
    await aWhile();
    expect(follows(), hasLength(3), reason: 'an ended run is followed no more');
  });

  // Harm: a closed window goes on starting programs.
  test('a closed window follows nothing on a new connection', () async {
    final (:gone) = await removing();
    follows().last.end(255);
    await gone;
    open = false;
    await drops();
    await comesBack();
    await aWhile();
    expect(follows(), hasLength(1));
  });

  // Harm: the list of before stands for ever over a machine that is connected, with every change held back.
  test('a read still owed on a connected machine is tried a few times, then says its problem', () async {
    final (:gone) = await removing();
    final asked = backend.installationAsked;
    backend.installationRefused = const Disconnected('the daemon went away');
    ends(follows().single);
    await gone;
    final installation = watch.toolsFor(machines.current).installation;
    await until(() => backend.installationAsked == asked + 4, 'the tries');
    await aWhile();
    expect(backend.installationAsked, asked + 4, reason: 'the read and one try for each pause');
    expect(installation.problem, contains('Lost contact'));
    expect(installation.last, isNull, reason: 'nothing still comes that the list of before would wait for');

    // A new connection is a new reason to read.
    await drops();
    backend
      ..installationRefused = null
      ..theInstallationItReports = _after;
    await comesBack();
    await until(() => installation.said == _after, 'the new state');
  });

  test('a read still owed that a new try makes is tried no more', () async {
    final (:gone) = await removing();
    final asked = backend.installationAsked;
    backend.installationRefused = const Disconnected('the daemon went away');
    ends(follows().single);
    await gone;
    backend
      ..installationRefused = null
      ..theInstallationItReports = _after;
    final installation = watch.toolsFor(machines.current).installation;
    await until(() => installation.said == _after, 'the new state');
    await aWhile();
    expect(backend.installationAsked, asked + 2);
  });

  // Harm: a window asks a machine it no longer shows, or one that is gone.
  for (final (reason, machine) in [
    ('the connection is lost', null),
    ('the machine is forgotten', _ubuntu),
    ('the window is closed', null),
  ]) {
    test('the wait for a new try ends once $reason', () async {
      final waits = <Timer>[];
      await runZoned(
        () async {
          await watched(const [_marked]);
          if (machine != null) await addsUbuntu();
          final (:gone) = await removing(on: machine);
          backend.installationRefused = const Disconnected('the daemon went away');
          ends(follows().single);
          await gone;
          expect(waits.single.isActive, isTrue);
          if (machine != null) {
            await machines.forget(machine);
          } else if (reason.contains('window')) {
            watch.dispose();
          } else {
            await drops();
          }
          expect(waits.single.isActive, isFalse);
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, run) {
            final timer = parent.createTimer(zone, duration, run);
            if (duration == _marked) waits.add(timer);
            return timer;
          },
        ),
      );
    });
  }

  // Harm: the end of a run as root is never seen, as its ssh ended only after the machine was connected again.
  test('a run that breaks off after the machine was connected again is followed once more', () async {
    final (:gone) = await removing();
    await drops();
    await comesBack();
    expect(follows(), hasLength(1), reason: 'it is still being followed');
    follows().last.end(255);
    await gone;
    await until(() => follows().length == 2, 'the follow on the new connection');
    follows().last.end(255);
    await aWhile();
    expect(follows(), hasLength(2), reason: 'one connection, one follow');
  });

  // Harm: a second click reads a half-changed machine as its state after the change.
  test('a start that starts nothing leaves the installation as it was read', () async {
    await addsUbuntu();
    await watch.readMachineSection(_ubuntu, MachineSection.installation);
    final planned = watch.planInstallation(_ubuntu, const RemoveFeature('matrix'));
    await until(() => started.length == 1, 'the plan');
    started.last
      ..line(_plan)
      ..end(0);
    await planned;
    final asked = backend.installationAsked;
    final gone = watch.goInstallation(_ubuntu, null);
    await watch.goInstallation(_ubuntu, null);
    final installation = watch.toolsFor(_ubuntu).installation;
    expect(installation.said, _before);
    expect(installation.awaited, isFalse);
    expect(backend.installationAsked, asked);
    await until(() => started.length == 2, 'the one start');
    started.last.end(77);
    await gone;
    expect(started, hasLength(2));
  });

  // Harm: a closed window, or one that forgot the machine, starts a program on it.
  for (final forgotten in [true, false]) {
    test(
      'a read still going when the ${forgotten ? 'machine is forgotten' : 'window is closed'} follows nothing',
      () async {
        await addsUbuntu();
        await machines.settings.keepInstallationRun('Ubuntu', _run);
        final answer = backend.answer = Completer<Installation>();
        final reading = watch.readMachineSection(_ubuntu, MachineSection.installation);
        await until(() => watch.toolsFor(_ubuntu).installation.busy, 'the read');
        if (forgotten) {
          await machines.forget(_ubuntu);
        } else {
          open = false;
        }
        answer.complete(_before);
        await reading;
        await aWhile();
        expect(started, isEmpty);
      },
    );
  }

  // Harm: a machine taken out of the window is still asked, or the answer breaks what no longer stands.
  test('a machine forgotten while its run goes is asked nothing more', () async {
    await addsUbuntu();
    final (:gone) = await removing(on: _ubuntu);
    final asked = backend.installationAsked;
    await machines.forget(_ubuntu);
    expect(follows().single.read, isFalse);
    ends(follows().single);
    await gone;
    await aWhile();
    expect(backend.installationAsked, asked);
    expect(follows(), hasLength(1));
  });

  // Harm: the reason a change is held back is replaced by one that does not hold it back.
  test('a change asked over a run that may still go on leaves that run as it stands', () async {
    final (:gone) = await removing();
    follows().last.end(255);
    await gone;
    final run = watch.installationRunOf(machines.current)!;
    final why = run.problem;
    final before = started.length;
    unawaited(watch.planInstallation(machines.current, const InstallFeature('forge')));
    await aWhile();
    expect(started, hasLength(before));
    expect(run.problem, why);
  });
}
