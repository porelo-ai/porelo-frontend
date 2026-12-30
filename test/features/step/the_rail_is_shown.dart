import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the rail is shown {false}
Future<void> theRailIsShown(WidgetTester tester, bool shown) async {
  expect(find.byKey(const Key('shell-rail')).hitTestable().evaluate().isNotEmpty, shown);
}
