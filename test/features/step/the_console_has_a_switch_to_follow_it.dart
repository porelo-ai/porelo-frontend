import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the console has a switch to follow it
Future<void> theConsoleHasASwitchToFollowIt(WidgetTester tester) async {
  expect(find.byKey(const Key('follow')), findsOneWidget);
}
