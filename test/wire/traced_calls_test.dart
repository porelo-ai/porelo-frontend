// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as vault;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/client/porelo_session.dart';
import 'package:porelo_frontend/src/wire/daemon_connection.dart';
import 'package:porelo_frontend/src/wire/info.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// Holds the calls to a machine over a real socket to the trace they are sent in.
void main() {
  late MockDaemon daemon;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });

  tearDown(() async {
    Trace.sink = null;
    await daemon.stop();
  });

  Backend backend() => Backend(socketPath: daemon.socketPath, label: 'mock');
  Future<PoreloClient> connect() => PoreloClient.connect(backend(), machine: 'machine-a');
  List<String?> sentWith(String call) => [
    for (final each in daemon.headersReceived['TaskControl/$call'] ?? const <Map<String, String>>[])
      each['traceparent'],
  ];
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

  // Harm: the machine's own spans stand in a trace of their own, so a slow press is not followed past the window.
  test('a call goes out with the trace of the press it was made in', () async {
    daemon.method('List', (_) => tasks(['a']));
    final client = await connect();
    final kept = KeptSpans.start();
    late TraceContext pressed;
    await Trace.action('work/repository', () async {
      final asked = Trace.start('asked');
      pressed = asked.context!;
      await asked.run(client.tasks);
      asked.end();
    });
    final call = kept.named('TaskControl/List');
    expect(sentWith('List'), [call.context.traceparent]);
    expect(call.context.traceId, pressed.traceId);
    expect(call.parent, pressed.spanId);
    expect(call.kind, TraceKind.client);
    expect(call.machines, {'machine-a'});
    expect(call.attributes, {
      TraceKey.target: 'porelod',
      TraceKey.rpcSystem: 'http',
      TraceKey.rpcService: 'TaskControl',
      TraceKey.rpcMethod: 'List',
      TraceKey.callOutcome: 'ok',
    });
  });

  // Harm: what the machine refused reads as answered, or its words leave the window.
  test('a refusal ends the call with its name, a lost connection with its type', () async {
    daemon.method('List', (_) => throw const MockRefusal('NoSuchTask', {'task': 'porelo-secret'}));
    final client = await connect();
    final kept = KeptSpans.start();
    await expectLater(client.tasks(), throwsA(isA<DaemonRefusal>()));
    final refused = kept.named('TaskControl/List');
    expect(refused.attributes[TraceKey.errorType], 'NoSuchTask');
    expect(refused.attributes[TraceKey.callOutcome], 'NoSuchTask');
    expect('${refused.attributes}', isNot(contains('secret')));

    kept.spans.clear();
    daemon.hangUpOn.add('List');
    await expectLater(client.tasks(), throwsA(isA<Disconnected>()));
    expect(kept.named('TaskControl/List').attributes[TraceKey.callOutcome], 'Disconnected');
  });

  // Harm: a call that never went out is counted as one the machine refused.
  test('a call the machine does not offer makes no span and is not sent', () async {
    final session = PoreloSession(backend(), const Duration(seconds: 5), 'machine-a')
      ..offered = const ContractCapabilities(functions: {}, protections: {});
    final kept = KeptSpans.start();
    await expectLater(
      session.call((transport) => vault.VaultClient(transport).keyslots(const vault.KeyslotsRequest())),
      throwsA(isA<FeatureNotSupported>()),
    );
    expect(kept.spans, isEmpty);
    expect(daemon.asked.keys.where((each) => each.startsWith('Vault/')), isEmpty);
  });

  // Harm: a start of many minutes is told as over with its first line.
  test('a stream with an end stands until that end', () async {
    final more = Completer<void>();
    daemon.stream('Start', (_) async* {
      yield {'line': 'building the image'};
      // The stand-in holds one event back.
      yield {'line': 'still building'};
      await more.future;
      yield {'container': 'porelo-demo-shell-9', 'exitCode': 0};
    });
    final client = await connect();
    final kept = KeptSpans.start();
    final first = Completer<void>();
    final ended = client.start(project: 'project.yml').forEach((_) {
      if (!first.isCompleted) first.complete();
    });
    await first.future;
    expect(kept.spans, isEmpty);
    more.complete();
    await ended;
    expect(kept.named('TaskControl/Start').attributes[TraceKey.callOutcome], 'ok');
    expect(sentWith('Start').single, kept.named('TaskControl/Start').context.traceparent);
  });

  // Harm: a watch holds the press it was opened in open for as long as the window runs, or is never told at all.
  test('a watch is apart from the press, and answered by its first event', () async {
    final events = StreamController<Map<String, dynamic>>();
    daemon.pushes('Watch', (_) => events.stream);
    final client = await connect();
    final kept = KeptSpans.start();
    final first = Completer<void>();
    final watching = Trace.action('work/repository', () {
      Trace.start('asked').end();
      return client.watchTasks().listen((_) {
        if (!first.isCompleted) first.complete();
      });
    });
    events.add(tasks(['a']));
    await first.future;
    final watch = kept.named('TaskControl/Watch');
    expect(watch.attributes[TraceKey.callOutcome], 'ok');
    expect(watch.context.traceId, isNot(kept.named('asked').context.traceId));
    await watching.cancel();
    expect(kept.spans.where((each) => each.name == 'TaskControl/Watch'), hasLength(1));
    await events.close();
  });

  // Harm: a machine whose watches never answer shows no trace of it.
  test('a watch that fails or is left before its first event ends its span all the same', () async {
    final client = await connect();
    final kept = KeptSpans.start();
    daemon.stream('Watch', (_) => Stream.error(const MockRefusal('NoSuchTask')));
    await expectLater(client.watchTasks(), emitsError(isA<DaemonRefusal>()));
    expect(kept.named('TaskControl/Watch').attributes[TraceKey.errorType], 'NoSuchTask');

    kept.spans.clear();
    final silent = StreamController<Map<String, dynamic>>();
    final asked = Completer<void>();
    daemon.stream('Watch', (_) {
      asked.complete();
      return silent.stream;
    });
    final watching = client.watchTasks().listen((_) {});
    await asked.future;
    await watching.cancel();
    final left = kept.named('TaskControl/Watch');
    expect(left.attributes[TraceKey.callOutcome], 'left');
    expect(left.failed, isFalse);
    await silent.close();
  });

  // Harm: the first look at a machine, which is the slow one, is missing from the trace.
  test('the look whether a daemon answers is a call as well', () async {
    final kept = KeptSpans.start();
    await askInfo(
      await DaemonConnection.open(daemon.socketPath),
      within: const Duration(seconds: 5),
      machine: 'machine-b',
    );
    final info = kept.named('TaskControl/Info');
    expect(sentWith('Info'), [info.context.traceparent]);
    expect(info.machines, {'machine-b'});
    expect(info.attributes[TraceKey.callOutcome], 'ok');
  });

  // Harm: a window whose person sends nothing marks its calls for others to follow.
  test('without a sink a call carries no trace', () async {
    daemon.method('List', (_) => tasks(['a']));
    await Trace.action('work/repository', () async => (await connect()).tasks());
    for (final each in daemon.headersReceived.values.expand((each) => each)) {
      expect(each.keys, isNot(anyOf(contains('traceparent'), contains('tracestate'))));
    }
    expect(sentWith('List'), [null]);
  });
}
