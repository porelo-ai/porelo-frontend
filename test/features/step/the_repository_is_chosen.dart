import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the repository {'payments-api'} is chosen
Future<void> theRepositoryIsChosen(WidgetTester tester, String repository) async {
  await World.toStartStep(tester, StartPage.repository, mayBeHeld: true);
  final field = World.fieldOffering(tester, id: 'start-repository-$repository');
  if (field == null) {
    // Work that goes on has nothing to choose: the repository is read in the review, without a way to change it.
    await World.toStartStep(tester, StartPage.review);
    expect(find.byKey(const Key('wizard-change-0')), findsNothing);
  } else {
    expect(field.value, repository);
  }
  expect(find.text(repository), findsWidgets, reason: 'and it can be read there');
}
