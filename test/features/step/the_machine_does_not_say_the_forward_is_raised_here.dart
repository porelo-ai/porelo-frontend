import 'package:flutter_test/flutter_test.dart';

import '../support/tiles.dart';

/// Usage: the machine {'the build machine'} does not say the forward is raised here
Future<void> theMachineDoesNotSayTheForwardIsRaisedHere(WidgetTester tester, String name) async {
  // Which kind a machine is decides what happens when it stops answering and when the window
  // closes, so its page says it rather than leaving it to be inferred.
  expect(await howItIsReached(tester, name), isNot(contains('forward raised here')));
}
