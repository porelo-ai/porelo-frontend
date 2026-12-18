import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the machine holds the pull back
Future<void> theMachineHoldsThePullBack(WidgetTester tester) async {
  World.backend.sources.held['PullSubtrees'] = Completer<void>();
}
