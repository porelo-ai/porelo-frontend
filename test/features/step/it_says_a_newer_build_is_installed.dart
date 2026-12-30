import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: it says a newer build is installed
Future<void> itSaysANewerBuildIsInstalled(WidgetTester tester) async {
  expect(find.byKey(const Key('newer-version')), findsOneWidget);
}
