import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the repository chosen is {'payments-api'}
Future<void> theRepositoryChosenIs(WidgetTester tester, String repository) async {
  await World.toStartStep(tester, StartPage.repository);
  expect(World.ofTheProjectChosen(tester, repository), isTrue);
  expect(World.starting.repository, repository);
}
