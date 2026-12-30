import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the status line mentions {'Connected'}
Future<void> theStatusLineMentions(WidgetTester tester, String words) async {
  final line = tester.widget<Text>(find.byKey(const Key('status-line')));
  expect(line.data, contains(words));
}
