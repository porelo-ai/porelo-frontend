import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the message is still open
Future<void> theMessageIsStillOpen(WidgetTester tester) async {
  expect(find.byKey(const Key('held-message-dialog')), findsOneWidget);
}
