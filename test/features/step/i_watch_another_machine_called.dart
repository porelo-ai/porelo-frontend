import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../support/world.dart';
import 'i_add_another_machine_called.dart';

/// Watched beside the machine worked on: adding one opens its page, and the person goes back to where they were.
///
/// Usage: I watch another machine called {'elsewhere'}
Future<void> iWatchAnotherMachineCalled(WidgetTester tester, String name) async {
  final before = World.machines.current;
  final section = World.shell.section;
  await iAddAnotherMachineCalled(tester, name);
  World.machines.select(before);
  section == Section.machine ? World.shell.openMachine(before) : World.shell.goTo(section);
  await World.settle(tester);
}
