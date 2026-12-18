import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I look for {'api'} in my forges
Future<void> iLookForInMyForges(WidgetTester tester, String words) async {
  await tester.enterText(find.byKey(const Key('start-forges-search')), words);
  await World.settle(tester);
}
