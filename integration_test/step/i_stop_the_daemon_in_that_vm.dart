import 'package:flutter_test/flutter_test.dart';

import '../support/lima_run.dart';
import '../support/remote.dart';
import '../support/story_play.dart';

/// Usage: I stop the daemon in that VM
Future<void> iStopTheDaemonInThatVm(WidgetTester tester) => played(tester, 'lima-daemon Its daemon stops', () async {
  await untilTheVmAnswers(tester, const Duration(minutes: 2));
  await toThePageOfTheVm(tester);
  LimaRun.mark('daemon-stopped');
  await onTheTestMachine('''
systemctl --user stop porelod.socket porelod.service 2>/dev/null || systemctl --user stop porelod
! systemctl --user is-active --quiet porelod || { echo "porelod still runs" >&2; exit 1; }
''');
});
