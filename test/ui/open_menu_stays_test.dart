import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/commands.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';

/// An open menu of a row while the list around it sorts itself anew.
void main() {
  late List<String> ran;
  late ValueNotifier<List<String>> order;

  Widget row(String name) => SizedBox(
    key: ValueKey('row $name'),
    height: 60,
    child: CommandMenuArea(
      child: Row(
        children: [
          Expanded(child: Text(name)),
          CommandMenu(
            key: ValueKey('menu $name'),
            tooltip: 'What can be done with $name',
            commands: [
              Command(id: 'row.open', label: 'Open', group: 'Row', run: () => ran.add('open $name')),
              Command(id: 'row.remove', label: 'Remove', group: 'Row', run: () => ran.add('remove $name')),
              Command(
                id: 'row.rename',
                label: 'Rename',
                group: 'Row',
                submenu: 'Name',
                run: () => ran.add('rename $name'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> show(WidgetTester tester, {double zoom = 1}) async {
    ran = [];
    order = ValueNotifier(['alpha', 'beta', 'gamma']);
    addTearDown(order.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Transform.scale(
            scale: zoom,
            alignment: Alignment.topLeft,
            child: ValueListenableBuilder(
              valueListenable: order,
              builder: (context, now, _) => Column(children: [for (final name in now) row(name)]),
            ),
          ),
        ),
      ),
    );
  }

  Rect placeOf(WidgetTester tester, String id) => tester.getRect(find.byKey(ValueKey<String>(id)));

  Future<void> sortAnew(WidgetTester tester) async {
    order.value = ['beta', 'gamma', 'alpha'];
    await tester.pump();
  }

  for (final (how, open) in <(String, Future<void> Function(WidgetTester))>[
    ('its button', (tester) => tester.tap(find.byTooltip('What can be done with alpha'))),
    ('a right click', (tester) => tester.tap(find.text('alpha'), buttons: kSecondaryButton)),
  ]) {
    // Harm: the menu goes from under the pointer as the list sorts itself, and the click runs another entry of it, or
    // one of a row nobody opened it on.
    testWidgets('a menu opened by $how stays where it is as its row moves, and acts on that row', (tester) async {
      await show(tester);
      await open(tester);
      await tester.pumpAndSettle();
      final before = placeOf(tester, 'row.remove');
      final row = tester.getRect(find.byKey(const ValueKey('row alpha')));

      await sortAnew(tester);

      expect(tester.getRect(find.byKey(const ValueKey('row alpha'))), isNot(row), reason: 'the row did move');
      expect(placeOf(tester, 'row.remove'), before, reason: 'in the very frame the row moves');
      await tester.pumpAndSettle();
      expect(placeOf(tester, 'row.remove'), before);
      await tester.tapAt(before.center);
      await tester.pumpAndSettle();
      expect(ran, ['remove alpha']);
    });
  }

  // Harm: the menu holds a place of an unzoomed window and jumps there.
  testWidgets('in a zoomed window it stays too', (tester) async {
    await show(tester, zoom: 0.75);
    await tester.tap(find.byTooltip('What can be done with alpha'));
    await tester.pumpAndSettle();
    final before = placeOf(tester, 'row.remove');
    await sortAnew(tester);
    expect(placeOf(tester, 'row.remove'), before);
  });

  // Harm: an entry of an open submenu goes from under the pointer.
  testWidgets('an open submenu stays with it', (tester) async {
    await show(tester);
    await tester.tap(find.byTooltip('What can be done with alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('submenu Name')));
    await tester.pumpAndSettle();
    final before = placeOf(tester, 'row.rename');
    await sortAnew(tester);
    expect(placeOf(tester, 'row.rename'), before);
    await tester.tapAt(before.center);
    await tester.pumpAndSettle();
    expect(ran, ['rename alpha']);
  });

  // Harm: the held place outlives its menu, and the next one opens where the row no longer is.
  testWidgets('opened again it stands at its row, and a click on the moved button opens it', (tester) async {
    await show(tester);
    await tester.tap(find.byTooltip('What can be done with alpha'));
    await tester.pumpAndSettle();
    final before = placeOf(tester, 'row.open');
    await sortAnew(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('row.open')), findsNothing);
    await tester.tap(find.byTooltip('What can be done with alpha'));
    await tester.pumpAndSettle();
    expect(placeOf(tester, 'row.open').top, before.top + 120);
  });
}
