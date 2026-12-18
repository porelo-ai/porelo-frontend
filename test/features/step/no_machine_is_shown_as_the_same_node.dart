import 'package:flutter_test/flutter_test.dart';

import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: no machine is shown as the same node
Future<void> noMachineIsShownAsTheSameNode(WidgetTester tester) async {
  for (final machine in World.machines.all) {
    expect(await howItIsReached(tester, machine.name), isNot(contains('the same node as')), reason: machine.name);
  }
}
