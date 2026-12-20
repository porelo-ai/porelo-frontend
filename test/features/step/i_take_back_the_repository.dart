import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I take back the repository {'payments-api'}
Future<void> iTakeBackTheRepository(WidgetTester tester, String name) async {
  await World.toStartStep(tester, StartPage.repository);
  expect(World.ofTheProjectChosen(tester, name), isTrue, reason: 'nothing to take back');
  await World.tapInView(tester, 'start-project-repository $name');
}
