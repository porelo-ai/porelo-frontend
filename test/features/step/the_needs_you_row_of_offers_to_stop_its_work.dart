import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the Needs you row of {issue} offers to stop its work
Future<void> theNeedsYouRowOfOffersToStopItsWork(WidgetTester tester, String issue) async {
  final stop = find.byKey(Key('story-work-stop $issue'));
  expect(find.byKey(Key('story-work-stop $issue why')), findsNothing);
  expect(stop, findsOneWidget);
  expect(tester.widget<OutlinedButton>(stop).onPressed, isNotNull);
}
