import 'package:flutter/material.dart';

import '../../app/fleet_model.dart';
import '../../app/forge_connection.dart';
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
    : await showTheDefault(context, machine: fleet.backend, machineName: machine.name);

/// Lets the person pick a repository at a forge set up in this window, for [machine], and answers its https address.
Future<String?> pickAnAddressAtAForge(
  BuildContext context, {
  required Machine machine,
  required FleetModel? fleet,
  required ForgeConnection forges,
  required List<String> Function(ForgeEntry entry) usedBy,
}) async {
  String? picked;
  await showRepositories(
    context,
    forges,
    machine: fleet?.backend,
    machineName: machine.name,
    usedBy: usedBy,
    onPick: (repository, _) => picked = repository.httpsUrl,
  );
  return picked;
}
