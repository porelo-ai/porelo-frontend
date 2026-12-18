import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the project of {'porelo-checkout-migrate'} is {'online'}
Future<void> theProjectOfIs(WidgetTester tester, String work, String securityClass) async {
  // An online project reviews nothing, so nothing of its work waits.
  World.backend.sayOfTask(work, <String, dynamic>{'securityClass': securityClass, 'waiting': 0});
  await World.settle(tester);
}
