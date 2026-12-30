import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I open the assistant's terminal from the board
Future<void> iOpenTheAssistantsTerminalFromTheBoard(WidgetTester tester) async {
  final open = find.byKey(const Key('assistant-start-open'));
  await tester.ensureVisible(open);
  await tester.tap(open);
  await World.settle(tester);
}
