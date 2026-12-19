import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I choose the repository {'payments-api'}
Future<void> iChooseTheRepository(WidgetTester tester, String name) async {
  await World.toStartStep(tester, StartPage.repository);
  if (World.ofTheProjectChosen(tester, name) != true) await World.tapInView(tester, 'start-project-repository $name');
}
