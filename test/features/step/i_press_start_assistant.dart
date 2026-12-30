import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I press Start assistant
Future<void> iPressStartAssistant(WidgetTester tester) async {
  final start = find.byKey(const ValueKey<String>('planning-start-assistant'));
  await tester.ensureVisible(start);
  await tester.tap(start);
  await World.settle(tester);
}
