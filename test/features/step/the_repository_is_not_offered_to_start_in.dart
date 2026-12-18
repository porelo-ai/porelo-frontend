import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the repository {'checkout'} is not offered to start in
Future<void> theRepositoryIsNotOfferedToStartIn(WidgetTester tester, String repository) async {
  await World.toStartStep(tester, StartPage.repository);
  // Asked where repositories are offered, or nothing is offered for no reason of the project's.
  expect(find.byKey(const Key('start-repository')), findsOneWidget);
  expect(
    World.fieldOffering(tester, id: 'start-repository-$repository'),
    isNull,
    reason: '$repository is offered as a place to work',
  );
}
