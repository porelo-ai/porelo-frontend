import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/missing_collectors.dart';
import 'package:porelo_frontend/src/telemetry/telemetry.dart';
import 'package:porelo_frontend/src/ui/missing_collectors_said.dart';

void main() {
  const here = 'http://127.0.0.1:4318';
  final message = find.byKey(const Key('traces-no-collector'));

  Future<(ValueNotifier<TraceChoice>, MissingCollectors)> start(WidgetTester tester, TraceChoice first) async {
    final choice = ValueNotifier(first);
    final missing = MissingCollectors(choice);
    addTearDown(choice.dispose);
    addTearDown(missing.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MissingCollectorsSaid(
          missing: missing,
          child: const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );
    return (choice, missing);
  }

  Future<void> closeIt(WidgetTester tester) async {
    await tester.tap(find.descendant(of: message, matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
  }

  // Harm: the window interrupts the person every minute with what they closed.
  testWidgets('a collector is said once, and not again after its cross', (tester) async {
    final (_, missing) = await start(tester, TraceChoice.on);
    missing.missing(here);
    await tester.pumpAndSettle();
    expect(find.descendant(of: message, matching: find.textContaining(here)), findsOneWidget);
    await closeIt(tester);
    expect(message, findsNothing);

    missing.missing(here);
    await tester.pumpAndSettle();
    expect(message, findsNothing);
  });

  // Harm: a person who chose nothing, or turned traces off, is interrupted about a collector they do not have.
  for (final choice in [TraceChoice.automatic, TraceChoice.off]) {
    testWidgets('with ${choice.word} nothing is said, and it is once traces are on', (tester) async {
      final (chosen, missing) = await start(tester, choice);
      missing.missing(here);
      await tester.pumpAndSettle();
      expect(message, findsNothing);

      chosen.value = TraceChoice.on;
      missing.missing(here);
      await tester.pumpAndSettle();
      expect(message, findsOneWidget);
    });
  }

  // Harm: the second of two missing collectors is never said, or is said after traces were turned off.
  testWidgets('two at once are said one after the other, the second not once traces are off', (tester) async {
    final (chosen, missing) = await start(tester, TraceChoice.on);
    missing
      ..missing(here)
      ..missing('alpha')
      ..missing('beta');
    await tester.pumpAndSettle();
    expect(find.textContaining(here), findsOneWidget);
    expect(find.textContaining('alpha'), findsNothing);

    await closeIt(tester);
    expect(find.textContaining('answers at alpha.'), findsOneWidget);

    chosen.value = TraceChoice.off;
    await closeIt(tester);
    expect(message, findsNothing);
  });
}
