import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/vault.dart';
import 'package:porelo_frontend/src/ui/credentials_blocks.dart';

import 'world.dart';

/// Finds the current machine's observations so a daemon fixture refreshes the model its page uses.
Future<Vault> vaultOfCurrentMachine(WidgetTester tester) async {
  final machine = World.machines.current;
  Vault? shown() {
    if (World.shell.place.machine != null && World.shell.place.machine != machine) return null;
    return tester.widgetList<CredentialsBlocks>(find.byType(CredentialsBlocks)).firstOrNull?.part.vault;
  }

  final visible = shown();
  if (visible != null) return visible;
  final place = World.shell.place;
  final project = World.shell.itemProject;
  World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.credentials));
  await World.settle(tester);
  final vault = shown();
  expect(vault, isNotNull, reason: '${machine.name} must expose its own vault observations');
  if (place.machine != null && project != null) {
    World.shell.openProject(place.machine!, project);
  } else {
    World.shell.choosePlace(place);
  }
  await World.settle(tester);
  return vault!;
}
