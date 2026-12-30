import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/tiles.dart';
import '../support/world.dart';
import '../../support/menu_entries.dart';

/// Usage: I choose {'Stop it and remove it'} from the menu of the tile {'porelo-shared-shell'}
Future<void> iChooseFromTheMenuOfTheTile(WidgetTester tester, String label, String work) async {
  await toTheTile(tester, work);
  await tester.tap(
    find.descendant(
      of: tileFor(work),
      matching: find.byWidgetPredicate(
        (each) => each.key is ValueKey<String> && (each.key! as ValueKey<String>).value.startsWith('tile-menu'),
      ),
    ),
  );
  await World.settle(tester);
  // Opened from its submenu first, where it stands in one, as a person would.
  final item = await revealMenuEntryLabeled(tester, label);
  await tester.ensureVisible(item);
  await tester.pump();
  await tester.tap(item);
  await World.settle(tester);
}
