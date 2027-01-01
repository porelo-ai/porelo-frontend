import 'fleet_model.dart';
import 'machines.dart';
import 'merge_by_git.dart';
import 'organization_source.dart';
import 'repository_names.dart' show hostOf;
import 'waiting_changes.dart';

/// Why a project at [known] has no repository whose waiting changes could be taken, or null where it has one.
String? whyNoWaitingChanges(KnownAddress known) => switch (known) {
  KnownAddress(:final problem?) => 'its address could not be read: $problem',
  KnownAddress(address: null || '') => 'it has no address yet',
  KnownAddress(:final address?) when hostOf(address) == null => 'its repository is not on a forge',
  _ => null,
};

/// The changes waiting on the machine [on], watched by [fleet], for the repository at [address], signed by the Porelo of
/// this computer as [machines] watches it: those of [project], or of the project whose own repository it is.
WaitingChanges waitingChangesOn(
  Machines machines,
  Machine on,
  FleetModel fleet, {
  required String address,
  String? project,
}) => WaitingChanges(
  waiting: fleet.backend,
  machineName: on.name,
  reach: gitReachOf(on),
  here: () => signsHere(machines),
  address: address,
  project: project,
  fleet: fleet,
);

/// Opens the changes waiting on the machine [on], watched by [fleet], for the project selected there, its address read
/// from [organization]: what stands in the way is said on the machine, else [show] is given them. Nothing is shown once
/// [stillThere] says the window went.
Future<void> openWaitingChanges(
  Machines machines,
  Machine on,
  FleetModel fleet, {
  required Organization? organization,
  required bool Function() stillThere,
  required Future<void> Function(WaitingChanges changes) show,
}) async {
  final name = fleet.selectedProject?.name;
  if (name == null || organization == null) return;
  final known = await organization.readAddress(name);
  if (!stillThere()) return;
  if (whyNoWaitingChanges(known) case final why?) {
    fleet.say('$name: $why.');
    return;
  }
  await show(waitingChangesOn(machines, on, fleet, address: known.address!, project: name));
}
