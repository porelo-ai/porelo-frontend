import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: work {'porelo-checkout-planned'} in {'checkout'} has the conversation {'plan-1'}
Future<void> workInHasTheConversation(WidgetTester tester, String work, String project, String conversation) async {
  World.backend.publish([...World.backend.tasksNow, World.aConversingTask(work, project, conversation)]);
}
