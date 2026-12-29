import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I look inside the set {'Container registries'}
Future<void> iLookInsideTheSet(WidgetTester tester, String label) async {
  final groups = find.byKey(const Key('egress-sets'));
  await World.reach(tester, groups);
  await tester.tap(groups);
  await World.settle(tester);
  expect(find.textContaining(label), findsOneWidget);
}
