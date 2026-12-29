import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I add the machine
Future<void> iAddTheMachine(WidgetTester tester) => World.tapInView(tester, 'wizard-add');
