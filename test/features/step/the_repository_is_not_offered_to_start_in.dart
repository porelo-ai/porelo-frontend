import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the repository {'checkout'} is not offered to start in
Future<void> theRepositoryIsNotOfferedToStartIn(WidgetTester tester, String repository) async {
  await World.toStartStep(tester, StartPage.repository);
  // Asked where repositories are offered, or nothing is offered for no reason of the project's.
  expect(find.byKey(const Key('start-project-count')), findsOneWidget);
  expect(World.ofTheProjectChosen(tester, repository), isNull, reason: '$repository is offered as a place to work');
}
