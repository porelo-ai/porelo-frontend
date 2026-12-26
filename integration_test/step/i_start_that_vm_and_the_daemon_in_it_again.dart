import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart' show limaVmName;

import '../support/lima_run.dart';
import '../support/remote.dart';
import '../support/story_play.dart';

/// Usage: I start that VM and the daemon in it again
Future<void> iStartThatVmAndTheDaemonInItAgain(WidgetTester tester) =>
    played(tester, 'lima-start The VM and its daemon start again', () async {
      await limactl(const ['start', '--tty=false', limaVmName], most: const Duration(minutes: 5));
      await onTheTestMachine('systemctl --user start porelod');
      LimaRun.mark('daemon-stopped', holds: false);
      LimaRun.mark('vm-stopped', holds: false);
    });
