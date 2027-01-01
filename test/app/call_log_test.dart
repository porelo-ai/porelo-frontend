// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/call_log.dart';
import 'package:porelo_frontend/src/app/window_log.dart';
import 'package:porelo_frontend/src/client/porelo_session.dart';
import 'package:porelo_frontend/src/wire/daemon_connection.dart';
import 'package:porelo_frontend/src/wire/info.dart';
import 'package:porelo_frontend/src/wire/traced_transport.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// Holds what the window's log says of each request to a machine, over a real socket.
void main() {
  late MockDaemon daemon;
  late Directory scratch;
  late ValueNotifier<LogLevel> level;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    scratch = Directory.systemTemp.createTempSync('call-log-');
    level = ValueNotifier<LogLevel>(LogLevel.debug);
    windowLog = WindowLog(scratch.path, level: level, keepPrivate: (_, {directory = false}) async {});
    await windowLog.ready();
    logCalls();
  });

  tearDown(() async {
    Trace.sink = null;
    windowLog = WindowLog.off();
    level.dispose();
    await daemon.stop();
    scratch.deleteSync(recursive: true);
  });

  PoreloSession session() =>
      PoreloSession(Backend(socketPath: daemon.socketPath, label: 'mock'), const Duration(seconds: 5), 'machine-a');
  Future<PoreloClient> connect() => PoreloClient.connect(
    Backend(socketPath: daemon.socketPath, label: 'mock'),
    machine: 'machine-a',
  );
  final form = RegExp(
    r'^\S+Z DEBUG \[machine-a\] step=(\d+) (\S+) (start|start stream|end result=(\w+) ms=\d+)(?: trace=[0-9a-f]{32})?$',
  );
  // Each line without its time, with the numbers counted from the first one of the test and the duration left out.
  List<String> lines() {
    final file = File('${scratch.path}/${WindowLog.fileName}');
    if (!file.existsSync()) return const [];
    int? first;
    return [
      for (final line in file.readAsLinesSync())
        if (form.firstMatch(line) case final found?)
          '${int.parse(found[1]!) - (first ??= int.parse(found[1]!)) + 1} ${found[2]} '
              '${found[3]!.replaceFirst(RegExp(r' ms=\d+$'), '')}'
        else
          'not in the agreed form: $line',
    ];
  }

  Map<String, dynamic> tasks(List<String> names) => said(contract.WatchAnswer.fromJson, {
    'tasks': [
      for (final name in names)
        {
          'name': name,
          'project': 'demo',
          'securityClass': 'guarded',
          'state': 'Up 2 minutes',
          'running': true,
          'helpers': 4,
        },
    ],
  }).toJson();

  Future<contract.ListAnswer> list(PoreloSession over, {Future<void>? abandoned}) => over.call(
    (transport) => contract.TaskControlClient(transport).list(const contract.ListRequest()),
    abandoned: abandoned,
  );

  // Harm: a journey that waits for the window to be done goes on while a request still runs, or waits for ever.
  test('a request has a line where it starts and one where it ends, with one number, without traces', () async {
    daemon.method('List', (_) => tasks(['a']));
    final over = session();
    await list(over);
    await list(over);
    expect(lines(), [
      '1 TaskControl/List start',
      '1 TaskControl/List end result=ok',
      '2 TaskControl/List start',
      '2 TaskControl/List end result=ok',
    ]);
  });

  // Harm: a name, a path or what a machine said lies in a file that is handed on for a fault.
  test('a refusal and a lost connection end as failed, and none of their words is written', () async {
    daemon.method('List', (_) => throw const MockRefusal('NoSuchTask', {'task': 'porelo-secret'}));
    final over = session();
    await expectLater(list(over), throwsA(anything));
    daemon.hangUpOn.add('List');
    await expectLater(list(over), throwsA(anything));
    expect(lines(), [
      '1 TaskControl/List start',
      '1 TaskControl/List end result=failed',
      '2 TaskControl/List start',
      '2 TaskControl/List end result=failed',
    ]);
  });

  // Harm: a request nobody waits for any more is read as one the machine failed.
  test('a request that is left ends as canceled', () async {
    final asked = Completer<void>();
    final never = Completer<Map<String, dynamic>>();
    daemon.method('List', (_) {
      asked.complete();
      return never.future;
    });
    final leave = Completer<void>();
    final waiting = expectLater(list(session(), abandoned: leave.future), throwsA(anything));
    await asked.future;
    leave.complete();
    await waiting;
    never.complete(tasks(['a']));
    expect(lines(), ['1 TaskControl/List start', '1 TaskControl/List end result=canceled']);
  });

  // Harm: a check of a start that was replaced holds the machine and its forges until its own end.
  test('a check whether work can start ends once nobody waits for it', () async {
    final asked = Completer<void>();
    final never = Completer<Map<String, dynamic>>();
    daemon.method('CanStart', (_) {
      asked.complete();
      return never.future;
    });
    final client = await connect();
    final leave = Completer<void>();
    final waiting = expectLater(
      client.canStart(project: 'demo', abandoned: leave.future),
      throwsA(isA<Disconnected>().having((lost) => lost.reason, 'reason', DisconnectionReason.noLongerWanted)),
    );
    await asked.future;
    leave.complete();
    await waiting;
    expect(lines().last, endsWith('TaskControl/CanStart end result=canceled'));
    never.complete(const <String, dynamic>{});
  });

  // Harm: a watch counts as a request still running, so the window never looks done; or its end is told while it runs.
  for (final traced in [false, true]) {
    test('a watch is marked and ends when it is closed, ${traced ? 'with' : 'without'} traces', () async {
      if (traced) KeptSpans.start();
      final events = StreamController<Map<String, dynamic>>();
      daemon.pushes('Watch', (_) => events.stream);
      final client = await connect();
      final first = Completer<void>();
      final watching = client.watchTasks().listen((_) {
        if (!first.isCompleted) first.complete();
      });
      events.add(tasks(['a']));
      await first.future;
      Iterable<String> ofTheWatch() => lines().where((line) => line.contains('/Watch '));
      final number = ofTheWatch().first.split(' ').first;
      expect(ofTheWatch(), ['$number TaskControl/Watch start stream']);
      await watching.cancel();
      expect(ofTheWatch(), ['$number TaskControl/Watch start stream', '$number TaskControl/Watch end result=canceled']);
      await events.close();
    });
  }

  // Harm: the line of a slow request leads to no trace, or its end to another one than its start.
  test('both lines of a request name its trace while traces are on', () async {
    daemon.method('List', (_) => tasks(['a']));
    final kept = KeptSpans.start();
    await list(session());
    final ids = [
      for (final line in File('${scratch.path}/${WindowLog.fileName}').readAsLinesSync()) line.split(' trace=').last,
    ];
    final trace = kept.named('TaskControl/List').context.traceId;
    expect(ids, [trace, trace]);
  });

  // Harm: a start that runs for minutes reads as done with its first line.
  test('a stream with an end is not marked and ends with it', () async {
    final more = Completer<void>();
    daemon.stream('Start', (_) async* {
      yield {'line': 'building the image'};
      // The stand-in holds one event back.
      yield {'line': 'still building'};
      await more.future;
      yield {'container': 'porelo-demo-shell-9', 'exitCode': 0};
    });
    final client = await connect();
    final first = Completer<void>();
    final ended = client.start(project: 'project.yml').forEach((_) {
      if (!first.isCompleted) first.complete();
    });
    await first.future;
    expect(lines().last, endsWith('TaskControl/Start start'));
    more.complete();
    await ended;
    expect(lines().last, endsWith('TaskControl/Start end result=ok'));
  });

  // Harm: the first look at a machine, the slow one, is missing, so the window looks done while it still connects.
  test('the look whether a daemon answers is a request as well', () async {
    await askInfo(
      await DaemonConnection.open(daemon.socketPath),
      within: const Duration(seconds: 5),
      machine: 'machine-a',
    );
    expect(lines(), ['1 TaskControl/Info start', '1 TaskControl/Info end result=ok']);
  });

  // Harm: the window asks its machines before its log stands, so its first request has an end and no start.
  test('a request that runs when the log is begun has its start line then', () async {
    CallSteps.told = null;
    final asked = Completer<void>();
    final answer = Completer<Map<String, dynamic>>();
    daemon.method('List', (_) {
      asked.complete();
      return answer.future;
    });
    final waiting = list(session());
    await asked.future;
    expect(lines(), isEmpty);
    windowLog.info('The window started.', machine: 'machine-a');
    logCalls();
    answer.complete(tasks(['a']));
    await waiting;
    expect(lines(), [
      startsWith('not in the agreed form'),
      '1 TaskControl/List start',
      '1 TaskControl/List end result=ok',
    ]);
  });

  // Harm: a window at its usual level fills the disk with what it asks every few seconds.
  test('at INFO nothing is written of a request', () async {
    daemon.method('List', (_) => tasks(['a']));
    level.value = LogLevel.info;
    await list(session());
    expect(lines(), isEmpty);
  });
}
