import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';

import '../features/support/world.dart';
import '../support/sent_semantics.dart';

/// What a screen reader is given of an open menu.
void main() {
  // Harm: a person who cannot see the menu is not told that anything opened, and cannot use it.
  testWidgets('the menu of each task in the list hands its open entries on as buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.settle(tester);
    final menus = [for (final menu in tester.widgetList<CommandMenu>(find.byType(CommandMenu))) menu.tooltip];
    expect(menus.length, greaterThan(1), reason: 'menus beside each other in one list');
    final locked = <String>[];
    for (final menu in menus) {
      await tester.tap(find.byTooltip(menu));
      await World.settle(tester);
      expect(tester.sentButtons, containsAll(_drawn(tester)), reason: menu);
      await tester.tap(find.text('What it may reach'));
      await World.settle(tester);
      final drawn = _drawn(tester);
      locked.addAll(drawn.where((words) => words.contains('\nUnavailable: ')));
      expect(tester.sentButtons, containsAll(drawn), reason: 'the submenu of $menu');
      await tester.tapAt(const Offset(700, 790));
      await World.settle(tester);
      expect(tester.sentNames, isNot(contains('See its details')), reason: 'a closed menu is gone');
    }
    expect(locked, isNotEmpty, reason: 'locked entries were among them, each with its reason');
    semantics.dispose();
  });

  // Harm: the same for the window's own menu in the title bar.
  testWidgets('the options hand their open entries on as buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    await World.startBackend(World.work);
    await World.startApp(tester);
    await tester.tap(find.byTooltip('Options'));
    await World.settle(tester);
    expect(tester.sentButtons, containsAll(_drawn(tester)));
    await tester.tap(find.text('Appearance'));
    await World.settle(tester);
    final drawn = _drawn(tester);
    expect(drawn, containsAll(['light', 'dark']));
    expect(tester.sentButtons, containsAll(drawn));
    semantics.dispose();
  });
}

/// The words of every entry drawn in the open menu, a locked one with its reason below its name.
List<String> _drawn(WidgetTester tester) => [
  for (final entry in find.byType(MenuItemButton).evaluate())
    [
      for (final text in find.descendant(of: find.byWidget(entry.widget), matching: find.byType(Text)).evaluate())
        (text.widget as Text).data!,
    ].join('\n'),
  // What an open submenu holds belongs to it too, after its own name.
  for (final submenu in find.byType(SubmenuButton).evaluate())
    tester.widget<Text>(find.descendant(of: find.byWidget(submenu.widget), matching: find.byType(Text)).first).data!,
];
