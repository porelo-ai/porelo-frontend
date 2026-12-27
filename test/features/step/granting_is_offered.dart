import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/connections_menu.dart';
import '../support/world.dart';

/// Usage: granting {'jira'} is offered
Future<void> grantingIsOffered(WidgetTester tester, String name) async {
  await openTheMenuOf(tester, name);
  expect(find.descendant(of: credentialMenuEntry('grant $name'), matching: find.text('Grant it')), findsOneWidget);
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await World.settle(tester);
}
