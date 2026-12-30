import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';
import 'starting_says_the_host_lacks_for_builds_stored_by.dart';

/// Usage: storing {'https://ci.example.org/'} on the host is not offered
Future<void> storingOnTheHostIsNotOffered(WidgetTester tester, String address) async {
  await World.toStartStep(tester, StartPage.task);
  expect(find.byKey(const Key('start-agent')), findsOneWidget, reason: 'the step that would offer it is shown');
  expect(find.byKey(ValueKey<String>(storeMissingKey(address))), findsNothing);
  expect(World.terminals, isEmpty, reason: 'nothing ran on this computer');
}
