import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: no repository is chosen yet
Future<void> noRepositoryIsChosenYet(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.repository);
  expect(World.ofTheProjectChosen(tester, 'payments-api'), isFalse, reason: 'a repository was chosen for the person');
  expect(World.starting.repository, isNull);
}
