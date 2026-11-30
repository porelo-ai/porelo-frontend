import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: it does not warn before the push is fetched
Future<void> itDoesNotWarnBeforeThePushIsFetched(WidgetTester tester) async {
  expect(find.byKey(const Key('review-fetch-here')), findsOneWidget);
  expect(find.byKey(const Key('review-fetch-warning')), findsNothing);
}
