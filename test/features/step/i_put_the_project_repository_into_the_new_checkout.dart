import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I put the project repository {'api'} into the new checkout
Future<void> iPutTheProjectRepositoryIntoTheNewCheckout(WidgetTester tester, String name) async {
  await World.toStartStep(tester, StartPage.repository);
  await World.tapInView(tester, 'start-project-repository $name');
}
