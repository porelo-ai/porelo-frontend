import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I start the assistant with the agent {'other-agent'}
Future<void> iStartTheAssistantWithTheAgent(WidgetTester tester, String agent) async {
  await tester.tap(find.byKey(const Key('assistant-agent')));
  await World.settle(tester);
  await tester.tap(find.byKey(ValueKey<String>('start-agent-choice $agent')).last);
  await World.settle(tester);
  // Not the model the work rules name for it.
  await tester.enterText(find.byKey(const Key('assistant-model')), 'chosen-model');
  await tester.pump();
  await tester.tap(find.byKey(const Key('wizard-next')));
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('wizard-start')));
  await World.settle(tester);
}
