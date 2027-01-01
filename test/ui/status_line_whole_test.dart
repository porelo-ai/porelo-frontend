import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/ui/status_line.dart';

import '../features/support/world.dart';

class _Unreachable extends FakeBackend {
  _Unreachable() : super(const []);

  @override
  String get label => 'orchard-downstairs';

  @override
  Future<ServiceInfo> open() async => throw const Disconnected(
    'cannot reach /run/user/1000/porelod.sock: Connection refused',
    reason: DisconnectionReason.socketUnavailable,
  );
}

/// A machine whose every watch ends with [error].
class _WatchEnds extends FakeBackend {
  _WatchEnds(this.error) : super(const []);

  final Exception error;

  @override
  Stream<List<Task>> watch() => Stream<List<Task>>.error(error);
}

void main() {
  // Harm: an unreachable computer is not named, or its reason contains raw socket details.
  testWidgets('an unreachable computer is named with a plain reason in the status line', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = _Unreachable();
    addTearDown(backend.stop);
    final fleet = FleetModel(backend, retryAfter: Duration.zero);
    addTearDown(fleet.dispose);
    await fleet.connect();
    final operations = Operations();
    addTearDown(operations.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatusLine(fleet: fleet, operations: operations, machine: backend.label, onShowOperations: () {}),
        ),
      ),
    );

    final status = find.byKey(const Key('status-line'));
    final words = tester.widget<Text>(status).data;
    expect(words, 'orchard-downstairs cannot be reached: no service answers at its socket.');
    expect(words, isNot(contains('/run/user')));
    expect(words, isNot(contains('Connection refused')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the status line cut to its width is read whole by pointing at it', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final operations = Operations();
    addTearDown(operations.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            child: StatusLine(fleet: null, operations: operations, machine: 'm', onShowOperations: () {}),
          ),
        ),
      ),
    );
    final shown = tester.widget<Text>(find.byKey(const Key('status-line'))).data;
    final whole = tester.widget<Tooltip>(find.byKey(const Key('status-line-whole')));
    expect(shown, 'Not answering yet: it is being opened.');
    expect(whole.message, shown);
    expect(
      find.ancestor(of: find.byKey(const Key('status-line')), matching: find.byKey(const Key('status-line-whole'))),
      findsOneWidget,
    );
  });

  // Harm: a list that stands still because its watch failed reads as one this machine can never keep up to date.
  for (final (error, words) in const <(Exception, String)>[
    (DaemonRefusal('Failed'), 'not live, trying again'),
    (FeatureNotSupported('Watch'), 'not live'),
  ]) {
    testWidgets('a machine whose watch ended with $error reads "$words"', (tester) async {
      final backend = _WatchEnds(error);
      addTearDown(backend.stop);
      final fleet = FleetModel(backend);
      final operations = Operations();
      addTearDown(operations.dispose);
      await fleet.connect();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatusLine(fleet: fleet, operations: operations, machine: backend.label, onShowOperations: () {}),
          ),
        ),
      );
      await tester.pump();
      expect(find.text(words), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      fleet.dispose();
    });
  }
}
