import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/planning_fake.dart';

import '../support/world.dart';

/// Usage: the planning save is busy with {detail}
Future<void> thePlanningSaveIsBusyWith(WidgetTester tester, String detail) async {
  World.planning.refusedStory = null;
  World.planning.moveFailure = mockRefusal('org.fuin.porelo.Tasks1.Busy', {'repository': 'porelo', 'detail': detail});
}
