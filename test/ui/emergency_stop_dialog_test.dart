import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/emergency_stop.dart';
import 'package:porelo_frontend/src/ui/emergency_stop_view.dart';

import '../features/support/world.dart';

/// A machine whose preview fails as told, and whose stop answers.
class _PreviewFails extends FakeBackend {
  _PreviewFails(this.failure) : super(const <Task>[]);

  final Object failure;

  @override
  Future<Panicked> panic({bool? dryRun}) async {
    if (dryRun == true) throw failure;
    return super.panic(dryRun: dryRun);
  }
}

Future<EmergencyStop> _open(WidgetTester tester, FakeBackend machine, List<int> pressed) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final stop = EmergencyStop();
  addTearDown(stop.dispose);
  await stop.consider(machine);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: EmergencyStopDialog(
          stopping: stop,
          onStopEverything: () {
            pressed.add(1);
            stop.stopEverything(machine);
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return stop;
}

void main() {
  // Harm: a person who needs the stop cannot press it, because the machine could not say what it would stop.
  for (final (label, failure) in <(String, Object)>[
    ('refused', const VarlinkException('org.fuin.porelo.Tasks1.Busy')),
    ('lost contact', const VarlinkDisconnected('the tunnel went away')),
  ]) {
    testWidgets('a preview that $label still offers the stop, with leaving as the default', (tester) async {
      final pressed = <int>[];
      final stop = await _open(tester, _PreviewFails(failure), pressed);
      expect(find.byKey(const Key('stop-problem')), findsOneWidget);
      expect(find.byKey(const Key('stop-unknown')), findsOneWidget);
      final leave = find.byKey(const Key('leave-it-running'));
      expect(tester.widget<FilledButton>(leave).autofocus, isTrue);
      await tester.tap(find.byKey(const Key('stop-it-all')));
      await tester.pumpAndSettle();
      expect(pressed, [1]);
      expect(stop.done, isNotNull);
      expect(find.byKey(const Key('stop-result')), findsOneWidget);
    });
  }

  // Harm: a button that can do nothing at the one moment somebody needs it.
  testWidgets('a machine without the call says so and offers no stop', (tester) async {
    await _open(tester, _PreviewFails(const FeatureNotSupported('Panic')), <int>[]);
    expect(find.byKey(const Key('stop-problem')), findsOneWidget);
    expect(find.byKey(const Key('stop-it-all')), findsNothing);
  });

  // Harm: the dialog of a preview that was read changes under a person who knows it.
  testWidgets('after a preview that was read, the dialog is as before', (tester) async {
    await _open(tester, FakeBackend(const <Task>[]), <int>[]);
    expect(find.byKey(const Key('what-would-stop')), findsOneWidget);
    expect(find.byKey(const Key('stop-unknown')), findsNothing);
    expect(find.byKey(const Key('stop-it-all')), findsOneWidget);
  });
}
