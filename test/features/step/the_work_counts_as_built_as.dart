import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the work {'porelo-checkout-migrate'} counts as built as {'failure'}
Future<void> theWorkCountsAsBuiltAs(WidgetTester tester, String work, String built) async {
  World.backend.sayOfTask(work, <String, dynamic>{'built': built});
  await World.settle(tester);
}
