import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';
import '../support/world.dart';

/// Usage: the planning save of {story} is still queued
///
/// The oldest save of the story the planner has not ended stands queued on its board, not yet being written.
Future<void> thePlanningSaveOfIsStillQueued(WidgetTester tester, String story) async {
  final save = World.planning.queuedSaveOf(story);
  // A window that drops, ends or resends the save on leaving or closing makes this fail.
  final pending = planningMaps(World.planning.board('checkout'), 'pendingSaves').where((each) => each['id'] == save);
  expect(pending, hasLength(1));
  expect(pending.single['state'], 'QUEUED');
}
