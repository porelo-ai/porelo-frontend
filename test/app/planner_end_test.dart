// Linux only: these start shell scripts and read the planner's runtime directory, also for the cases of Windows, where
// the window starts the planner on the person's ask.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/planner.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';
import 'package:porelo_planning/porelo_planning.dart';

import '../support/planner_process.dart';

/// How a planner the window starts on Windows is started, and how the planner it finds follows this computer's limits.
void main() {
  late Directory runtime;
  late Directory bin;
  late HttpServer server;
  final clients = <LocalPlanner>[];

  setUp(() async {
    runtime = await Directory.systemTemp.createTemp('planner-end-runtime-');
    // Closed to others, as /run/user is: the planner's package refuses a runtime directory others may write.
    await Process.run('chmod', ['700', runtime.path]);
    bin = await Directory.systemTemp.createTemp('planner-end-bin-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await request.drain<void>();
      request.response.statusCode = HttpStatus.noContent;
      await request.response.close();
    });
  });

  tearDown(() async {
    for (final client in clients) {
      client.dispose();
    }
    clients.clear();
    await server.close(force: true);
    await runtime.delete(recursive: true);
    await bin.delete(recursive: true);
  });

  File addressFile() => File('${runtime.path}/porelo-planner/planner.json');

  /// Writes the address file as the planner does: owner-only, in an owner-only directory, in one step.
  Future<void> announce({String token = 'token-of-the-started-one'}) async {
    final directory = await Directory('${runtime.path}/porelo-planner').create(recursive: true);
    await Process.run('chmod', ['700', directory.path]);
    final written = File('${directory.path}/planner.json.new');
    await written.writeAsString(jsonEncode({'port': server.port, 'token': token}));
    await Process.run('chmod', ['600', written.path]);
    await written.rename(addressFile().path);
  }

  /// A program the planner could be, which nothing ever runs where the start is the test's.
  Future<String> program([String script = 'exit 1']) async {
    final file = File('${bin.path}/porelo-planner');
    await file.writeAsString('#!/bin/sh\n$script\n');
    await Process.run('chmod', ['700', file.path]);
    return file.path;
  }

  /// The window's planner as on Windows, its address under LOCALAPPDATA, here the test's runtime directory.
  LocalPlanner onWindows({
    required List<String> candidates,
    StartPlanner? start,
    Duration? follow,
    Future<void> Function()? limitsAsked,
  }) => LocalPlanner(
    limitsAsked: limitsAsked,
    projects: () => ['demo'],
    repositories: (project) => PlannerProject('https://example.org/$project.git'),
    candidates: candidates,
    start: start,
    environment: {'LOCALAPPDATA': runtime.path},
    // On Windows the planner's package reads LOCALAPPDATA itself; here it reads the test's folder.
    open: (projects, {runtimeDirectory}) =>
        HttpPlanningSource.fromAddressFile(projects, runtimeDirectory: runtime.path),
    wait: const Duration(seconds: 5),
    poll: const Duration(milliseconds: 20),
    follow: follow ?? const Duration(seconds: 2),
    onWindows: true,
  )..let(clients.add);

  /// A start that hands [process] and has it write its address, as a planner does once it listens.
  StartPlanner starting(PlannerProcess process, {List<String>? starts}) => (executable, _) async {
    starts?.add(executable);
    await announce();
    return process;
  };

  // Harm: a planner the window starts waits on its forges with other limits than this computer's Porelo sets, or is
  // given an option the planner no longer takes and refuses to start.
  test('on Windows a planner is started with this computer\'s limits line alone', () async {
    machineLimits.local = 'here';
    machineLimits.keep('here', 'services=2.0,polling=3.0', LimitFactors.parse('services=2.0,polling=3.0'));
    addTearDown(() {
      machineLimits.forget('here');
      machineLimits.local = null;
    });
    final record = '${bin.path}/record';
    // It runs on its own, as the planner does: it records its arguments, writes its address and waits to be stopped.
    final path = await program('''
echo "\$\$" > '$record'
printf '%s\\n' "\$@" >> '$record'
dir='${runtime.path}/porelo-planner'
mkdir -p "\$dir" && chmod 700 "\$dir"
printf '{"port":${server.port},"token":"token-of-the-script"}' > "\$dir/planner.json.new"
chmod 600 "\$dir/planner.json.new" && mv "\$dir/planner.json.new" "\$dir/planner.json"
while :; do sleep 0.1; done''');
    final local = onWindows(candidates: [path]);
    addTearDown(() async {
      // The window leaves the planner it started running, so the test stops the script itself.
      final lines = await File(record).readAsLines().catchError((_) => <String>[]);
      if (lines.isNotEmpty) Process.killPid(int.parse(lines.first), ProcessSignal.sigkill);
    });

    await local.reach();
    await local.startNow();

    expect(local.notReached, isNull, reason: 'the started script wrote its address');
    expect((await File(record).readAsLines()).skip(1), ['--limits', 'services=2.0,polling=3.0']);
  });

  // Harm: the planning screen's waits on the planner follow other limits than this computer's Porelo sets.
  test('the planner found is read with this computer\'s factors', () async {
    machineLimits.local = 'here';
    machineLimits.keep('here', 'services=2.0,retries=3.0', LimitFactors.parse('services=2.0,retries=3.0'));
    addTearDown(() {
      machineLimits.forget('here');
      machineLimits.local = null;
    });
    await announce();
    final source = await WindowPlannerSource.fromAddressFile(
      (project) => PlannerProject('https://example.org/$project.git'),
      runtimeDirectory: runtime.path,
    );
    addTearDown(source.close);
    expect((source as PlanningLimited).limits.servicesOf(const Duration(seconds: 10)), const Duration(seconds: 20));
    expect(source.limits.retryPauseOf(const Duration(seconds: 1)), const Duration(seconds: 3));
  });

  // Harm: a planner started before this computer's factors were read runs the whole session at other limits.
  test(
    'on Windows the planner is neither looked for nor offered before this computer was asked for its factors',
    () async {
      final asked = Completer<void>();
      final starts = <String>[];
      final local = onWindows(
        candidates: [await program()],
        start: starting(PlannerProcess(), starts: starts),
        limitsAsked: () => asked.future,
      );
      final reached = local.reach();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(local.notReached, plannerWaitsForLimits);
      expect(local.startOffered, isFalse, reason: 'offered before the factors were asked');

      asked.complete();
      await reached;
      await local.startNow();
      expect(starts, hasLength(1));
    },
  );

  // Harm: a refused start sent through the screen's own run is reported twice, or as the screen's, not the window's.
  test('a refused start is never reported through the screen\'s run', () async {
    final local = onWindows(candidates: const []);
    await expectLater(
      local.taskEvent(
        'demo',
        'porelo',
        PlanningTaskEvent.refused,
        offer: 'o-1',
        container: '',
        machine: 'laptop',
        refusal: const PlanningStartRefusal(name: 'UnknownForge'),
      ),
      throwsA(isA<PlanningRefusal>().having((refusal) => refusal.name, 'name', 'TaskEventConflict')),
    );
  });

  // Harm: a second planner is started beside the one the window started, which holds the address, so it ends at once
  // or two answer side by side.
  test('on Windows no second planner is started while the one started answers', () async {
    final starts = <String>[];
    final local = onWindows(
      candidates: [await program()],
      start: starting(PlannerProcess(), starts: starts),
      follow: const Duration(milliseconds: 20),
    );
    await local.reach();
    await local.startNow();
    expect(local.notReached, isNull);

    await local.startNow();
    await local.reach();
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(starts, hasLength(1));
    expect(local.startOffered, isFalse, reason: 'no start is offered while the planner started answers');
  });
}

extension<T> on T {
  R let<R>(R Function(T) use) => use(this);
}
