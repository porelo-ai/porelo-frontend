import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: it is kept in the file {'/home/me/.ssh/id_work.pub'} on the machine
Future<void> itIsKeptInTheFileOnTheMachine(WidgetTester tester, String path) async {
  // Typed only where the machine cannot list its keys.
  await World.choose(tester, 'connection-way', 'way-machine');
  await tester.enterText(find.byKey(const Key('connection-id')), path);
  await World.settle(tester);
}
