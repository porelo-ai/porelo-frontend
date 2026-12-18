import 'package:flutter/material.dart';

import '../../app/conversation.dart';
import '../../app/fleet_model.dart';
import '../../app/fleet_backend.dart';
import '../../app/forge.dart';
import '../../app/forge_connection.dart';
import '../../app/homeserver_forwards.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/room_setup.dart';
import '../../app/settings.dart';
import '../../app/start_work.dart';
import '../../app/tunnel.dart';
import '../default_view.dart';
import '../messages_view.dart';
import '../repositories_view.dart';

/// The repositories the machine acted on works on in the Default project, in `default`: a repository named, or one
/// worked on before, and work started on it through [onStartWork]; a project its first start names is started on
/// that machine through [startProject], whichever is selected by then; [onStartOnSeveral] starts on several of the
/// person's forges' at once. Says so where the machine is not watched yet.
Future<void> askTheDefaultProject(
  BuildContext context, {
  required Machines machines,
  required FleetModel? fleet,
  required void Function(Machine machine) notWatchedYet,
  required ForgeConnection forges,
  required List<String> Function(ForgeEntry entry) usedBy,
  required Future<void> Function(String project, {List<String> notes, CheckoutHere? checkout}) startProject,
  Future<void> Function(String repository, CheckoutHere? checkout)? onStartWork,
  Future<void> Function()? onStartOnSeveral,
}) async {
  // The machine that was asked: a project its first start names is that machine's, whichever is selected by then.
  final asked = machines.current;
  if (fleet == null) return notWatchedYet(asked);
  return showTheDefault(
    context,
    machine: fleet.backend,
    machineName: machines.current.name,
    pickAtAForge: () async {
      ({ForgeRepository repository, Forge forge})? picked;
      await showRepositories(
        context,
        forges,
        machine: fleet.backend,
        machineName: machines.current.name,
        usedBy: usedBy,
        onPick: (repository, forge) => picked = (repository: repository, forge: forge),
      );
      return picked;
    },
    onStartWork: onStartWork,
    onStartOnSeveral: onStartOnSeveral,
    thisComputer: asked.isThisComputer,
    onStartProject: (project, notes, checkout) async {
      if (machines.current != asked) machines.select(asked);
      await startProject(project, notes: notes, checkout: checkout);
    },
  );
}

/// [of]'s conversation, or the selected project's: where it is, whether it can carry messages, and joining it.
/// [currentFleet] is asked again after each wait, since another machine chosen meanwhile is another page.
Future<void> showTheMessagesOf(
  BuildContext context, {
  required FleetModel? Function() currentFleet,
  required Machines machines,
  required Organization? organization,
  required HomeserverForwards forwards,
  required Settings settings,
  required void Function() notWatchedYet,
  ProjectOnScreen? of,
}) async {
  final fleet = currentFleet();
  if (fleet == null) return notWatchedYet();
  final asked = of ?? fleet.selectedProject;
  if (asked == null) return;
  var project = asked;
  // A carried project's room is set up first, which takes the project here; it opens once it can carry messages.
  if (project.project.carried && project.project.messages?.ready == false) {
    final machine = fleet.backend;
    final said = machine is SetsUpRooms
        ? await setUpRoom(machine as SetsUpRooms, project.name)
        : const RoomSetUp(ready: false, words: "This machine's Porelo cannot set up a room before the first task.");
    // Another machine chosen meanwhile is another page: this room is not opened over it.
    if (!context.mounted || currentFleet() != fleet) return;
    if (!said.ready) return fleet.say(said.words);
    await fleet.refresh(quietly: true);
    if (!context.mounted || currentFleet() != fleet) return;
    final name = project.name;
    final again = fleet.projects.where((each) => each.name == name).firstOrNull;
    if (again == null) return fleet.say("$name's room is set up, but the project is no longer listed here.");
    project = again;
  }
  if (!context.mounted) return;
  await showProjectMessages(
    context,
    backend: fleet.backend,
    machine: machines.current,
    project: project.project,
    forwards: forwards,
    settings: settings,
    // The organization's project admits only its own logins to its room, as the machine refuses any other.
    admission: () => roomAdmission(
      project.name,
      machine: machines.current,
      organizationRead: organization == null || organization.noOrganization || organization.view != null,
      view: organization?.view,
      problem: organization?.problem,
    ),
    admissionChanges: organization,
    // A host's homeserver is this computer's forward to it: Element goes there only while the connection is up.
    hostReached: switch (machines.current) {
      final host when host.hostCard != null => () => machines.tunnels.of(host)?.state == TunnelState.up,
      _ => null,
    },
    hostChanges: machines.tunnels,
  );
}
