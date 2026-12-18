import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
              onPressed: () => askToRunSetupAgain(context, host: 'bench', run: () => ran++),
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
}
