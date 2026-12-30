import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';
import '../support/menu_entries.dart';
import '../support/removed_flows.dart';

Future<void> _find(WidgetTester tester, String words) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await World.settle(tester);
  await tester.enterText(find.byKey(const Key('command-query')), words);
  await World.settle(tester);
}

void main() {
  // Harm: a person who holds every role is still offered a flow that no longer does anything.
  testWidgets('the finder and the project menu offer no removed flow to a person holding every role', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    World.fleet.selectProject('checkout');
    World.shell.goTo(Section.project);
    await World.settle(tester);
    await _find(tester, 'Remove this project');
    expect(find.widgetWithText(ListTile, 'Remove this project'), findsOneWidget, reason: 'the finder is asked');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await World.settle(tester);
    for (final words in removedFlows) {
      await _find(tester, words);
      expect(
        find.descendant(of: find.byType(ListTile), matching: find.textContaining(words)),
        findsNothing,
        reason: words,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await World.settle(tester);
    }
    await World.tapInView(tester, 'project-menu');
    // Each submenu opened in turn: an entry inside a closed one would pass unseen.
    final opened = await checkEverySubmenu(tester, () {
      for (final words in removedFlows) {
        expect(find.textContaining(words), findsNothing, reason: words);
      }
    });
    expect(opened, 3, reason: 'Upstream and forge, Messages and Look');
  });
}
