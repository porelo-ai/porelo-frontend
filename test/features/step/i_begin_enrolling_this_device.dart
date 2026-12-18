import 'package:flutter_test/flutter_test.dart';

import 'i_choose_the_command.dart';

/// Usage: I begin enrolling this device
Future<void> iBeginEnrollingThisDevice(WidgetTester tester) =>
    iChooseTheCommand(tester, 'Enroll this device on this machine');
