import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the message is no longer open
Future<void> theMessageIsNoLongerOpen(WidgetTester tester) async {
  expect(find.byKey(const Key('held-message-dialog')), findsNothing);
}
