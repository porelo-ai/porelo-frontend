// Linux only: the planner is the account's user service there; these read its runtime directory and /proc.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/planner.dart';
import 'package:porelo_frontend/src/app/planner_build.dart';
import 'package:porelo_frontend/src/app/planner_service.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_planning/porelo_planning.dart';

/// A stand-in user service: answers `systemctl --user show` with [shown], each other command by [answer], and records
/// every command it was asked to run.
class _Service {
  _Service(this.shown, {this.answer, this.osRelease = 'ID=ubuntu\n'});

  String shown;
  final Ran Function(String program, List<String> arguments)? answer;
  final String osRelease;
  final ran = <String>[];

  /// Run after a command that is not a read, as a planner the service starts writing its address.
  void Function(List<String> arguments)? afterwards;

  late final service = PlannerService(run: _run, osRelease: () async => osRelease, user: 'person');

  Future<Ran> _run(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const {},
    String? input,
  }) async {
    ran.add([program, ...arguments].join(' '));
    if (program == 'systemctl' && arguments.contains('show')) return (code: 0, out: shown, err: '');
    final answered = answer?.call(program, arguments) ?? (code: 0, out: '', err: '');
    if (answered.code == 0) afterwards?.call(arguments);
    return answered;
  }

  /// The commands run that change something: none but reads where the person asked for nothing.
  List<String> get changes =>
      ran.where((line) => !line.contains(' show') && !line.startsWith('dpkg') && !line.startsWith('rpm')).toList();
}

const _stopped = 'LoadState=loaded\nActiveState=inactive\nUnitFileState=disabled\nMainPID=0\n';
const _missing = 'LoadState=not-found\nActiveState=inactive\nUnitFileState=\nMainPID=0\n';
String _running(int mainPid) => 'LoadState=loaded\nActiveState=active\nUnitFileState=enabled\nMainPID=$mainPid\n';

void main() {
  late Directory runtime;
  final planners = <LocalPlanner>[];

  /// Every start a planner of these tests was asked for: none may be, on Linux.
  final starts = <String>[];

  setUp(() async {
    runtime = await Directory.systemTemp.createTemp('planner-service-');
    await Process.run('chmod', ['700', runtime.path]);
  });

  tearDown(() async {
    for (final planner in planners) {
      planner.dispose();
    }
    planners.clear();
    await runtime.delete(recursive: true);
    // Recorded rather than failed in the start itself, whose failure the window takes for a start refused.
    final seen = [...starts];
    starts.clear();
    expect(seen, isEmpty, reason: 'no planner may be started on Linux');
  });

  /// Writes the address file as the planner does, naming [pid] as its process.
  Future<void> announce({required int pid}) async {
    final directory = await Directory('${runtime.path}/porelo-planner').create(recursive: true);
    File('${directory.path}/planner.json').writeAsStringSync(jsonEncode({'port': 9, 'token': 't', 'pid': pid}));
  }

  LocalPlanner planner(
    _Service service, {
    String? Function()? runningVersion,
    OpenPlanner? open,
    Duration follow = const Duration(seconds: 30),
    Future<DateTime?> Function()? packagesChangedAt,
    Future<void> Function()? limitsAsked,
  }) => LocalPlanner(
    limitsAsked: limitsAsked,
    projects: () => ['demo'],
    repositories: (project) => PlannerProject('https://example.org/$project.git'),
    runtimeDirectory: runtime.path,
    onWindows: false,
    service: service.service,
    packagesChangedAt: packagesChangedAt ?? () async => null,
    start: (executable, _) async {
      starts.add(executable);
      throw ProcessException(executable, const [], 'the test starts none');
    },
    open:
        open ??
        (projects, {runtimeDirectory}) async {
          if (!File('${runtime.path}/porelo-planner/planner.json').existsSync()) {
            throw const PlanningRefusal('NoAddress', {}, 'no address');
          }
          return HttpPlanningSource(Uri.parse('http://127.0.0.1:9'), 't', projects);
        },
    askBuild: ({runtimeDirectory}) async => PlannerBuild(version: runningVersion?.call()),
    wait: const Duration(milliseconds: 400),
    poll: const Duration(milliseconds: 20),
    follow: follow,
  )..let(planners.add);

  // Harm: the person is offered nothing, or the wrong thing, where the planner's service does not run.
  test('a stopped service is said, offered to start, and nothing is started by itself', () async {
    final service = _Service(_stopped);
    final planning = planner(service);

    await planning.reach();

    expect(planning.notReached, plannerServiceStopped);
    expect(planning.serviceState, isA<PlannerServiceStopped>());
    expect(planning.installLine, isNull);
    expect(service.changes, isEmpty);
  });

  test('a missing service is said, with the install line of this distribution', () async {
    final service = _Service(_missing, osRelease: 'ID=fedora\n');
    final planning = planner(service);

    await planning.reach();

    expect(planning.notReached, plannerNotInstalled);
    expect(planning.serviceState, isA<PlannerServiceMissing>());
    expect(planning.installLine, 'sudo dnf install porelo-planner');
    expect(service.changes, isEmpty);
  });

  test('a running service whose planner has not written its address yet is waited for, never started', () async {
    final service = _Service(_running(4242));
    final planning = planner(service);

    await planning.reach();

    expect(planning.notReached, plannerServiceComing);
    expect(service.changes, isEmpty);
  });

  // Harm: a planner that answers is restarted, stopped or replaced by one the window starts, though the person asked
  // for nothing.
  test('a planner that answers is used as it is: nothing is changed and nothing started', () async {
    await announce(pid: pid);
    final service = _Service(_stopped);
    final planning = planner(service);

    await planning.reach();

    expect(planning.notReached, isNull);
    expect(planning.providers.single.name, LocalPlanner.name);
    expect(service.changes, isEmpty);
  });

  // Harm: on a machine whose Porelo gives no limits, the planning place waits for them for good, and the service's
  // planner, which takes its limits from Porelo itself, is never used.
  test(
    'a running service is reached once this computer\'s Porelo was asked for its limits, though it gave none',
    () async {
      await announce(pid: pid);
      final asked = Completer<void>();
      final planning = planner(_Service(_running(pid)), limitsAsked: () => asked.future);

      final reaching = planning.reach();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(planning.notReached, plannerWaitsForLimits, reason: 'nothing is looked for before Porelo was asked');
      expect(planning.providers, isEmpty);

      // As the machines model completes it once the local daemon answered the ask, a refusal ("no Limits") included.
      asked.complete();
      await reaching;

      expect(planning.notReached, isNull);
      expect(planning.providers.single.name, LocalPlanner.name);
    },
  );

  // Harm: a start the person confirmed leaves the planning place waiting without end, or says nothing of a refusal.
  test('a start the person asked for lingers, enables the unit, and finds the planner it starts', () async {
    final service = _Service(_stopped, answer: (_, arguments) => (code: 0, out: 'Linger=no\n', err: ''));
    service.afterwards = (arguments) {
      if (arguments.contains('--now')) {
        service.shown = _running(pid);
        announce(pid: pid);
      }
    };
    final planning = planner(service);
    await planning.reach();

    expect(await planning.startService(), isNull);

    expect(service.changes, ['loginctl enable-linger', 'systemctl --user enable --now porelo-planner']);
    expect(planning.notReached, isNull);
    expect(planning.providers, hasLength(1));
  });

  test('a refused start is said in its words, and the start stays offered', () async {
    final service = _Service(
      _stopped,
      answer: (program, arguments) => program == 'systemctl'
          ? (code: 1, out: '', err: 'Failed to enable unit: Unit file porelo-planner.service is masked.')
          : (code: 0, out: 'Linger=yes\n', err: ''),
    );
    final planning = planner(service);
    await planning.reach();

    final refused = await planning.startService();

    expect(refused, contains('is masked'));
    expect(planning.notReached, contains('is masked'));
    expect(planning.serviceState, isA<PlannerServiceStopped>());
    expect(planning.serviceBusy, isFalse);
  });

  test('a start whose planner never says where it answers is said with what systemctl says, and its journal', () async {
    final service = _Service(_stopped, answer: (_, _) => (code: 0, out: 'Linger=no\n', err: ''));
    service.afterwards = (arguments) {
      if (arguments.contains('--now')) {
        service.shown = 'LoadState=loaded\nActiveState=failed\nUnitFileState=enabled\nMainPID=0\n';
      }
    };
    final planning = planner(service);
    await planning.reach();

    final said = await planning.startService();

    expect(said, allOf(contains('failed'), contains('journalctl --user -u porelo-planner')));
    expect(planning.notReached, said);
    expect(planning.serviceState, isA<PlannerServiceStopped>());
  });

  // Harm: a second confirmation while the first start waits for its planner enables and starts the unit twice, or
  // the place offers the start again as if nothing were under way.
  test('a second start asked while the first waits for its planner runs nothing more', () async {
    final accepted = Completer<void>();
    final service = _Service(_stopped, answer: (_, _) => (code: 0, out: 'Linger=no\n', err: ''));
    service.afterwards = (arguments) {
      if (arguments.contains('--now') && !accepted.isCompleted) accepted.complete();
    };
    final planning = planner(service);
    await planning.reach();

    final first = planning.startService();
    await accepted.future;
    // systemctl has answered; the window now waits for the planner's address.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(planning.serviceBusy, isTrue, reason: 'the start is under way until its planner answers or the wait ends');
    expect(planning.serviceState, isNot(isA<PlannerServiceStopped>()), reason: 'systemctl took the start');
    final second = planning.startService();
    await Future.wait([first, second]);

    expect(service.ran.where((line) => line.contains('enable --now')), hasLength(1));
    expect(planning.serviceBusy, isFalse);
  });

  // Harm: a look that never ends holds a start the person asked for for ever, the place waiting without end.
  test('a start while a look hangs waits for that look no longer than the start\'s bound', () async {
    final hanging = Completer<HttpPlanningSource>();
    var opens = 0;
    final service = _Service(_stopped, answer: (_, _) => (code: 0, out: 'Linger=no\n', err: ''));
    final planning = planner(
      service,
      open: (projects, {runtimeDirectory}) async {
        if (++opens == 1) return hanging.future;
        throw const PlanningRefusal('NoAddress', {}, 'no address');
      },
    );
    unawaited(planning.reach());
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final said = await planning.startService().timeout(
      const Duration(seconds: 10),
      onTimeout: () => fail('the start waited for the look that hangs'),
    );

    expect(said, contains('did not say where it answers'));
  });

  group('the restart offer', () {
    // Harm: a planner run by hand, or one newer than the package, restarted to an older build; an upgrade never
    // reaching the planner that runs.
    late String runs;
    late String installedNow;
    late _Service service;

    Future<LocalPlanner> reached({
      required String running,
      required String installed,
      required int mainPid,
      Ran restarted = (code: 0, out: '', err: ''),
      bool restartChangesTheBuild = true,
      Duration follow = const Duration(seconds: 30),
      Future<DateTime?> Function()? packagesChangedAt,
    }) async {
      runs = running;
      installedNow = installed;
      await announce(pid: pid);
      service = _Service(
        _running(mainPid),
        answer: (program, arguments) => switch (program) {
          'dpkg-query' => (code: 0, out: 'ii $installedNow-1', err: ''),
          // The restarted service runs the installed build, unless the test says it does not.
          'systemctl' when arguments.contains('restart') => restarted.also(() {
            if (restarted.code == 0 && restartChangesTheBuild) runs = installedNow;
          }),
          _ => (code: 1, out: '', err: ''),
        },
      );
      final planning = planner(
        service,
        runningVersion: () => runs,
        follow: follow,
        packagesChangedAt: packagesChangedAt,
      );
      await planning.reach();
      await until(planning, () => planning.serviceState != null);
      return planning;
    }

    test('is made where the service\'s own planner is older than the package installed', () async {
      final planning = await reached(running: '0.4.0~snapshot.9', installed: '0.4.0~snapshot.12', mainPid: pid);
      expect(planning.restartOffered, (running: '0.4.0~snapshot.9', installed: '0.4.0~snapshot.12'));
      expect(planning.restartUnchanged, isFalse);
    });

    test('is not made where the planner that answers is not the service\'s process', () async {
      final planning = await reached(running: '0.4.0~snapshot.9', installed: '0.4.0~snapshot.12', mainPid: pid + 1);
      expect(planning.restartOffered, isNull);
    });

    test('is not made where the planner is the same build or newer', () async {
      expect((await reached(running: '0.4.0', installed: '0.4.0', mainPid: pid)).restartOffered, isNull);
      expect((await reached(running: '0.5.0', installed: '0.4.0', mainPid: pid)).restartOffered, isNull);
    });

    test('a restart runs systemctl restart and takes the offer away', () async {
      final planning = await reached(running: '0.4.0~snapshot.9', installed: '0.4.0~snapshot.12', mainPid: pid);
      expect(await planning.restartService(), isNull);
      // The versions are read again once the restarted planner is found.
      await until(planning, () => service.ran.lastIndexWhere((line) => line.contains(' show')) > _restartAt(service));
      expect(planning.restartOffered, isNull);
      expect(planning.notReached, isNull);
    });

    // Harm: a refused restart replaces the board with a line for good, though the planner still answers.
    test('a refused restart is answered to the person who asked, and the board and the offer stay', () async {
      final planning = await reached(
        running: '0.4.0~snapshot.9',
        installed: '0.4.0~snapshot.12',
        mainPid: pid,
        restarted: (code: 1, out: '', err: 'Failed to restart porelo-planner.service: Access denied'),
      );

      final refused = await planning.restartService();

      expect(refused, contains('Access denied'));
      expect(planning.notReached, isNull);
      expect(planning.providers, hasLength(1));
      expect(planning.restartOffered, (running: '0.4.0~snapshot.9', installed: '0.4.0~snapshot.12'));
      expect(planning.serviceBusy, isFalse);
    });

    // Harm: a restart that cannot bring the installed build offers itself again and again, each one in vain.
    test('a restart that leaves the same build answering says so, in place of the same offer', () async {
      final planning = await reached(
        running: '0.4.0~snapshot.9',
        installed: '0.4.0~snapshot.12',
        mainPid: pid,
        restartChangesTheBuild: false,
      );

      expect(await planning.restartService(), isNull);
      await until(planning, () => planning.restartUnchanged);

      expect(planning.restartOffered, (running: '0.4.0~snapshot.9', installed: '0.4.0~snapshot.12'));
    });

    // Harm: an upgrade while the window runs, which the package does not restart the service for, is never offered.
    test('an upgrade while the same planner answers is offered once the package database changed', () async {
      var changedAt = DateTime.utc(2026, 1, 1);
      final planning = await reached(
        running: '0.4.0',
        installed: '0.4.0',
        mainPid: pid,
        follow: const Duration(milliseconds: 20),
        packagesChangedAt: () async => changedAt,
      );
      expect(planning.restartOffered, isNull);

      installedNow = '0.4.1';
      changedAt = DateTime.utc(2026, 1, 2);
      await until(planning, () => planning.restartOffered != null);

      expect(planning.restartOffered, (running: '0.4.0', installed: '0.4.1'));
    });

    // Harm: the follow every few seconds runs dpkg each time, though nothing was installed.
    test('several follows of one address read the installed version once while the package database stands', () async {
      await reached(
        running: '0.4.0',
        installed: '0.4.0',
        mainPid: pid,
        follow: const Duration(milliseconds: 20),
        packagesChangedAt: () async => DateTime.utc(2026, 1, 1),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(service.ran.where((line) => line.startsWith('dpkg-query')), hasLength(1));
    });
  });

  test('a planner made without the service runs none of its commands', () async {
    final planning = LocalPlanner(
      projects: () => ['demo'],
      repositories: (project) => PlannerProject('https://example.org/$project.git'),
      runtimeDirectory: runtime.path,
      onWindows: false,
      start: (executable, _) async {
        starts.add(executable);
        throw ProcessException(executable, const [], 'the test starts none');
      },
      follow: const Duration(seconds: 30),
    )..let(planners.add);

    await planning.reach();

    expect(planning.notReached, startsWith('porelo-planner cannot be reached: systemctl could not be asked'));
  });
}

/// Where in [service]'s commands the last restart stands; -1 before any.
int _restartAt(_Service service) => service.ran.lastIndexWhere((line) => line.contains(' restart '));

/// Waits until [done] holds, checked whenever [planning] tells of a change, as its reads of the service and the
/// versions answer a moment after its look; fails after five seconds.
Future<void> until(LocalPlanner planning, bool Function() done) async {
  if (done()) return;
  final held = Completer<void>();
  void check() {
    if (!held.isCompleted && done()) held.complete();
  }

  planning.addListener(check);
  try {
    await held.future.timeout(const Duration(seconds: 5), onTimeout: () => fail('it did not happen'));
  } finally {
    planning.removeListener(check);
  }
}

extension<T> on T {
  T let(void Function(T) use) {
    use(this);
    return this;
  }

  T also(void Function() then) {
    then();
    return this;
  }
}
