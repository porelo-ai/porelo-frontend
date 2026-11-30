import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:porelo_planning/porelo_planning.dart'
    show
        PlanningAgent,
        PlanningAgentList,
        PlanningAgents,
        PlanningBoard,
        PlanningClient,
        PlanningForgeAccess,
        PlanningHost,
        PlanningModel,
        PlanningPlace,
        PlanningRefusal,
        PlanningSource,
        PlanningTaskChanges,
        PlanningTaskOrder,
        PlanningTaskStarted,
        PlanningUnsupported,
        PlanningVaultUnlock;

import '../app/fleet_backend.dart';
import '../app/embedded_planning.dart';
import '../app/window_task_starts.dart';
import '../app/window_task_reports.dart';
import '../client/models.dart' show Agent;
import '../client/porelo_client.dart' show FeatureNotSupported;

import '../app/links.dart' as links;
import '../app/machines.dart';
import '../app/organization_source.dart' show OrganizationRefused;
import '../app/planner.dart';
import '../app/shell_model.dart';
import '../app/window_log.dart';
import '../wire/varlink_exception.dart';
import 'organization_access_dialogs.dart' show isThisComputersVaultOpen, planningForgeHost, prepareForgeForPlanning;
import 'start_work_view.dart' show StartAgentChoice;
import '../wire/limit_factors.dart';

export '../app/embedded_planning.dart';
export '../app/window_task_starts.dart';

/// What the planning place says where the window was given no planning: planning is the planner's, not the window's.
const planningNotReached = 'Planning comes from porelo-planner, which this window does not reach yet.';

/// The window's planning: this computer's planner, found or started once, its board read through the planner's own
/// client, its tasks started on the watched machines.
///
/// Its reports look at the kept offers whenever a machine or the planner changes, so an end that came while the window
/// was closed is reported once both answer.
EmbeddedPlanning plannerPlanning(LocalPlanner planner, Machines machines) {
  final starts = WindowTaskStarts.of(machines, planner);
  final reports = WindowTaskReports.of(machines, planner, starts, runtimeDirectory: planner.runtimeDirectory);
  planner.reports = reports.report;
  machines.addListener(reports.sweep);
  planner.addListener(reports.sweep);
  return EmbeddedPlanning(
    planner,
    startTask: starts.pressed,
    startOffered: starts.call,
    startedOn: starts.startedOn,
    reports: reports,
    starts: starts,
  );
}

/// The watched machine that [client] names as the provider of [source], if one still is.
///
/// A provider is named as the machine it stands for, so the window finds the tasks of a run where the machine keeps
/// them. A provider named as no machine, as the planner on the path is, has its tasks where the window starts them:
/// on the machine that carries [project], by default the client's chosen one; where neither is known, as when the
/// planning screen chose its board's project itself, a project the provider lists.
Machine? planningMachineOf(Machines machines, PlanningClient client, PlanningSource source, {String? project}) {
  final provider = client.providers.where((provider) => identical(provider.source, source)).firstOrNull;
  if (provider == null) return null;
  final named = machines.all.where((machine) => machine.name == provider.name).firstOrNull;
  if (named != null) return named;
  final carried = switch (project ?? client.chosenProject) {
    final known? => {known},
    null => provider.projects.toSet(),
  };
  if (carried.isEmpty) return null;
  return plannedTaskMachine(
    machines.all,
    (machines.all.isEmpty || machines.watching(machines.current) == null ? null : machines.current),
    (machine) => machines.watching(machine)?.listedProjects.any((each) => carried.contains(each.name)) ?? false,
  );
}

/// Puts the person's token for a forge's https origin into this computer's vault, throwing [OrganizationRefused] with
/// why where it does not; as [prepareForgeForPlanning] does.
typedef HandOnForgeToken = Future<void> Function(String origin);

/// Opens this computer's Porelo-Vault by the window's own unlock, throwing where the window can no longer ask.
typedef UnlockThisComputersVault = Future<void> Function();

/// The planning screen's place as this window's own place, kept in the window's history.
class ShellPlanningHost implements PlanningHost, PlanningForgeAccess, PlanningVaultUnlock {
  /// Follows [shell], opens Needs you through [needsYou], hands a forge token on for this computer's planner
  /// through [handOn], and opens this computer's vault for it through [unlock], each where given; [vaultOpen] says
  /// whether the vault stands open after an unlock.
  ShellPlanningHost(
    this.shell, {
    required this.needsYou,
    this.handOn,
    this.unlock,
    this.vaultOpen = isThisComputersVaultOpen,
  });

  /// How this computer's vault is opened for its planner; none where this window opens none this way.
  final UnlockThisComputersVault? unlock;

  /// Whether this computer's vault stands open now: only an answer that says so is true.
  final Future<bool> Function() vaultOpen;

  (String, Future<bool>)? _unlocking;

  /// Opens the vault only for this computer's planner, whose vault is the only one this way reaches; one unlock at a
  /// time, so a second ask while the first still waits on the person opens nothing more. True only where the vault
  /// stands open after it, as this computer's Porelo answers: never from the terminal's end alone.
  @override
  Future<bool> unlockVault({required String provider}) {
    if (_unlocking case (final key, final running)) return key == provider ? running : Future.value(false);
    final unlocking = _unlockOnce(provider);
    _unlocking = (provider, unlocking);
    return unlocking.whenComplete(() => _unlocking = null);
  }

  Future<bool> _unlockOnce(String provider) async {
    final unlock = this.unlock;
    if (provider != LocalPlanner.name || unlock == null) {
      windowLog.warn(
        'A planner said its vault is locked for a planning provider whose vault this window does not open, so none '
        'was opened.',
      );
      return false;
    }
    try {
      await unlock();
    } on Object catch (error) {
      windowLog.warn('This computer\'s vault was not opened for porelo-planner: $error');
      return false;
    }
    return vaultOpen();
  }

  /// The window's navigation.
  final ShellModel shell;

  /// Opens Needs you.
  final VoidCallback needsYou;

  /// How a forge token reaches this computer's vault; none where this window hands none on.
  final HandOnForgeToken? handOn;

  ((String, String), Future<bool>)? _handingOn;

  /// Hands the person's token on only for this computer's planner, whose vault is the only one this way reaches; one
  /// at a time, so a second ask while the first still waits on the person opens nothing more.
  @override
  Future<bool> handOnForgeToken({required String provider, required String address}) {
    if (_handingOn case (final key, final running)) {
      // The same ask shares the run's answer; any other is not what that run hands on.
      return key == (provider, address) ? running : Future.value(false);
    }
    final handing = _handOnOnce(provider, address);
    _handingOn = ((provider, address), handing);
    return handing.whenComplete(() => _handingOn = null);
  }

  Future<bool> _handOnOnce(String provider, String address) async {
    final handOn = this.handOn;
    if (provider != LocalPlanner.name || handOn == null) {
      windowLog.warn(
        'A planner asked for a forge token for a planning provider this window hands none to this way, so none was '
        'handed on.',
      );
      return false;
    }
    final String host;
    try {
      host = planningForgeHost(address);
    } on OrganizationRefused catch (refused) {
      windowLog.warn('No forge token was handed on for porelo-planner: ${refused.words}');
      return false;
    }
    try {
      await handOn('https://$host');
      return true;
    } on OrganizationRefused catch (refused) {
      windowLog.warn('No token for $host was handed on for porelo-planner: ${refused.words}');
      return false;
    } on Exception {
      windowLog.warn('No token for $host was handed on for porelo-planner: the hand-on could not be confirmed.');
      return false;
    }
  }

  @override
  void addListener(VoidCallback listener) => shell.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => shell.removeListener(listener);

  @override
  PlanningPlace get place => PlanningPlace(
    project: shell.place.project,
    source: shell.place.planningSource,
    story: shell.place.story,
    issue: shell.place.issue,
    view: shell.place.planningView,
    filter: shell.place.planningFilter,
  );

  @override
  void go(PlanningPlace place) => shell.choosePlace(
    ShellPlace(
      Section.planning,
      project: place.project,
      planningSource: place.source,
      story: place.story,
      issue: place.issue,
      planningView: place.view,
      planningFilter: place.filter,
    ),
  );

  @override
  Future<void> openLink(Uri address) => links.openLink(address);

  @override
  void openNeedsYou() => needsYou();
}

/// What the planning screen shows of a run, answered by the window's own task list.
class WindowTaskChanges implements PlanningTaskChanges {
  /// Takes the window's answers.
  const WindowTaskChanges({required this.whyNot, required this.opening, required this.onStarted, required this.onStop});

  /// Why a task cannot be opened now.
  final String? Function(PlanningBoard, String) whyNot;

  /// Opens a task.
  final void Function(PlanningBoard, String) opening;

  /// Shows the tasks a start confirmed, in the order they were started.
  final Future<void> Function(
    PlanningSource source,
    String project,
    String story,
    List<(PlanningTaskOrder, PlanningTaskStarted)> tasks,
  )
  onStarted;

  /// Stops the tasks of a stopped run, reporting the end of each one stopped.
  final Future<void> Function(PlanningSource source, String project, String story, List<PlanningTaskStarted> tasks)
  onStop;

  @override
  String? unavailable(PlanningBoard board, String task) => whyNot(board, task);

  @override
  void open(PlanningBoard board, String task) => opening(board, task);

  @override
  Future<void> started(
    PlanningSource source,
    String project,
    String story,
    List<(PlanningTaskOrder, PlanningTaskStarted)> tasks,
  ) => onStarted(source, project, story, tasks);

  @override
  Future<void> stop(PlanningSource source, String project, String story, List<PlanningTaskStarted> tasks) =>
      onStop(source, project, story, tasks);
}

/// The agents the machine of a provider offers a start, shown as the window's start shows them.
class MachinePlanningAgents implements PlanningAgents {
  /// Finds each provider's machine among [machines] by the name [client] gives it, or by the [project] the person
  /// plans.
  const MachinePlanningAgents(
    this.machines,
    this.client, {
    this.project = _noProject,
    this.modelsWait = const Duration(seconds: 10),
  });

  static String? _noProject() => null;

  /// How long the agent list waits on an agent's models before it offers that agent with its model to be typed, so
  /// one slow machine or provider never holds Start work's agents back.
  final Duration modelsWait;

  /// The project the person plans, whose machine a planner named as no machine starts on.
  final String? Function() project;

  /// The watched machines.
  final Machines machines;

  /// The providers of planning, each named as its machine.
  final PlanningClient client;

  @override
  Future<PlanningAgentList> on(PlanningSource source) async {
    final machine = planningMachineOf(machines, client, source, project: project());
    if (machine == null) {
      final followed = client.providers.any((provider) => identical(provider.source, source));
      throw StateError(switch ((followed, project() ?? client.chosenProject)) {
        (false, _) => 'This window no longer follows ${source.label}.',
        (true, null) => 'This window does not know which project ${source.label} starts on.',
        (true, final project?) => 'This window no longer knows the machine that carries $project.',
      });
    }
    try {
      final backend = machines.watching(machine)?.backend;
      if (backend == null) throw StateError('${machine.name} is not answering yet: it is being opened.');
      final listed = await backend.agentsOn();
      final models = await Future.wait([
        for (final agent in listed.agents)
          _modelsOf(backend, agent, machine.name, serviceWait(modelsWait, machine: machine.name)),
      ]);
      return PlanningAgentList([
        for (final (index, agent) in listed.agents.indexed)
          PlanningAgent(
            agent.name,
            choice: StartAgentChoice(agent: agent),
            unready: agent.found == 'NOT_SIGNED_IN'
                ? '${agent.label.isEmpty ? agent.name : agent.label} is not signed in on ${machine.name}; its row under '
                      'Agents on that machine signs it in.'
                : null,
            models: models[index].models,
            modelsWhy: models[index].why,
            efforts: agent.efforts,
          ),
      ], listed.failures);
    } on VarlinkException catch (error) {
      // In the planning screen's words, so a refusal reads there as every other refusal does.
      throw PlanningRefusal(error.simpleName, error.parameters, error.toString(), error.isMethodNotFound);
    } on FeatureNotSupported catch (error) {
      throw PlanningUnsupported(error.toString());
    }
  }
}

/// The models [agent]'s provider offers on [backend]'s machine, to choose from; none where no provider was found for
/// it or the machine cannot list them, and the person types the model.
/// A machine that cannot list them, a provider that refuses or does not answer within [wait], is said with why, under
/// the model field and in the window's log.
Future<({List<PlanningModel> models, String? why})> _modelsOf(
  FleetBackend backend,
  Agent agent,
  String machine,
  Duration wait,
) async {
  if (agent.foundProvider.isEmpty) return (models: const <PlanningModel>[], why: null);
  try {
    final offered = await backend.modelsOn(agent.foundProvider, agent: agent.name).timeout(wait);
    return (models: [for (final model in offered.models) PlanningModel(model.id, label: model.label)], why: null);
  } on FeatureNotSupported {
    // An older machine lists no models: the model is typed, as before.
    return (models: const <PlanningModel>[], why: null);
  } on Object catch (error) {
    final reason = switch (error) {
      TimeoutException() => 'it did not answer within ${wait.inSeconds} s',
      VarlinkException(:final parameters) when parameters['reason'] is String && parameters['reason'] != '' =>
        parameters['reason'] as String,
      _ => '$error',
    };
    windowLog.warn(
      'Planning: the models of ${agent.name} on $machine could not be listed, so its model is typed: $reason',
      machine: machine,
    );
    final name = agent.label.isEmpty ? agent.name : agent.label;
    return (
      models: const <PlanningModel>[],
      why: 'The models of $name could not be listed on $machine: $reason. Type the model.',
    );
  }
}
