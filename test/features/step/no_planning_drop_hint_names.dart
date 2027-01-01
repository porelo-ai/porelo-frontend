import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/planning.dart';

/// Usage: no planning drop hint names {state}
Future<void> noPlanningDropHintNames(WidgetTester tester, String state) async {
  // A box that takes the held card draws its border twice as wide; a working state's says what the drop does as well.
  // The box is built whether or not its phase shows it, so the hint is read even out of view.
  final box = find.byKey(Key('planning-box $state'), skipOffstage: false);
  expect(box, findsOneWidget);
  expect(find.descendant(of: box, matching: find.textContaining('Drop here', skipOffstage: false)), findsNothing);
  expect(planningBoxBorders(tester, state), [1.0], reason: 'the box of $state shows the held story as taken');
}
