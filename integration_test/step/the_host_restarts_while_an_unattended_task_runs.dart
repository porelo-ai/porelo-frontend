import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: the host restarts while an unattended task runs
///
/// The driver reboots the host, by libvirt, once its probe saw an unattended task of the plan running there; which task
/// it was is the driver's probe, kept for the line after Go on.
Future<void> theHostRestartsWhileAnUnattendedTaskRuns(WidgetTester tester) =>
    eachStep(tester, 14, 'the host restarts while an unattended task runs', () async {
      await askTheDriver('reboot-host', patience: const Duration(minutes: 15));
      final interrupted = theDriversProbe('before-reboot')['running'];
      if (interrupted is! String || interrupted.isEmpty) {
        fail('the driver saw no unattended task running before the reboot');
      }
      EachMachine.found['interrupted'] = interrupted;
    });
