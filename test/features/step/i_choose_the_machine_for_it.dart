import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I choose the machine {'elsewhere'} for it
Future<void> iChooseTheMachineForIt(WidgetTester tester, String machine) =>
    World.chooseAtTheStart(tester, 'start-machine', machine);
