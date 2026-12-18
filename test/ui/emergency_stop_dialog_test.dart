import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/emergency_stop.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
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

Future<EmergencyStop> _open(
  WidgetTester tester,
  FakeBackend machine,
  List<int> pressed, {
  String? Function(String task)? projectOf,
}) async {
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
          machine: 'bench',
          projectOf: projectOf ?? (_) => null,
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

  // Harm: a person agrees to stop tasks without being told which, and one they need at once is among them.
  testWidgets('the question names each task that would stop, with its project', (tester) async {
    final task = World.aTask('porelo-checkout-shell', 'checkout');
    await _open(tester, FakeBackend([task]), <int>[], projectOf: (name) => name == task.name ? task.project : null);
    expect(find.text('Stop everything on bench?'), findsOneWidget);
    final line = tester.widget<Text>(find.byKey(const ValueKey('would-stop porelo-checkout-shell')));
    expect(line.data, contains('project checkout'));
  });

  // Harm: the dialog of a preview that was read changes under a person who knows it.
  testWidgets('after a preview that was read, the dialog is as before', (tester) async {
    await _open(tester, FakeBackend(const <Task>[]), <int>[]);
    expect(find.byKey(const Key('what-would-stop')), findsOneWidget);
    expect(find.byKey(const Key('stop-unknown')), findsNothing);
    expect(find.byKey(const Key('stop-it-all')), findsOneWidget);
  });

  // Harm: a stop that left helpers running is titled as if everything stopped, and nobody ends them.
  testWidgets('a stop whose helpers outlived it is not titled as everything stopped', (tester) async {
    final machine = FakeBackend(const <Task>[])
      ..nextPanic = const Panicked(tasks: <PanickedTask>[], surviving: <String>['porelo-x-proxy'], previewed: false);
    await _open(tester, machine, <int>[]);
    await tester.tap(find.byKey(const Key('stop-it-all')));
    await tester.pumpAndSettle();
    expect(find.text('Everything is stopped'), findsNothing);
    expect(find.text('Stopped, but some helpers still run'), findsOneWidget);
    expect(find.byKey(const Key('surviving-helper')), findsOneWidget);
    expect(find.text('porelo-x-proxy'), findsOneWidget);
  });

  // Harm: a clean stop is titled as one that left something, and the person goes looking for it.
  testWidgets('a stop that left nothing running is titled as everything stopped', (tester) async {
    await _open(tester, FakeBackend(const <Task>[]), <int>[]);
    await tester.tap(find.byKey(const Key('stop-it-all')));
    await tester.pumpAndSettle();
    expect(find.text('Everything is stopped'), findsOneWidget);
    expect(find.byKey(const Key('surviving-helper')), findsNothing);
  });

  // Harm: in the stop for every machine, a machine whose helpers outlived it reads as fully stopped.
  testWidgets('the stop on every machine names the helpers that outlived it on their machine', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final clean = FakeBackend(const <Task>[]);
    final leftOver = FakeBackend(const <Task>[])
      ..nextPanic = const Panicked(tasks: <PanickedTask>[], surviving: <String>['porelo-x-proxy'], previewed: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openEmergencyStopEverywhere(
                context,
                machines: <String, FleetBackend>{'here': clean, 'there': leftOver},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stop-everywhere-now')));
    await tester.pumpAndSettle();
    String line(String machine) =>
        tester.widget<Text>(find.byKey(ValueKey<String>('everywhere $machine'))).textSpan!.toPlainText();
    expect(line('there'), contains('1 helper outlived the stop and has to be killed on the machine by hand.'));
    expect(line('here'), isNot(contains('outlived')));
  });

  // Harm: a machine that does not say whether helpers outlived the stop is titled as if everything stopped.
  testWidgets('a stop whose answer names no survivors at all is titled only as stopped', (tester) async {
    await _open(tester, _SaysNoSurvivors(), <int>[]);
    await tester.tap(find.byKey(const Key('stop-it-all')));
    await tester.pumpAndSettle();
    expect(find.text('Everything is stopped'), findsNothing);
    expect(find.text('Stopped'), findsOneWidget);
    expect(find.textContaining('did not say whether any helper outlived the stop'), findsOneWidget);
  });

  // Harm: on a narrow window the title or a helper's long name is cut, and the person cannot tell what to kill.
  testWidgets('a stop that left a helper with a long name running shows title and name whole at 390 wide', (
    tester,
  ) async {
    const long = 'porelo-checkout-shell-gate-with-a-rather-long-container-name-proxy (pid 4711)';
    final machine = FakeBackend(const <Task>[])
      ..nextPanic = const Panicked(tasks: <PanickedTask>[], surviving: <String>[long], previewed: false);
    await _open(tester, machine, <int>[]);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stop-it-all')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Stopped, but some helpers still run'), findsOneWidget);
    expect(find.text(long), findsOneWidget);
    final title = tester.getRect(find.text('Stopped, but some helpers still run'));
    expect(title.right, lessThanOrEqualTo(390));
    final name = tester.getRect(find.text(long));
    expect(name.left, greaterThanOrEqualTo(0));
    expect(name.right, lessThanOrEqualTo(390));
  });
}

/// A machine whose stop answers without saying whether any helper outlived it.
class _SaysNoSurvivors extends FakeBackend {
  _SaysNoSurvivors() : super(const <Task>[]);

  @override
  Future<Panicked> panic({bool? dryRun}) async => dryRun == true
      ? super.panic(dryRun: true)
      : Panicked.from(<String, dynamic>{'tasks': <Object>[], 'previewed': false});
}
