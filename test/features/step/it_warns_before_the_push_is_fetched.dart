import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: it warns before the push is fetched
Future<void> itWarnsBeforeThePushIsFetched(WidgetTester tester) async {
  expect(find.byKey(const Key('review-fetch-warning')), findsOneWidget);
  // Asked again before anything is fetched here, and nothing asked of the desktop or git when it is put away.
  World.pickedFolder = '/home/me/checkout';
  final button = find.byKey(const Key('review-fetch-here'));
  await tester.ensureVisible(button);
  await World.settle(tester);
  await tester.tap(button);
  await World.settle(tester);
  expect(find.byKey(const Key('fetch-here-warning')), findsOneWidget);
  await tester.tap(find.byKey(const Key('fetch-here-not-now')));
  await World.settle(tester);
  expect(World.gitRanHere, isEmpty);
  expect(World.terminals, isEmpty);
}
