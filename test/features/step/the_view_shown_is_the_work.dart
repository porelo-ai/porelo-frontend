import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the view shown is the work
Future<void> theViewShownIsTheWork(WidgetTester tester) async {
  expect(find.byKey(const Key('work-page')), findsOneWidget);
}
