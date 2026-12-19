import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I keep it as {'nightly-tests'}
Future<void> iKeepItAs(WidgetTester tester, String name) async {
  await World.openMoreOptions(tester);
  if (find.byKey(const Key('template-name')).evaluate().isEmpty) await World.tapInView(tester, 'template-wanted');
  await tester.ensureVisible(find.byKey(const Key('template-name')));
  await tester.enterText(find.byKey(const Key('template-name')), name);
  await World.settle(tester);
}
