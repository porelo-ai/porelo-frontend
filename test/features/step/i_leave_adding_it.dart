import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I leave adding it
Future<void> iLeaveAddingIt(WidgetTester tester) => World.tapInView(tester, 'wizard-leave');
