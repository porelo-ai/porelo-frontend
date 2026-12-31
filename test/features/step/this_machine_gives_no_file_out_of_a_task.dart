import 'package:flutter_test/flutter_test.dart';

import '../../support/capabilities.dart';
import '../support/world.dart';

/// Usage: this machine gives no file out of a task
Future<void> thisMachineGivesNoFileOutOfATask(WidgetTester tester) async {
  World.backend.offersOnly({...offersEverything.functions}..remove('TakeOut'));
  await World.fleet.connect();
  await World.settle(tester);
}
