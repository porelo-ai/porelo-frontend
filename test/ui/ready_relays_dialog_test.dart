import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/loopback_carrier.dart' show CarrierBudget;
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

void main() {
  const entry = Key('connections.ready');
  final ready = CarrierBudget.window.ready;

  Future<void> start(WidgetTester tester, {required bool windows}) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final before = desk;
    // After the start, which on Windows asks for a distribution by a real process.
    if (windows) desk = Desk.of('windows', const <String, String>{'SystemRoot': r'D:\Windows'});
    addTearDown(() {
      desk = before;
      ready.value = CarrierBudget.readyByDefault;
    });
    World.shell.goTo(Section.machines);
    await World.settle(tester);
  }

  Future<void> openOptions(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('options-menu')));
    await World.settle(tester);
  }

  // Harm: a number no host takes is kept, or the chosen one holds only after a restart or is lost with the window.
  testWidgets('on Windows the number is asked, bounded, and holds and is stored at once', (tester) async {
    await start(tester, windows: true);
    await openOptions(tester);
    expect(
      tester.widget<Text>(find.descendant(of: find.byKey(entry), matching: find.byType(Text))).data,
      contains('2'),
    );
    await tester.tap(find.byKey(entry));
    await World.settle(tester);

    FilledButton keep() =>
        tester.widget(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    for (final refused in ['5', '-1', '', '1.5']) {
      await tester.enterText(find.byType(TextFormField), refused);
      await World.settle(tester);
      expect(keep().onPressed, isNull, reason: '"$refused"');
    }
    expect(ready.value, CarrierBudget.readyByDefault);

    await tester.enterText(find.byType(TextFormField), '0');
    await World.settle(tester);
    await tester.tap(find.byWidget(keep()));
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(ready.value, 0);
    expect((await World.store.read())['readyRelays'], 0);
    await openOptions(tester);
    expect(
      tester.widget<Text>(find.descendant(of: find.byKey(entry), matching: find.byType(Text))).data,
      contains('0'),
    );
  });

  // Harm: a person on Linux sets what does nothing there.
  testWidgets('no other system offers it', (tester) async {
    await start(tester, windows: false);
    await openOptions(tester);
    expect(find.byKey(const Key('attention.retention')), findsOneWidget);
    expect(find.byKey(entry), findsNothing);
  });
}
