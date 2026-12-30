import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the title is {'this machine › checkout'}
Future<void> theTitleIs(WidgetTester tester, String title) async {
  expect(tester.widget<Text>(find.byKey(const Key('app-title'))).data, title);
}
