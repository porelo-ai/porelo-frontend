import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner's assistant start is refused as {'NoCertifiedKey'} saying {'Porelo has no certified key left for this start.'}
///
/// Porelo refused the start the planner asked for, so the planner answers the assistant with a refused start.
Future<void> thePlannersAssistantStartIsRefusedAsSaying(WidgetTester tester, String name, String words) async {
  World.planning.assistantRefusal = (name, words);
}
