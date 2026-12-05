import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'backups.dart';
import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'forge_connection.dart';
import 'machine_binding.dart';
import 'machines.dart';
import 'operations.dart';
import 'organization_source.dart';
import 'project_deletion.dart';
import 'project_forge.dart';

/// What a person does to the selected project of the machine acted on, or to its work, from a menu or a page: taking
/// Porelo off a machine, clearing and removing a project, asking its upstream, building its environment, giving work
/// a name, opening it at its forge. Each act finds the machine watched first and says so where it is not.
class ProjectActs {
  /// Constructor taking the machines watched, what removing and backing up a project uses, the operations a build
  /// runs as, the machine being acted on, how a machine not watched yet is said, whether the window is still open, the
  /// organization read here, the forges set up here, and how the building blocks and the frame are told.
  ProjectActs({
    required this.machines,
    required this.deleting,
    required this.backups,
    required this.operations,
    required this.fleet,
    required this.notWatchedYet,
    required this.open,
    required this.organization,
    required this.forges,
    required this.blocksForget,
    required this.openOperation,
    required this.goToMachines,
  });

  /// The machines watched.
  final Machines machines;

  /// What removing a project would take, and its removal.
  final ProjectDeletion deleting;

  /// What has been backed up, and the upstream's state.
  final Backups backups;

  /// The operations a build is shown as.
  final Operations operations;

  /// What is on the machine being acted on, null while it is not watched yet.
  final FleetModel? Function() fleet;

  /// Says a machine (the selected one where none is named) is not watched yet, so nothing was done on it.
  final void Function([Machine? machine]) notWatchedYet;

  /// Whether the window is still open.
  final bool Function() open;

  /// The organization this computer reads, or null where it reads none.
  final Organization? Function() organization;

  /// The forges set up here.
  final ForgeConnection Function() forges;

  /// Tells the building blocks that a project on a machine is gone, and says what each answers.
  final Future<void> Function(Machine machine, String project) blocksForget;

  /// Opens the operation with this id over the frame.
  final void Function(String id) openOperation;

  /// Goes to the list of machines.
  final void Function() goToMachines;

  /// Takes Porelo off [machine], through [openDialog] given the project its host card names, and goes to the list of
  /// machines once it is no longer on it.
  Future<void> takeDown(Machine machine, {required Future<void> Function(String project) openDialog}) async {
    await openDialog(machine.hostProject);
    if (open() && !machines.all.contains(machine)) goToMachines();
  }

  /// Clears the selected project from the machine, and the machine's keys for it at the forge, in the dialog
  /// [openClearing] opens for the project.
  Future<void> clearTheProject({required Future<void> Function(FleetModel fleet, String project) openClearing}) async {
    final fleet = this.fleet();
    if (fleet == null) return notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null) return;
    await openClearing(fleet, project.name);
    unawaited(fleet.refresh(quietly: true));
  }

  /// Asks what removing what Porelo built for [project] would take, then offers to do it in the dialog [openDialog]
  /// opens.
  ///
  /// **Nothing is removed by opening this.** The preview is a call with `dryRun`.
  Future<void> previewProjectRemoval(
    FleetModel fleet,
    String project, {
    required Future<void> Function(ProjectDeletion deleting, Future<void> Function({required bool force}) onRemove)
    openDialog,
  }) async {
    deleting.letItBe();
    unawaited(deleting.consider(fleet.backend, project));
    await openDialog(deleting, ({required force}) => remove(fleet, force: force));
    deleting.letItBe();
  }

  /// Removes it, and refreshes the list so what is on screen is what is there.
  Future<void> remove(FleetModel fleet, {required bool force}) async {
    // Found before the removal: the machine may be watched by another fleet once it is done.
    final on = machines.all.where((each) => machines.watching(each) == fleet).firstOrNull;
    await deleting.remove(fleet.backend, force: force);
    final said = deleting.words;
    if (said.isNotEmpty) fleet.say(said);
    if (deleting.removed) {
      final project = deleting.project;
      organization()?.readAnswersAgain();
      await fleet.refresh();
      if (project != null && on != null) await blocksForget(on, project);
    }
  }

  /// Asks the upstream how far behind the selected project is, now. [repository] is one of the project's; without
  /// one, the project's own.
  Future<void> syncTheUpstream({String? repository}) async {
    final fleet = this.fleet();
    if (fleet == null) return notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null) return;
    final said = await backups.syncFor(
      fleet.backend,
      project.name,
      repository: repository,
      joinedHost: machines.current.hostCard != null,
    );
    // Refreshed first: a refresh announces itself, and the answer should be said last.
    await fleet.refresh();
    if (said.isNotEmpty) fleet.say(said);
  }

  /// Builds the selected project's environment without starting anything, at the depth [askDepth] has somebody
  /// choose, named by what it is called to the machine; null where nobody did.
  Future<void> prepareTheProject({required Future<String?> Function(String project) askDepth}) async {
    final fleet = this.fleet();
    if (fleet == null) return notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null || !project.canBeActedOn) return;
    final depth = await askDepth(project.name);
    if (depth == null || !open()) return;

    final operation = operations.run(
      title: 'Build the environment for ${project.name}',
      machine: machines.current.name,
      output: fleet.backend.buildEnvironment(project.project.name, rebuild: depth),
    );
    openOperation(operation.id);
    // A built image changes `preparedState`, which the project card draws.
    await fleet.refresh();
  }

  /// Gives a piece of work something to read by, asked in the dialog [askCaption] opens, or takes it away. Nothing
  /// about its identity moves.
  Future<void> nameTheWork(Task task, {required Future<String?> Function(Task task) askCaption}) async {
    final fleet = this.fleet();
    if (fleet == null) return notWatchedYet();
    final caption = await askCaption(task);
    if (caption == null || !open()) return;
    final answer = await fleet.backend.labelTask(task.name, label: caption);
    if (!open()) return;
    fleet.say(answer.words);
    await fleet.refresh();
  }

  /// The selected project at its forge and on this machine: changes waiting here, shown through [show].
  Future<void> openItsForge({required Future<void> Function(MachineBinding binding) show}) async {
    final fleet = this.fleet();
    if (fleet == null) return notWatchedYet();
    await ProjectForge(
      forges(),
    ).open(fleet, organization: organization(), machineName: () => machines.current.name, stillThere: open, show: show);
  }
}
