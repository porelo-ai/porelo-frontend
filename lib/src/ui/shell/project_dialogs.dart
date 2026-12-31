import 'package:material_ui/material_ui.dart';

import '../../app/fleet_model.dart';
import '../../app/machines.dart';
import '../default_view.dart';
import '../repositories_view.dart';

/// The repositories [machine] holds in `default`, to look at and to take out; says so where it is not watched yet.
Future<void> showTheDefaultOf(
  BuildContext context, {
  required Machine machine,
  required FleetModel? fleet,
  required void Function(Machine machine) notWatchedYet,
}) async => fleet == null
    ? notWatchedYet(machine)
    : await showTheDefault(context, machine: fleet.backend, machineName: machine.name, called: fleet.shownOf);

/// Lets the person pick a repository their accounts on [machine] reach, and answers its https address.
Future<String?> pickAnAddressAtAForge(
  BuildContext context, {
  required Machine machine,
  required FleetModel? fleet,
}) async => (await pickARepository(
  context,
  machine: fleet?.reachability == Reachability.connected ? fleet?.backend : null,
  machineName: machine.name,
))?.https;
