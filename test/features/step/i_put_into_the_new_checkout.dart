import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I put {'acme/api'} into the new checkout
Future<void> iPutIntoTheNewCheckout(WidgetTester tester, String name) async {
  await World.tapInView(tester, 'start-forge-repository $name');
}
