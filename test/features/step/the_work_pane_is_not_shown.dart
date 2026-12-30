import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the work pane is not shown
Future<void> theWorkPaneIsNotShown(WidgetTester tester) async {
  expect(find.byKey(const Key('work-page')), findsNothing);
}
