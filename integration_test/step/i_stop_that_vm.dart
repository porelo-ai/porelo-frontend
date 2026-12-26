import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart' show limaVmName;

import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: I stop that VM
Future<void> iStopThatVm(WidgetTester tester) => played(tester, 'lima-stop The VM stops', () async {
  // Before it goes, so that a stop that fails halfway is still known as the test's own.
  LimaRun.mark('vm-stopped');
  await limactl(const ['stop', limaVmName], most: const Duration(minutes: 2));
});
