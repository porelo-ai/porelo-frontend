import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the tasks no longer hold the file {'/workspace/report.pdf'} they list
Future<void> theTasksNoLongerHoldTheFileTheyList(WidgetTester tester, String path) async {
  expect(World.backend.inTheTask.remove(path), isNotNull);
}
