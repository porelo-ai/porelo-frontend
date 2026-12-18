import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I go back to the repositories
Future<void> iGoBackToTheRepositories(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.repository);
}
