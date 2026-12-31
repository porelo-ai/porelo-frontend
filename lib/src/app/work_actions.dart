import 'dart:async';
import 'dart:io';

import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'hand_in.dart';
import 'machine_actions.dart';
import 'machine_functions.dart';
import 'machines.dart';
import 'run_here.dart';
import 'run_porelo.dart' show poreloClient;
import 'shell_model.dart';
import 'start_work.dart';
import 'task_certifying.dart';
import 'work_held.dart';

/// The use cases a person runs on work from the window, always on the machine acted on: starting work in a project
/// from a machine's page or from what led to it, and certifying a task for another week. Each runs its steps, in their
/// order and under their rules, and asks the window only through what it is given.
class WorkActions {
  /// Constructor taking the machines watched, the window's place and the form work starts from.
  WorkActions({required this.machines, required this.shell, required this.starting});

  /// The machines watched; the one acted on is their current one, read anew at every step.
  final Machines machines;

  /// Where the window is, which a start in a project of its own goes to.
  final ShellModel shell;

  /// The form work starts from, opened on the project.
  final StartWork starting;

  /// What is on the machine acted on while it is watched, as it is at the moment asked.
  FleetModel? get _fleet => machines.watching(machines.current);

  /// The project [name] as [on] lists it, the machine acted on unless another is named.
  Project? _listed(String name, {FleetModel? on}) {
    final fleet = on ?? _fleet;
    return fleet == null ? null : MachineActions.listed(fleet, name);
  }

  /// Takes [name] if [on]'s machine, the one acted on unless another is named, carries it; answers why not, or null.
  Future<String?> _takeIfCarried(String name, {FleetModel? on}) async {
    final fleet = on ?? _fleet;
    return fleet == null ? null : MachineActions.takeIfCarried(fleet, name);
  }

  /// Opens the detail of the task selected on the machine acted on, and asks what it holds and what has been handed
  /// to it, for this one task: that runs git inside the container. [notWatchedYet] says the machine is not watched.
  void openWork({
    required WorkHeld held,
    required HandInRecord handIns,
    required void Function([Machine? machine]) notWatchedYet,
  }) {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final task = fleet.selectedTask;
    if (task == null) return;
    shell.openDetail();
    // Asked when the detail opens, for this one task: it runs git inside the container.
    hasPart(fleet, MachinePart.heldWork)
        ? unawaited(held.look(fleet.backend, task.name, shown: task.shown))
        : held.letItBe();
    hasPart(fleet, MachinePart.handedIn) ? unawaited(handIns.look(fleet.backend, task.name)) : handIns.letItBe();
  }

  /// Starts work in [project] from the page of the machine [host] names: the machine read again first, the project
  /// taken where it carries it, and the start handed to [startWorkIn] once nothing stands against it. [waitWhyNot]
  /// says why nothing starts in a project its machine waits for the token for. Answers why it cannot start, or null.
  Future<String?> startFromTheMachinePage(
    String host,
    String project, {
    required String? Function(Machine machine, String project) waitWhyNot,
    required void Function(String project) startWorkIn,
  }) async {
    final fleet = _fleet;
    if (fleet == null) {
      return '$host is not answering yet, as it is being opened, so work in $project cannot start now.';
    }
    await fleet.refresh(quietly: true);
    if (fleet.reachability != Reachability.connected) {
      return '$host is not answering, so work in $project cannot start from here now.';
    }
    if (_listed(project) == null) {
      return '$host does not list $project yet. It reads the organization every few minutes; an older Porelo '
          'there lists a project only after a first start. On the machine, '
          'porelo task prepare -p $project --dry-run takes it.';
    }
    if (waitWhyNot(machines.current, project) case final waits?) return waits;
    final why = await _takeIfCarried(project);
    if (why != null) return why;
    final cannot = StartWork.whyNot(_listed(project));
    if (cannot != null) return '$project cannot start on $host: $cannot.';
    startWorkIn(project);
    return null;
  }

  /// Starts work in the project called [name] on the machine acted on, once it lists it: taken where it carries it,
  /// the machine asked first only where the project or [repository] is not known yet, the project selected and gone
  /// to unless it is Default, and the form opened on it with [repository] chosen.
  ///
  /// With [namesFirst] the form names the repository on its first step, as a start in Default does.
  ///
  /// [notes] are what a checkout's plugins said, whose dialog has gone: said first, and with any reason it stops.
  /// Where the machine is not watched they are said by [say] and [notWatchedYet] tells; [waitWhyNot] says why
  /// nothing starts in a project its machine waits for the token for. Once the
  /// form opens, [offerWhatTheHostHas] narrows what it offers and [offerToStart] asks. Nothing more once
  /// [stillThere] says the window went.
  Future<void> startWorkIn(
    String name, {
    String? repository,
    List<String> notes = const <String>[],
    bool namesFirst = false,
    required void Function(String words) say,
    required void Function() notWatchedYet,
    required String? Function(Machine machine, String project) waitWhyNot,
    required bool Function() stillThere,
    required Future<void> Function(String project) offerWhatTheHostHas,
    required Future<void> Function() offerToStart,
  }) async {
    final said = notes.join(' ');
    final fleet = _fleet;
    if (fleet == null) {
      if (said.isNotEmpty) say(said);
      return notWatchedYet();
    }
    if (said.isNotEmpty) fleet.say(said);
    String withNotes(String words) => said.isEmpty ? words : '$words $said';
    Project? listed() => _listed(name, on: fleet);
    // Its machine waits for the token: it takes nothing of the project, and would refuse the start.
    if (waitWhyNot(machines.current, name) case final waits?) return fleet.say(withNotes(waits));
    final why = await _takeIfCarried(name, on: fleet);
    if (!stillThere()) return;
    if (why != null) return fleet.say(withNotes(why));
    // Asked of the machine first only when it is not known yet: a round trip before the form opened
    // was a pause a person noticed.
    final known = listed();
    if (known == null || (repository != null && !known.repositories.contains(repository))) {
      await fleet.refresh(quietly: true);
    } else {
      unawaited(fleet.refresh(quietly: true));
    }
    // Default is every machine's, which a machine need not list while it holds no repository.
    final project = listed() ?? (namesFirst ? const Project.named(defaultProject) : null);
    if (!stillThere()) return;
    if (project == null) {
      return fleet.say(
        withNotes('${machines.current.name} does not list $name, so work in it cannot start from here now.'),
      );
    }
    if (!fleet.offers(PoreloFunction.gate)) {
      if (StartWork.whyNotWithoutAGate(project) case final cannot?) {
        return fleet.say(withNotes('${machines.current.name}: $cannot.'));
      }
    }
    // The project the work starts in is the one shown in the tree: a project made from a repository
    // appeared there unselected, and the person looked for it.
    if (name != defaultProject) {
      fleet.selectProject(name);
      shell.goTo(Section.project);
    }
    unawaited(
      starting.open(fleet.backend, project, repository: namesFirst ? repository : null, namesFirst: namesFirst),
    );
    if (repository != null && !namesFirst) starting.chooseRepository(repository);
    // What the form opens on is the window's choice, so leaving it untouched asks about nothing.
    starting.givenByThePerson = false;
    unawaited(offerWhatTheHostHas(project.name));
    await offerToStart();
  }

  /// Certifies [task] for another week by the command line, which asks this computer's agent, on the machine acted on
  /// when asked: never one reached by a tunnel for a task that names no project. The machine is read again quietly
  /// before the answer is said in its status line, whichever machine is selected by then. [notWatchedYet] tells where
  /// it is not watched; nothing more once [stillThere] says the window went.
  Future<void> certifyAgain(
    Task task, {
    required void Function(Machine machine) notWatchedYet,
    required bool Function() stillThere,
  }) async {
    final machine = machines.current;
    // Its machine's, whichever is selected when the command has answered.
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet(machine);
    // The command line of this computer's Lima VM certifies its own tasks, as this computer's does on Linux.
    final elsewhere = machine.needsATunnel && !machine.isHere;
    if (elsewhere && task.project.isEmpty) {
      fleet.say('${task.shown} names no project, so nothing here can certify it on ${machine.name}.');
      return;
    }
    final arguments = certifyAgainArguments(
      task,
      host: switch (machine) {
        _ when !elsewhere => '',
        // Porelo finds the host's pinned key by the card's name, and takes a host only with the login on it.
        Machine(hostCard: final card?) => '${card.login}@${card.name}',
        _ => machine.host,
      },
      project: task.project,
    );
    String said;
    try {
      final ran = await certifyAgainRunner(elsewhere ? poreloClient : 'porelo', arguments);
      final why = '${ran.err}\n${ran.out}'.trim();
      said = ran.code == 0
          ? '${task.shown} is certified for another week.'
          : '${task.shown} was not certified: ${why.isEmpty ? 'porelo ended with ${ran.code}' : why}';
    } on ProcessException {
      said = "Porelo's command line could not be started here, so ${task.shown} was not certified.";
    } on WorkspaceRefused catch (refused) {
      said = refused.words;
    }
    if (!stillThere()) return;
    // Read first, and quietly: a refresh's own line would replace what was said here.
    try {
      await fleet.refresh(quietly: true);
    } on DaemonRefusal {
      // What the machine said of the certificate still stands; the next reading says what it says then.
    } on FeatureNotSupported {
      // The same.
    }
    if (!stillThere()) return;
    fleet.say(said);
  }
}
