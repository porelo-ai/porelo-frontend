import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: I remove {'elsewhere'} from the list of machines
Future<void> iRemoveFromTheListOfMachines(WidgetTester tester, String machine) async {
  await toTheMachinesPage(tester, machine);
  await World.tapInView(tester, 'machine.forget');
  await tester.tap(find.byKey(const Key('forget-it')));
  await World.settle(tester);
}
