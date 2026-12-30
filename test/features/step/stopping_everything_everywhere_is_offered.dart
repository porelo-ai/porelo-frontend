import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: stopping everything everywhere is offered
Future<void> stoppingEverythingEverywhereIsOffered(WidgetTester tester) async {
  expect(tester.widget<IconButton>(find.byKey(const Key('stop-everywhere-bar'))).onPressed, isNotNull);
}
