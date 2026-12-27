import 'package:flutter_test/flutter_test.dart';

import '../support/story_play.dart';
import 'i_open_planning.dart';

/// Usage: no note says planning is not offered
Future<void> noNoteSaysPlanningIsNotOffered(WidgetTester tester) => played(
  tester,
  '4 no note says planning is not offered',
  () async {
    if (planningNotOffered(tester) case final said?) {
      fail('asked for no note that planning is not offered; the window says: $said');
    }
  },
  leansOn: 'window-planner',
  goesOn: true,
);
