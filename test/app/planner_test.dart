// Linux only: these read the planner's runtime directory, POSIX modes and paths, also for the cases of Windows, where
// the window starts the planner on the person's ask; planner_windows_test.dart holds those that run on Windows too.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/planner.dart';
import 'package:porelo_frontend/src/app/planner_service.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_planning/porelo_planning.dart';

import '../features/support/world.dart';
import '../support/planner_process.dart';
import '../support/signed_planner.dart';

/// A stand-in planner on the loopback address that proves and checks the token its address file names, as the planner
/// does, records every call it took and answers an empty board.
class _Planner {
  _Planner._(this.server) {
    server.listen(
      (request) => signing.serve(request, (method, path, body) async {
        calls.add((method, path, body));
        if (method == 'PUT') return (HttpStatus.noContent, '');
        if (method == 'DELETE') return deleted;
        return (
          HttpStatus.ok,
          jsonEncode(
            path.endsWith('/workflow')
                // The planner names where it keeps the project's items: a workflow without that is not one it serves.
                ? {
                    'revision': 'r1',
                    'states': <Object>[],
                    'phases': <Object>[],
                    'tracker': {'kind': 'github'},
                  }
                : {'revision': 'r1', 'stories': <Object>[]},
          ),
        );
      }),
    );
  }

  static Future<_Planner> start() async => _Planner._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer server;

  /// How it proves the token and checks each request's signature.
  final signing = SignedPlanner('token-of-the-test');

  /// Each call it took, signed under its token: its method, its path and its body.
  final calls = <(String, String, String)>[];

  /// What it answers a removal of a project: removed, unless a test sets a refusal.
  (int, String) deleted = (HttpStatus.noContent, '');

  /// Writes the address file as the planner does: owner-only, in an owner-only directory, in one step.
  Future<void> announce(
    String runtime, {
    String token = 'token-of-the-test',
    int mode = 384,
    Object? log,
    Object? pid,
  }) async {
    signing.token = token;
    final directory = await Directory('$runtime/porelo-planner').create(recursive: true);
    await Process.run('chmod', ['700', directory.path]);
    // Written beside it and renamed over, so a window looking meanwhile never sees it before its mode is set.
    final written = File('${directory.path}/planner.json.new');
    await written.writeAsString(jsonEncode({'port': server.port, 'token': token, 'log': ?log, 'pid': ?pid}));
    await Process.run('chmod', [mode.toRadixString(8), written.path]);
    await written.rename('${directory.path}/planner.json');
  }
}

void main() {
  late Directory runtime;
  late Directory bin;
  final planners = <_Planner>[];
  final clients = <LocalPlanner>[];

  /// The starts a planner made without a start of the test's own was asked for: none may be.
  final unexpectedStarts = <String>[];

  setUp(() async {
    runtime = await Directory.systemTemp.createTemp('planner-runtime-');
    // Closed to others, as /run/user is: the planner's package refuses a runtime directory others may write.
    await Process.run('chmod', ['700', runtime.path]);
    bin = await Directory.systemTemp.createTemp('planner-bin-');
  });

  tearDown(() async {
    for (final client in clients) {
      client.dispose();
    }
    clients.clear();
    for (final planner in planners) {
      await planner.server.close(force: true);
    }
    planners.clear();
    await runtime.delete(recursive: true);
    await bin.delete(recursive: true);
    // Recorded rather than failed in the start itself, whose failure the window takes for a start refused.
    final seen = [...unexpectedStarts];
    unexpectedStarts.clear();
    expect(seen, isEmpty, reason: 'no planner may be started');
  });

  Future<_Planner> planner() async => (await _Planner.start())..let(planners.add);

  /// A program the planner could be, which nothing ever runs: the start is the test's.
  Future<String> program() async {
    final file = File('${bin.path}/porelo-planner');
    await file.writeAsString('#!/bin/sh\nexit 1\n');
    await Process.run('chmod', ['700', file.path]);
    return file.path;
  }

  LocalPlanner client({
    List<String>? candidates,
    StartPlanner? start,
    Duration? wait,
    String? Function()? runtimeDirectory,
    OpenPlanner? open,
    Duration? follow,
    String? poreloExecutable,
    Map<String, String>? environment,
    PlannerService? service,
    bool onWindows = false,
  }) => LocalPlanner(
    service: service,
    onWindows: onWindows,
    // On Windows the planner keeps its address under LOCALAPPDATA, here the test's runtime directory.
    environment: onWindows ? {'LOCALAPPDATA': runtime.path} : environment,
    poreloExecutable: poreloExecutable,
    projects: () => ['demo'],
    repositories: (project) => PlannerProject('https://example.org/$project.git'),
    runtimeDirectory: runtimeDirectory == null ? runtime.path : runtimeDirectory(),
    candidates: candidates ?? const [],
    start:
        start ??
        (executable, _) async {
          unexpectedStarts.add(executable);
          throw ProcessException(executable, const [], 'the test starts none');
        },
    // The planner's package reads LOCALAPPDATA itself on Windows; here it reads the test's folder.
    open:
        open ??
        (onWindows
            ? (projects, {runtimeDirectory}) =>
                  WindowPlannerSource.fromAddressFile(projects, runtimeDirectory: runtime.path)
            : null),
    wait: wait ?? const Duration(seconds: 5),
    poll: const Duration(milliseconds: 20),
    follow: follow ?? const Duration(seconds: 2),
  )..let(clients.add);

  /// The account's planner service as systemctl shows it with [shown]; every other command is refused, none run.
  PlannerService service(String shown) => PlannerService(
    osRelease: () async => null,
    run: (program, arguments, {inDirectory, environment = const {}, input}) async => program == 'systemctl'
        ? (code: 0, out: shown, err: '')
        : throw ProcessException(program, arguments, 'the test runs no $program'),
  );

  /// A service that is installed and does not run.
  const stopped = 'LoadState=loaded\nActiveState=inactive\nUnitFileState=disabled\n';

  /// A service that is not installed.
  const missing = 'LoadState=not-found\nActiveState=inactive\nUnitFileState=\n';

  /// Waits until [done] holds, checked whenever [local] tells of a change, as the follow does when it finds a planner
  /// anew; fails only after a bound a loaded machine still keeps, never after a count of polls.
  Future<void> until(LocalPlanner local, bool Function() done) async {
    if (done()) return;
    final held = Completer<void>();
    void check() {
      if (!held.isCompleted && done()) held.complete();
    }

    local.addListener(check);
    try {
      await held.future.timeout(const Duration(seconds: 20), onTimeout: () => fail('it did not happen'));
    } finally {
      local.removeListener(check);
    }
  }

  // Harm: a planner the window starts on Linux runs beside the user service, under the window's life instead of the
  // account's, and ends when it closes.
  test('on Linux no planner is started where none runs, even with one installed', () async {
    final started = <String>[];
    final planning = client(
      candidates: [await program()],
      start: (executable, _) async {
        started.add(executable);
        throw const ProcessException('porelo-planner', [], 'the test starts none');
      },
    );

    await planning.reach();

    expect(started, isEmpty);
    expect(planning.providers, isEmpty);
  });

  // Harm: the window reads a board from somewhere other than the planner that runs, or before the planner knows where
  // the project's planning is kept.
  test('a running planner is found by its address file and told the repository before the board is read', () async {
    final running = await planner();
    await running.announce(runtime.path);
    final local = client();

    await local.reach();

    expect(local.notReached, isNull);
    final provider = local.providers.single;
    expect(provider.connected, isTrue);
    expect(provider.projects, ['demo']);
    await provider.source.stories('demo');
    // The window asks the planner's build by itself once it found it, to compare it with the package installed: that
    // ask reads no board, and may come at any point.
    final project = running.calls.where((call) => call.$2 != '/health');
    expect(project.first, ('PUT', '/projects/demo', jsonEncode({'repository': 'https://example.org/demo.git'})));
    expect(running.signing.requests.map((call) => call.$3), everyElement(isNull), reason: 'the token is never sent');
    expect(project.skip(1).map((call) => (call.$1, call.$2)), [
      ('GET', '/projects/demo/workflow'),
      ('GET', '/projects/demo/stories'),
    ]);
  });

  // Harm: the planner the window starts looks Porelo up on a path of its own, or is never told the one the window found.
  test(
    "on Windows a planner the window starts is given Porelo's path the window found, and no runtime directory",
    () async {
      final started = await planner();
      final starts = <Map<String, String>>[];
      final local = client(
        onWindows: true,
        candidates: [await program()],
        poreloExecutable: '/usr/lib/porelo/bin/porelo',
        start: (_, environment) async {
          starts.add(environment);
          unawaited(Future<void>.delayed(const Duration(milliseconds: 50), () => started.announce(runtime.path)));
          return PlannerProcess();
        },
      );

      await local.reach();
      await local.startNow();

      expect(starts.single, {'PORELO_EXECUTABLE': '/usr/lib/porelo/bin/porelo'});
      expect(local.notReached, isNull);
    },
  );

  // Harm: a window without a planner shows an empty board as if planning had nothing, starts one of its own, or never
  // finds the planner once its service runs.
  test('where no planner runs and its service is not installed, nothing is started, the place says so, and a planner '
      'that comes is found', () async {
    final local = client(
      candidates: [await program()],
      service: service(missing),
      follow: const Duration(milliseconds: 50),
    );

    await local.reach();

    expect(local.notReached, plannerNotInstalled);
    expect(local.providers, isEmpty);

    final running = await planner();
    await running.announce(runtime.path);
    await until(local, () => local.providers.isNotEmpty);

    expect(local.notReached, isNull);
    expect(local.providers.single.connected, isTrue);
  });

  // Harm: the window trusts a token others could read, or starts a second planner beside one that runs and then
  // loses the refusal's words to a timeout.
  test('an address file other accounts may read is refused in words, and no planner is started', () async {
    final running = await planner();
    await running.announce(runtime.path, mode: 420);
    var starts = 0;
    final local = client(
      candidates: [await program()],
      start: (_, _) async {
        starts++;
        return PlannerProcess();
      },
    );

    await local.reach();

    expect(starts, 0, reason: 'a refused address file is no planner that is not running');
    expect(local.notReached, contains('other accounts'));
    expect(local.providers, isEmpty);
    expect(running.calls, isEmpty);
  });

  // Harm: an address file the planner did not write has the window start a second planner, and its words are lost.
  test('an address file that is not the planner\'s is refused in words, and no planner is started', () async {
    final directory = await Directory('${runtime.path}/porelo-planner').create();
    await Process.run('chmod', ['700', directory.path]);
    final file = File('${directory.path}/planner.json');
    await file.writeAsString('not the planner\'s address');
    await Process.run('chmod', ['600', file.path]);
    var starts = 0;
    final local = client(
      candidates: [await program()],
      start: (_, _) async {
        starts++;
        return PlannerProcess();
      },
    );

    await local.reach();

    expect(starts, 0);
    expect(local.notReached, contains('not JSON'));
  });

  // Harm: a planner is started into a runtime directory relative to wherever the window was started, which the read
  // refuses, so the started planner is never found and the refusal is lost to a timeout.
  test('a relative runtime directory is refused in words, and no planner is started', () async {
    var starts = 0;
    final local = client(
      runtimeDirectory: () => 'relative/run',
      candidates: [await program()],
      start: (_, _) async {
        starts++;
        return PlannerProcess();
      },
    );

    await local.reach();

    expect(starts, 0);
    expect(local.notReached, contains('relative/run'));
  });

  // Harm: a blank runtime directory has the window read an empty one in place of the account's own, so it never finds
  // the planner its service runs.
  test('a blank runtime directory is the account\'s own for the read, and no planner is started', () async {
    final reads = <String?>[];
    var starts = 0;
    final local = client(
      runtimeDirectory: () => '  ',
      candidates: [await program()],
      start: (_, _) async {
        starts++;
        return PlannerProcess();
      },
      open: (_, {runtimeDirectory}) async {
        reads.add(runtimeDirectory);
        throw const PlanningRefusal('NoAddress', {}, 'no planner runs');
      },
      service: service(stopped),
    );

    await local.reach();

    expect(reads, everyElement(isNull));
    expect(reads, isNotEmpty);
    expect(starts, 0);
    expect(local.notReached, plannerServiceStopped);
  });

  // Harm: an unexpected failure while reading the address escapes unseen and leaves the place looking forever.
  test('a failure other than a refusal while looking is said in words, and no planner is started', () async {
    var starts = 0;
    final local = client(
      candidates: [await program()],
      start: (_, _) async {
        starts++;
        return PlannerProcess();
      },
      open: (_, {runtimeDirectory}) async => throw StateError('the address could not be taken'),
    );

    await local.reach();

    expect(starts, 0);
    expect(local.notReached, contains('the address could not be taken'));
  });

  // Harm: a planner installed or answering after the first try is never reached until the window is restarted.
  test('a failed reach is tried again, and finds a planner whose service runs since', () async {
    final started = await planner();
    var starts = 0;
    final local = client(
      candidates: [await program()],
      start: (_, _) async {
        starts++;
        return PlannerProcess();
      },
      service: service(missing),
    );
    await local.reach();
    expect(local.notReached, plannerNotInstalled);

    await started.announce(runtime.path);
    await local.reach();

    expect(starts, 0);
    expect(local.notReached, isNull);
  });

  // Harm: a planner that answers late is never read, or a second planner is started beside the first.
  test(
    'on Windows a started planner that answers late is found when tried again, and is never started twice',
    () async {
      final slow = await planner();
      var starts = 0;
      final local = client(
        onWindows: true,
        candidates: [await program()],
        start: (_, _) async {
          starts++;
          return PlannerProcess();
        },
        wait: const Duration(milliseconds: 100),
      );
      await local.reach();
      await local.startNow();
      expect(local.notReached, contains('did not say where it answers'));

      await slow.announce(runtime.path);
      await local.reach();

      expect(starts, 1);
      expect(local.notReached, isNull);
    },
  );

  // Harm: one candidate the account cannot run hides another it can, so planning is never reached.
  test('on Windows a candidate that cannot be started gives way to the next', () async {
    final started = await planner();
    final first = await program();
    final second = File('${bin.path}/porelo-planner-second');
    await second.writeAsString('#!/bin/sh\nexit 1\n');
    final starts = <String>[];
    final local = client(
      onWindows: true,
      candidates: [first, second.path],
      start: (executable, _) async {
        starts.add(executable);
        if (executable == first) throw ProcessException(executable, const [], 'Access is denied', 5);
        await started.announce(runtime.path);
        return PlannerProcess();
      },
    );

    await local.reach();
    await local.startNow();

    expect(starts, [first, second.path]);
    expect(local.notReached, isNull);
  });

  // Harm: the window starts a planner of its own on Linux, beside or in place of the account's user service.
  test('on Linux the planner is looked for nowhere to be started, whatever the path holds', () {
    expect(plannerCandidates({'PATH': '/opt/a:/usr/bin:/usr/libexec/porelo'}), isEmpty);
  });

  Project project(String name, List<Map<String, dynamic>> repositories) =>
      Project.from({'name': name, 'repositories': repositories});
  Project own(String name, String upstream) => project(name, [
    {'name': name, 'own': true, 'upstream': upstream},
  ]);

  // Harm: a project the person removed is polled on, and opened again at the planner's next start.
  test('a project the window forgets is removed from the planner, and a save going on alone is said', () async {
    final running = await planner();
    await running.announce(runtime.path);
    final local = client();
    await local.reach();

    expect(await local.forgetProject('demo'), isNull);
    expect(running.calls.where((call) => call.$1 == 'DELETE').map((call) => call.$2), ['/projects/demo']);

    running.deleted = (
      HttpStatus.serviceUnavailable,
      jsonEncode({
        'type': 'urn:porelo-planner:WorkRecordUnavailable',
        'title': 'WorkRecordUnavailable',
        'status': HttpStatus.serviceUnavailable,
        'detail': 'A save of demo did not end in time.',
        'parameters': {'project': 'demo'},
      }),
    );
    expect(
      await local.forgetProject('demo'),
      'The planner no longer plans demo; a save of its planning had not ended and goes on alone.',
    );
  });

  // Harm: a removal is taken for done where no planner heard it, and the planner opens the project again at its start.
  test(
    'where no planner is reached, forgetting a project says it is still kept, unless no planner is installed',
    () async {
      final idle = client(service: service(stopped));
      await idle.reach();
      expect(
        await idle.forgetProject('demo'),
        'The planner was not reached, so it may still keep the planning of demo and open it again when it starts.',
      );

      final none = client(service: service(missing));
      await none.reach();
      expect(await none.forgetProject('demo'), isNull);
    },
  );

  // Harm: the planner is told another repository than the project's own, or a project of another name.
  test('a project is told with its own repository\'s upstream, and refused in words where no machine names one', () {
    final known = [
      own('other', 'https://example.org/other.git'),
      project('demo', [
        {'name': 'demo-code', 'own': false, 'upstream': 'https://example.org/demo-code.git'},
        {'name': 'demo', 'own': true, 'upstream': ''},
      ]),
      project('demo', [
        {'name': 'demo-code', 'own': false, 'upstream': 'https://example.org/demo-code.git'},
        {'name': 'demo', 'own': true, 'upstream': 'https://example.org/demo.git'},
      ]),
    ];

    expect(plannerProjectIn(known, 'demo'), const PlannerProject('https://example.org/demo.git'));
    expect(
      () => plannerProjectIn(known.take(2), 'demo'),
      throwsA(
        isA<PlanningRefusal>()
            .having((refusal) => refusal.name, 'name', 'NoRepository')
            .having(planningFailureWords, 'words on the board', contains('No watched machine names where demo')),
      ),
    );
  });

  // Harm: a local path the planner refuses is told in place of a clone URL another machine names, so the board fails.
  test('a remote clone URL is preferred to a local path, which is told only where no machine names a remote one', () {
    expect(
      plannerProjectIn([own('demo', '/home/user/git/demo'), own('demo', 'https://example.org/demo.git')], 'demo'),
      const PlannerProject('https://example.org/demo.git'),
    );
    expect(
      plannerProjectIn([own('demo', 'file:///srv/git/demo'), own('demo', 'git@example.org:org/demo.git')], 'demo'),
      const PlannerProject('git@example.org:org/demo.git'),
    );
    expect(
      plannerProjectIn([own('demo', '/srv/git/demo'), own('demo', '/home/user/git/demo')], 'demo'),
      const PlannerProject('/srv/git/demo'),
    );
  });

  group('the watched machines', () {
    late Machines machines;
    late Map<String, FakeBackend> backends;
    const other = Machine(name: 'other', socketPath: '/tmp/other-planner.sock');

    setUp(() async {
      backends = {};
      machines = Machines(
        Settings(MemorySettingsStore()),
        reach: (machine) => backends[machine.name] = FakeBackend(const <Task>[])..theProjectsItHas = [],
        tunnels: FakeTunnels(),
      );
      await machines.add(other);
      await Future<void>.delayed(Duration.zero);
    });

    tearDown(() => machines.dispose());

    Future<void> listing(Machine machine, List<Project> projects) async {
      backends[machine.name]!.theProjectsItHas = projects;
      await machines.of(machine).refresh();
    }

    Machine shown() => machines.all.firstWhere((machine) => machine.name != other.name);

    // Harm: the board is asked of a project the window never lists, of the default project, or of one project twice.
    test('plan every project they list once, without the default project', () async {
      await listing(shown(), [own('demo', 'https://example.org/demo.git'), own(defaultProject, '')]);
      await listing(other, [
        own('demo', 'https://example.org/demo.git'),
        own('tools', 'https://example.org/tools.git'),
      ]);

      expect(plannedProjects(machines)..sort(), ['demo', 'tools']);
    });

    // Harm: the planner is told another machine's repository where the shown machine names its own.
    test('name a project\'s repository from the machine shown first, then from another', () async {
      await listing(shown(), [own('demo', 'https://example.org/shown/demo.git')]);
      await listing(other, [
        own('demo', 'https://example.org/other/demo.git'),
        own('tools', 'https://example.org/tools.git'),
      ]);

      expect(plannerProjectOf(machines, 'demo'), const PlannerProject('https://example.org/shown/demo.git'));
      expect(plannerProjectOf(machines, 'tools'), const PlannerProject('https://example.org/tools.git'));
      machines.select(other);
      expect(plannerProjectOf(machines, 'demo'), const PlannerProject('https://example.org/other/demo.git'));
    });

    // Harm: the shown machine's local path is told in place of the clone URL another machine names.
    test('take another machine\'s clone URL over the shown machine\'s local path', () async {
      await listing(shown(), [own('demo', '/home/user/git/demo')]);
      await listing(other, [own('demo', 'https://example.org/demo.git')]);

      expect(plannerProjectOf(machines, 'demo'), const PlannerProject('https://example.org/demo.git'));
    });

    // Harm: the planner's board lists projects the window does not, tells it other repositories, or opens another
    // project than the one the person chose.
    test('are what the planner of the window is told, and the chosen project is the shown machine\'s', () async {
      await listing(shown(), [own('demo', 'https://example.org/demo.git'), own(defaultProject, '')]);
      PlannerProjects? told;
      final local = LocalPlanner.of(
        machines,
        service: service(stopped),
        candidates: const [],
        open: (projects, {runtimeDirectory}) async {
          told = projects;
          return HttpPlanningSource(Uri.parse('http://127.0.0.1:9'), 'token', projects);
        },
      )..let(clients.add);
      machines.fleet.selectProject('demo');

      await local.reach();

      expect(local.providers.single.projects, ['demo']);
      expect(told!('demo'), const PlannerProject('https://example.org/demo.git'));
      expect(local.chosenProject, 'demo');
    });
  });

  // Harm: after the planner restarts on another port, planning stays out of reach until the window is restarted; also
  // when the follow took the ended one's file away before the new one wrote its own.
  for (final (named, gap) in [
    ('at once', Duration.zero),
    ('after its file was taken away', const Duration(milliseconds: 200)),
  ]) {
    test('after the planner restarts on another port $named, the window follows it there', () async {
      final first = await planner();
      await first.announce(runtime.path);
      final local = client(follow: const Duration(milliseconds: 20));
      await local.reach();
      final before = local.providers.single.source;
      await first.server.close(force: true);
      await Future<void>.delayed(gap);
      final second = await planner();
      await second.announce(runtime.path, token: 'token-after-the-restart');

      // A follow between the two may take the first one's file away, which leaves no planner for a moment.
      await until(local, () => local.providers.isNotEmpty && !identical(local.providers.single.source, before));
      await local.providers.single.source.stories('demo');

      expect(local.notReached, isNull);
      expect(second.calls, hasLength(second.signing.requests.length), reason: 'each signed under the new token');
      expect(second.calls.map((call) => call.$2), contains('/projects/demo/stories'));
    });
  }

  // Harm: a guessed path is opened as the planner's log, or the one the planner names is not the one opened.
  test('the planner\'s log is the path its address file names, and none where it names none', () async {
    final running = await planner();
    await running.announce(runtime.path);
    final local = client(follow: const Duration(milliseconds: 20));
    await local.reach();
    expect(local.log, isNull, reason: 'the planner names no log yet');

    await running.announce(runtime.path, log: '${runtime.path}/planner.log');
    await until(local, () => local.log != null);
    expect(local.log, '${runtime.path}/planner.log');
  });

  // Harm: a planner that ended for good leaves planning out of reach until the window is restarted, or the window
  // starts one of its own in its place.
  test('where the planner found is gone, none is started, the place says where its service stands, and the next one '
      'is reached', () async {
    final first = await planner();
    await first.announce(runtime.path);
    final second = await planner();
    var starts = 0;
    final local = client(
      candidates: [await program()],
      follow: const Duration(milliseconds: 20),
      start: (_, _) async {
        starts++;
        return PlannerProcess();
      },
      service: service(stopped),
    );
    await local.reach();
    final before = local.providers.single.source;
    await first.server.close(force: true);
    await File('${runtime.path}/porelo-planner/planner.json').delete();

    await until(local, () => local.notReached == plannerServiceStopped);
    expect(local.providers, isEmpty);

    await second.announce(runtime.path, token: 'token-of-the-new-one');
    await until(local, () => local.providers.isNotEmpty && !identical(local.providers.single.source, before));
    await local.providers.single.source.stories('demo');

    expect(starts, 0);
    expect(second.calls, isNotEmpty, reason: 'the planner that came was read');
    expect(second.calls, hasLength(second.signing.requests.length), reason: 'each signed under its token');
  });

  /// A process id that names no process here: past the kernel's largest.
  const noProcess = 4194304 + 1;

  // Harm: an address file left by a planner that ended keeps planning out of reach, with only a reload that fails.
  for (final (named, withPid) in [('by a process that is gone', true), ('by a port nothing listens on', false)]) {
    test('an address file of a planner gone, told $named, is taken away, none is started, and the place says '
        'where its service stands', () async {
      final ended = await planner();
      await ended.announce(runtime.path, pid: withPid ? noProcess : null);
      await ended.server.close(force: true);
      var starts = 0;
      final local = client(
        candidates: [await program()],
        start: (_, _) async {
          starts++;
          return PlannerProcess();
        },
        service: service(stopped),
      );

      await local.reach();

      expect(File('${runtime.path}/porelo-planner/planner.json').existsSync(), isFalse);
      expect(starts, 0);
      expect(local.notReached, plannerServiceStopped);
      expect(local.providers, isEmpty);
    });
  }

  // Harm: a planner that ends while the window probes its port resets the connection after it was made, and that
  // error escapes the probe as one nobody handles.
  test('a port that resets each connection it takes is not taken for gone, and its reset escapes nowhere', () async {
    final resetting = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(resetting.close);
    resetting.listen((socket) {
      // SO_LINGER on, for no time: the close is sent as a reset.
      socket.setRawOption(
        RawSocketOption(RawSocketOption.levelSocket, 13, Uint8List.fromList([1, 0, 0, 0, 0, 0, 0, 0])),
      );
      socket.destroy();
    });
    final directory = await Directory('${runtime.path}/porelo-planner').create(recursive: true);
    await Process.run('chmod', ['700', directory.path]);
    final file = File('${directory.path}/planner.json');
    await file.writeAsString(jsonEncode({'port': resetting.port, 'token': 'token-of-the-test'}));
    await Process.run('chmod', ['600', file.path]);
    final local = client(follow: const Duration(milliseconds: 20));

    await local.reach();
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(file.existsSync(), isTrue, reason: 'a port that took the connection is no proof the planner is gone');
  });

  // Harm: a person who expected a planner of their own is not told that the window started another one, or is told so
  // before the window started any.
  test('on Windows the program the window started is named once its planner answers', () async {
    final started = await planner();
    final path = await program();
    final local = client(
      onWindows: true,
      candidates: [path],
      start: (_, _) async {
        await started.announce(runtime.path, pid: pid);
        return PlannerProcess();
      },
    );

    await local.reach();
    expect(local.startedProgram, isNull, reason: 'nothing is started before the person asks');
    await local.startNow();

    expect(local.startedProgram, path);
  });

  // Harm: a person's own planner takes the address while the one the window started still runs, and the head goes on
  // saying the window started the planner that answers.
  test(
    'on Windows a planner that takes the address while the started one runs is not the one the window started',
    () async {
      final started = await planner();
      final own = await planner();
      final path = await program();
      final local = client(
        onWindows: true,
        candidates: [path],
        follow: const Duration(milliseconds: 20),
        start: (_, _) async {
          await started.announce(runtime.path, pid: pid);
          return PlannerProcess();
        },
      );
      await local.reach();
      await local.startNow();
      expect(local.startedProgram, path);
      final before = local.providers.single.source;

      await own.announce(runtime.path, token: 'token-of-their-own', pid: pid);
      await until(local, () => local.providers.isNotEmpty && !identical(local.providers.single.source, before));

      expect(local.startedProgram, isNull, reason: 'the planner that answers now is not the one the window started');
    },
  );

  test('a planner the window found running names no program the window started', () async {
    final running = await planner();
    await running.announce(runtime.path, pid: pid);
    final local = client();

    await local.reach();

    expect(local.notReached, isNull);
    expect(local.startedProgram, isNull);
  });

  // Harm: a planner that answers is taken for gone, and a second one is started beside it.
  test('an address file whose process runs is kept, and no planner is started', () async {
    final running = await planner();
    await running.announce(runtime.path, pid: pid);
    final local = client();

    await local.reach();

    expect(local.notReached, isNull);
    expect(File('${runtime.path}/porelo-planner/planner.json').existsSync(), isTrue);
  });

  // Harm: a planner that dies while the window runs leaves its file, and the board stays dead behind it; or the window
  // starts one of its own in its place.
  test('a planner found that dies while the window runs has its file taken away at the next follow, and none is '
      'started in its place', () async {
    final first = await planner();
    await first.announce(runtime.path);
    var starts = 0;
    final local = client(
      candidates: [await program()],
      follow: const Duration(milliseconds: 20),
      start: (_, _) async {
        starts++;
        return PlannerProcess();
      },
      service: service(stopped),
    );
    await local.reach();

    await first.server.close(force: true);
    await until(local, () => local.notReached == plannerServiceStopped);

    expect(local.providers, isEmpty);
    expect(File('${runtime.path}/porelo-planner/planner.json').existsSync(), isFalse);
    expect(starts, 0);
  });

  // Harm: a start that failed leaves the planning page with words and nothing to do.
  test('on Windows a start that failed offers one more start, which starts the planner', () async {
    final started = await planner();
    var starts = 0;
    final local = client(
      onWindows: true,
      candidates: [await program()],
      wait: const Duration(milliseconds: 200),
      start: (_, _) async {
        starts++;
        if (starts == 2) await started.announce(runtime.path, pid: pid);
        return PlannerProcess();
      },
    );

    await local.reach();
    await local.startNow();
    expect(local.notReached, contains('did not say where it answers'));
    expect(local.startOffered, isTrue, reason: 'the page offers a start');

    await local.startNow();

    expect(starts, 2);
    expect(local.notReached, isNull);
    expect(local.startOffered, isFalse);
  });
}

extension<T> on T {
  void let(void Function(T) use) => use(this);
}
