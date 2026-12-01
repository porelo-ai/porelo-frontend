import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the draft {1} of the work {'porelo-checkout-shell'} is pushed out
Future<void> theDraftOfTheWorkIsPushedOut(WidgetTester tester, num number, String work) async {
  World.backend.dropDraft(work, number.toInt());
  await World.settle(tester);
}
