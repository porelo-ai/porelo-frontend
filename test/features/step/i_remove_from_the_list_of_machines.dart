import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: I remove {'elsewhere'} from the list of machines
Future<void> iRemoveFromTheListOfMachines(WidgetTester tester, String machine) async {
  await toTheMachinesPage(tester, machine);
  await World.tapInView(tester, 'machine.forget');
  await tester.tap(find.byKey(const Key('forget-it')));
  await World.settle(tester);
}
