import 'package:flutter_test/flutter_test.dart';

import '../support/lima_run.dart';

/// Usage: that VM was set up in time
Future<void> thatVmWasSetUpInTime(WidgetTester tester) async {
  final until = LimaRun.worksUntil;
  if (until == null || !LimaRun.watched) {
    fail('not tried: the scenario that sets the VM up failed, and its failure is the one to read');
  }
  if (DateTime.now().isAfter(until)) fail('the ${LimaRun.working.inMinutes} minutes after the setup are over');
}
