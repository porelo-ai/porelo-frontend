import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the tab offers to read its log
Future<void> theTabOffersToReadItsLog(WidgetTester tester) async {
  expect(find.byKey(const Key('running-read-log')), findsOneWidget);
}
