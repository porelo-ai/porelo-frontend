import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I go on with what was left
Future<void> iGoOnWithWhatWasLeft(WidgetTester tester) => World.tapInView(tester, 'setup-go-on');
