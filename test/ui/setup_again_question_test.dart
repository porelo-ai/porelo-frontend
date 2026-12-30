import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/machine_details_dialog.dart';

void main() {
  // Harm: one press in a menu runs a whole setup again on a host that works.
  testWidgets('running the setup of a ready host again asks first', (tester) async {
    var ran = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => askToRunSetupAgain(context, host: 'bench', people: null, run: (_) => ran++),
              child: const Text('again'),
            ),
          ),
        ),
      ),
    );
    Future<void> press(Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    await press(find.text('again'));
    expect(find.byKey(const Key('setup-again-question')), findsOneWidget);
    expect(ran, 0);
    await press(find.text('Not now'));
    expect(ran, 0);
    await press(find.text('again'));
    await press(find.byKey(const Key('setup-again-yes')));
    expect(ran, 1);
  });

  // Harm: a raised number is lost, a kept one goes unseen and is cleared, or a refused one starts a setup.
  testWidgets('the question holds the kept number of people, and runs for the one given there', (tester) async {
    final ran = <int?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => askToRunSetupAgain(context, host: 'bench', people: 3, run: ran.add),
              child: const Text('again'),
            ),
          ),
        ),
      ),
    );
    Future<void> press(Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    final field = find.byKey(const Key('host-setting people'));
    final yes = find.byKey(const Key('setup-again-yes'));
    await press(find.text('again'));
    expect(tester.widget<TextField>(field).controller!.text, '3');
    for (final refused in ['0', '-2', '1.5', 'many']) {
      await tester.enterText(field, refused);
      await press(yes);
      expect(find.byKey(const Key('setup-again-question')), findsOneWidget, reason: refused);
      expect(ran, isEmpty, reason: refused);
    }
    await tester.enterText(field, '8');
    await press(yes);
    expect(ran, [8]);
    await press(find.text('again'));
    await tester.enterText(field, '');
    await press(yes);
    expect(ran, [8, null]);
    expect(find.byKey(const Key('setup-again-question')), findsNothing);
  });
}
