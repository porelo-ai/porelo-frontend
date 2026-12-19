import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';
import 'i_start_new_work.dart';

/// Usage: I start new work on {'this machine'} in {'checkout'}
Future<void> iStartNewWorkOnIn(WidgetTester tester, String machine, String project) async {
  await iStartNewWork(tester);
  await World.chooseWhereItRuns(tester, machine: machine, project: project);
}
