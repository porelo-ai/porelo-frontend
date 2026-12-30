import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: {'api.stripe.com'} is marked as added by the repository
Future<void> isMarkedAsAddedByTheRepository(WidgetTester tester, String host) async {
  expect(find.byKey(ValueKey<String>('added $host')), findsOneWidget);
}
