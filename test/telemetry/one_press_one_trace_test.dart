// The stand-in for a machine listens on a unix socket.
@Tags(['linux'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/telemetry/press_binding.dart';
import 'package:porelo_mock/mock_daemon.dart';
import 'package:porelo_planning/src/shared/http/planner_http.dart';

import '../support/said.dart';

void main() {
  // Harm: what a press made slow is looked for in one program, while the other one's part stands in another trace.
  for (final (how, word, press) in <(String, String, Future<void> Function(WidgetTester))>[
    ('a press', 'repository', (tester) => tester.tap(find.byType(FilledButton))),
    (
      'Enter in a field',
      'repository',
      (tester) async {
        await tester.showKeyboard(find.byType(TextField));
        await tester.testTextInput.receiveAction(TextInputAction.done);
      },
    ),
  ]) {
    testWidgets('$how that asks a machine and the planner is one trace in both', (tester) async {
      // The test binding answers each HTTP request itself; the planner's is a real one here.
      final overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      PressBinding.page = () => 'work';
      addTearDown(() => HttpOverrides.global = overrides);
      addTearDown(() => PressBinding.page = null);

      Future<void>? asked;
      late Future<void> Function() ask;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              key: Key(word),
              children: [
                FilledButton(onPressed: () => asked = ask(), child: const Text('Ask')),
                TextField(onSubmitted: (_) => asked = onEnter(() => ask())),
              ],
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        final daemon = MockDaemon();
        await daemon.start();
        daemon.method('List', (_) => said(contract.WatchAnswer.fromJson, {'tasks': <Object>[]}).toJson());
        final atThePlanner = <String?>[];
        final planner = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        planner.listen((request) async {
          atThePlanner.add(request.headers.value('traceparent'));
          await request.drain<void>();
          request.response
            ..headers.contentType = ContentType.json
            ..write('{}');
          await request.response.close();
        });
        final client = await PoreloClient.connect(
          Backend(socketPath: daemon.socketPath, label: 'mock'),
          machine: 'machine-a',
        );
        ask = () async {
          await client.tasks();
          await callPlanner('GET', const [
            'projects',
            'demo',
            'plans',
          ], open: () => Socket.connect(planner.address, planner.port));
        };
        final kept = KeptSpans.start();
        try {
          await press(tester);
          await asked!.timeout(const Duration(seconds: 10));
          final atTheMachine = daemon.headersReceived['TaskControl/List']!.single['traceparent'];
          final toTheMachine = kept.named('TaskControl/List');
          final toThePlanner = kept.named('/projects/{project}/plans');
          expect(atTheMachine, toTheMachine.context.traceparent);
          expect(atThePlanner, [toThePlanner.context.traceparent]);
          expect(toThePlanner.context.traceId, toTheMachine.context.traceId);
          expect(toThePlanner.context.spanId, isNot(toTheMachine.context.spanId));
          await Future<void>.delayed(Trace.idle + const Duration(milliseconds: 200));
          expect(kept.named('work/$word').context.traceId, toTheMachine.context.traceId);
        } finally {
          kept.stop();
          await planner.close(force: true);
          await daemon.stop();
        }
      });
    });
  }
}
