import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: stopping everything everywhere is not offered
Future<void> stoppingEverythingEverywhereIsNotOffered(WidgetTester tester) async {
  expect(tester.widget<IconButton>(find.byKey(const Key('stop-everywhere-bar'))).onPressed, isNull);
}
