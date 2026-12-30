import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the tab of {'porelo-billing-shell'} is not chosen
Future<void> theTabOfIsNotChosen(WidgetTester tester, String work) async {
  expect(tester.widget<Text>(find.byKey(const Key('running-name'))).data, isNot(work));
}
