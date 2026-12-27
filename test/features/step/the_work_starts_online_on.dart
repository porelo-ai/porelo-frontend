import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the work starts online on {'elsewhere'}
Future<void> theWorkStartsOnlineOn(WidgetTester tester, String machine) async {
  expect(machine, 'elsewhere', reason: 'the other machine of this world');
  expect(World.elsewhere.startedOnline, <bool>[true]);
  expect(World.elsewhere.askedOnline.last, isTrue);
  expect(World.backend.starts, isEmpty);
}
