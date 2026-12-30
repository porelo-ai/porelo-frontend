import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/tiles.dart';

/// Usage: the machine {'this machine'} can be removed from the list {false}
Future<void> theMachineCanBeRemovedFromTheList(WidgetTester tester, String machine, bool can) async {
  await toTheMachinesPage(tester, machine);
  // A page that is not there offers nothing either, which would pass this for the wrong reason.
  expect(find.byKey(const Key('machine-dangers')), findsOneWidget);
  expect(find.byKey(const Key('machine.forget')), can ? findsOneWidget : findsNothing);
}
