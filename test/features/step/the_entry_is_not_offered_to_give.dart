import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the entry {'a-provider'} is not offered to give
Future<void> theEntryIsNotOfferedToGive(WidgetTester tester, String entry) async {
  await World.addACredential(tester);
  expect(find.byKey(const Key('start-credential-none')), findsOneWidget, reason: 'the choice is open');
  expect(World.fieldOffering(tester, id: 'start-credential $entry'), isNull);
}
