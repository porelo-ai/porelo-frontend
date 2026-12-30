import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: no notice says a Start was refused
Future<void> noNoticeSaysAStartWasRefused(WidgetTester tester) async {
  expect(find.byType(SnackBar), findsNothing);
}
