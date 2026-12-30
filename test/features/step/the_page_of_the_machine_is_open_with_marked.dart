import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the page of the machine is open with {'Clear…'} marked
Future<void> thePageOfTheMachineIsOpenWithMarked(WidgetTester tester, String action) async {
  expect(find.byKey(ValueKey('machine-page ${World.machines.current.name}')), findsOneWidget);
  final marked = find.byKey(const Key('highlighted'));
  expect(marked, findsOneWidget, reason: 'the finder marked nothing where it went');
  expect(find.descendant(of: marked, matching: find.text(action)).hitTestable(), findsOneWidget);
}
