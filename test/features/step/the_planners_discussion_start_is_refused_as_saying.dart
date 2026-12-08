import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner's discussion Start is refused as {'NoCertifiedKey'} saying {'Porelo has no certified key left for this start.'}
///
/// Porelo refused the start the planner asked for, so the planner answers the discussion with a refused start.
Future<void> thePlannersDiscussionStartIsRefusedAsSaying(WidgetTester tester, String name, String words) async {
  World.planning.discussionRefusal = (name, words);
}
