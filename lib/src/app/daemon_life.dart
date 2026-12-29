import 'dart:async';

import 'package:porelo_frontend/client.dart';

import '../wire/limit_factors.dart';
import 'commands/command.dart';
import 'fleet_model.dart';
import 'machine_tools.dart';
import 'machines.dart';
import 'operations.dart';
import 'shell_model.dart';
import 'tunnel.dart';

/// Where the finder takes a command it found.
sealed class FinderLanding {
  const FinderLanding();
}

/// The command runs at once: it has no single place on screen.
class FinderRuns extends FinderLanding {
  /// Constructor of the landing that runs the command.
  const FinderRuns();
}

/// The command is shown on [place], unfolded where [unfold] says.
class FinderReveals extends FinderLanding {
  /// Constructor taking the place and whether its row is unfolded.
  const FinderReveals(this.place, {this.unfold = false});

  /// Where the command lives.
  final ShellPlace place;

  /// Whether the row of the place is unfolded first.
  final bool unfold;
}

/// The command is shown by going to [section], where the shell finds it.
class FinderShows extends FinderLanding {
  /// Constructor taking the section.
  const FinderShows(this.section);

  /// The section the command lives in.
  final Section section;
}

/// Where a command [chosen] in the finder lives: run at once where it has no single place, else the place it is shown
/// at. [machine] is the one whose place is shown, [organization] the name of the organization this computer reads
/// (null where it reads none yet) and [preparing] the servers in preparation, named as their commands group them.
FinderLanding landFound(
  Command chosen, {
  required Machine machine,
  required String? organization,
  required List<({String name, String project})> preparing,
}) {
  final home = chosen.home;
  if (home == Home.none || home == Home.appBar || home == Home.openedView) return const FinderRuns();
  if ({Home.machineTitle, Home.machineMenu, Home.machineHold, Home.statusLine}.contains(home)) {
    return FinderReveals(ShellPlace(Section.machine, machine: machine));
  }
  if (home == Home.machineProjects) {
    return FinderReveals(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
  }
  if (home == Home.machineVault) {
    return FinderReveals(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.credentials));
  }
  if (home == Home.organizationRow && organization != null) {
    return FinderReveals(ShellPlace(Section.organization, organization: organization), unfold: true);
  }
  if (home == Home.machineRow) {
    final run = preparing
        .where((run) => chosen.group == run.name || chosen.group == '${run.project} server')
        .firstOrNull;
    if (run != null) {
      return FinderReveals(
        ShellPlace(
          Section.machine,
          machine: Machine(name: run.name, socketPath: ''),
        ),
      );
    }
    return FinderReveals(ShellPlace(Section.machine, machine: machine));
  }
  if (home == Home.organizationRow) return const FinderReveals(ShellPlace(Section.organizations));
  // Where it lives: a piece of work's tile is under Work, a project's menu on its page, setting one up on Projects,
  // and the rest on the machine's page.
  return FinderShows(switch (home) {
    Home.tileMenu => Section.work,
    Home.projectMenu || Home.repositoryRow || Home.startTile => Section.project,
    Home.attentionRow => Section.attention,
    Home.machineRow => Section.machines,
    Home.forgeRow => Section.forges,
    Home.organizationRow => Section.organization,
    Home.projectRow => Section.projects,
    _ => Section.machine,
  });
}

/// The life of a machine's daemon and of the machines watched: adding one, starting and stopping its daemon, and
/// taking a piece of work down to start it again. What is asked of the person is given by the caller.
class DaemonLife {
  /// Constructor taking the machines watched and the record of operations.
  DaemonLife({required this.machines, required this.operations});

  /// The machines watched.
  final Machines machines;

  /// Where what is run is kept, as it runs.
  final Operations operations;

  /// Where a start's dialog and operation say the daemon starts: this computer, or the machine's host.
  static String whereToStart(Machine machine) => machine.isThisComputer
      ? 'this computer'
      : machine.isLima
      ? machine.vm
      : machine.host;

  /// A start asked for in the dialog, recorded as one from the menu is. The dialog shows what came back; the record
  /// is what keeps a failure once the dialog is closed.
  Future<Started> startAskedInTheDialog(Machine machine) async {
    final started = await machines.startPoreloOn(machine);
    operations.run(
      title: 'Start Porelo on ${machine.host}',
      machine: machine.name,
      output: _saidByAStart(machine, started),
    );
    return started;
  }

  Stream<String> _saidByAStart(Machine machine, Started started) async* {
    yield Tunnels.startCommandFor(machine).join(' ');
    yield started.words;
    if (!started.went) throw FailedSaying(started.words);
  }

  /// Adds the machine [ask] gives, once the person named one, starts watching it, and goes there. [ask] is given what
  /// to call where the wizard's last step goes on to the machine's connections. A machine the wizard set up goes on
  /// to its connections, by [showConnections] once [stillHere] says the window is there; any other is checked by
  /// [checkWhenShown] when it is the one shown. A machine this window cannot keep, since the saved list is of another
  /// version, is said so on it by [say].
  Future<void> addAMachine({
    required Future<Machine?> Function(void Function() thenConnections) ask,
    required bool Function() stillHere,
    required void Function(Machine machine) checkWhenShown,
    required void Function(Machine machine) openMachine,
    required Future<void> Function() showConnections,
    required void Function(Machine machine, String words) say,
  }) async {
    var thenConnections = false;
    final machine = await ask(() => thenConnections = true);
    if (machine == null) return;
    await machines.add(machine);
    // A machine the list turned away, as one of a name already there, was not added: nothing is said of keeping it.
    if (machines.notKeptBecause case final why? when machines.all.any((each) => identical(each, machine))) {
      say(machine, '${machine.name} is watched for this run only and not kept. $why');
    }
    // What the machine says about itself, read once it answers and is the one shown: a machine that
    // cannot run a task is said so before the first start.
    // A machine the wizard set up was asked by its own last step, and goes on to its connections.
    if (!thenConnections) checkWhenShown(machine);
    if (!stillHere()) return;
    // One the list has already, under another name, is that entry: a VM or a distribution is one machine.
    final listed = machines.all
        .where(
          (each) =>
              identical(each, machine) ||
              machine.isLima && each.isLima && each.vm == machine.vm ||
              machine.kind == 'wsl' && each.kind == 'wsl' && each.distribution == machine.distribution,
        )
        .firstOrNull;
    if (listed == null) return;
    machines.select(listed);
    openMachine(listed);
    // The wizard's last step: how it connects out, now that its daemon can be asked.
    if (thenConnections) await showConnections();
  }

  /// Checks [machine] the first time it is the one shown and answers, once: of the fleet watching it then, which a
  /// reconnect replaces. [stillHere] says whether the window is there, [afterFrame] runs its callback after the frame
  /// that shows the machine, and [check] is the check itself.
  void checkWhenShown(
    Machine machine, {
    required bool Function() stillHere,
    required void Function(void Function() callback) afterFrame,
    required Future<void> Function(Machine machine) check,
  }) {
    var done = false;
    late final void Function() stop;
    stop = machines.follow(machine, (fleet) {
      if (done || !stillHere()) return;
      if (machines.current != machine || fleet?.reachability != Reachability.connected) return;
      done = true;
      // Called from within the first call too, where [stop] is not set yet.
      scheduleMicrotask(() => stop());
      // After the frame that shows the machine: going there closes what was open for the one before.
      afterFrame(() {
        if (stillHere() && machines.current == machine) unawaited(check(machine));
      });
    });
  }

  /// Asks [machine] what it can run through [tools], and takes the page only where it has something to say: a person
  /// who came to it for a row of work goes on to that row ([goToHealth]). It stays one action away otherwise. A machine
  /// that gives no answer, as one whose daemon is only starting, is asked again after each of [pauses], and has
  /// something to say once the last try got none either; it ends quietly once [stillThere] says that the person or the
  /// machine is gone.
  Future<void> checkFirstTime(
    Machine machine, {
    required MachineTools tools,
    required bool Function() windowHere,
    required bool Function() stillThere,
    required List<Duration> pauses,
    required void Function() goToHealth,
    required void Function(Machine machine) notWatchedYet,
  }) async {
    if (!windowHere() || !listed(machine)) return;
    final readiness = tools.readiness;
    var fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    for (var tried = 0; ; tried++) {
      // A moment without a connection is no answer; the first look is made as it stands.
      if (fleet != null && (tried == 0 || fleet.reachability == Reachability.connected)) {
        final backend = fleet.backend;
        // A machine that offers no check of itself has no health to go to.
        if (!fleet.offers(PoreloFunction.machine)) return;
        await tools.run(() => readiness.look(backend));
        if (!stillThere() || readiness.ready == true) return;
        if (readiness.ready == false) return goToHealth();
      }
      if (tried >= pauses.length) break;
      await Future<void>.delayed(machineWait(pauses[tried], machine: machine.name));
      if (!stillThere()) return;
      // Of the fleet watching it now, which a reconnect replaces.
      fleet = machines.watching(machine);
    }
    // A look that another one took the place of, or that was forgotten, has no problem to show there.
    if (readiness.problem != null) goToHealth();
  }

  /// Whether [machine] is still one of the machines watched.
  bool listed(Machine machine) => machines.all.contains(machine);

  /// Waits for [machine] to answer, half a minute at most, and runs [check] once it does, if [windowHere] says the
  /// window is there and the machine is still listed.
  Future<void> checkOnceItAnswers(
    Machine machine, {
    required bool Function() windowHere,
    required Future<void> Function(Machine machine) check,
  }) async {
    // The start is an operation that connects again when it is done; the check waits for that,
    // and is not run against a daemon that did not come. Of the fleet watching it then, which a reconnect replaces.
    final answering = Completer<void>();
    final stop = machines.follow(machine, (fleet) {
      if (fleet?.reachability == Reachability.connected && !answering.isCompleted) answering.complete();
    });
    try {
      await answering.future.timeout(machineWait(const Duration(seconds: 30), machine: machine.name));
    } on TimeoutException {
      return;
    } finally {
      stop();
    }
    if (windowHere() && listed(machine)) await check(machine);
  }

  /// Offers to start a daemon on [machine], which is not answering, and starts it where [confirm] says yes; answers
  /// whether it was asked to. Nothing where the window is gone ([windowHere] false), the machine is no longer listed or
  /// it cannot be started from here.
  ///
  /// The one thing a silent machine can still be asked. What runs is named before it runs: this
  /// is the interface reaching further into somebody else's machine than forwarding a socket goes,
  /// and it goes no further than a line somebody read and agreed to.
  Future<bool> startTheDaemon(
    Machine machine, {
    required bool Function() windowHere,
    required Future<bool?> Function(Machine machine) confirm,
  }) async {
    if (!windowHere() || !listed(machine)) return false;
    if (!machine.canBeStartedHere) return false;
    final where = whereToStart(machine);
    if (await confirm(machine) != true) return false;
    operations.run(title: 'Start Porelo on $where', machine: machine.name, output: _startingSaid(machine));
    return true;
  }

  /// What the start prints, as an operation: the line, then what came back, then the verdict.
  ///
  /// Erroring the stream is how a failure reaches the session record, and connecting again is the
  /// only thing that can say whether it worked — a line that ran cleanly proves nothing.
  Stream<String> _startingSaid(Machine machine) async* {
    yield Tunnels.startCommandFor(machine).join(' ');
    final started = await machines.startPoreloOn(machine);
    yield started.words;
    if (!started.went) throw FailedSaying(started.words);
    await machines.raiseAgainIfNeeded(machine, asked: true);
    final fleet = machines.watching(machine);
    if (fleet == null) {
      throw FailedSaying('${machine.name} is being opened again, so whether it answers is not known yet.');
    }
    await fleet.connect();
    final answering = fleet.reachability == Reachability.connected;
    yield answering ? 'It answers now.' : 'It still does not answer.';
    if (!answering) throw const FailedSaying('It was started, and still nothing answers.');
  }

  /// Offers to stop the daemon on [machine], which answers, says first what that costs, and stops it where [confirm]
  /// says yes. [notWatchedYet] says where the machine is listed and not watched yet.
  ///
  /// **The cost as this machine gives it**: its tasks run on without their daemon, and what goes is
  /// the watching — every open view of it — and any clearance question raised while nothing is
  /// there to ask it, which runs out unanswered. What runs is named before it runs, as a start's is.
  Future<void> stopTheDaemon(
    Machine machine, {
    required bool Function() windowHere,
    required void Function(Machine machine) notWatchedYet,
    required Future<bool?> Function(Machine machine, {required int running, required int waiting}) confirm,
  }) async {
    if (!windowHere() || !listed(machine)) return;
    if (!machine.needsATunnel) return;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    final running = fleet.tasks.where((task) => task.running).length;
    final waiting = fleet.clearance.count;
    if (await confirm(machine, running: running, waiting: waiting) != true) return;
    operations.run(
      title: 'Stop Porelo on ${machine.isLima ? machine.vm : machine.host}',
      machine: machine.name,
      output: _stoppingSaid(machine),
    );
  }

  /// What the stop prints, as an operation: the line, what came back, then the verdict — which is
  /// the machine no longer answering, not the line's exit code.
  Stream<String> _stoppingSaid(Machine machine) async* {
    yield Tunnels.stopCommandFor(machine).join(' ');
    final stopped = await machines.stopPoreloOn(machine);
    yield stopped.words;
    if (!stopped.went) throw FailedSaying(stopped.words);
    final fleet = machines.watching(machine);
    if (fleet == null) {
      throw FailedSaying('${machine.name} is being opened again, so whether it still answers is not known yet.');
    }
    await fleet.connect();
    final answering = fleet.reachability == Reachability.connected;
    yield answering ? 'It still answers.' : 'It no longer answers. Start it again from its menu.';
    if (answering) throw const FailedSaying('It was stopped, and something still answers.');
  }

  /// Takes [task] on [machine], watched as [fleet], down and starts it again from scratch, once [confirm] says yes and
  /// the way is clear; [windowHere] says whether the window is still there, and [openOperation] shows the start.
  /// **Nothing is started after a refused removal** — that would lose the reason — and nothing is removed, nor asked,
  /// where the machine could not make it again: why is said instead.
  Future<void> recreate(
    Task task, {
    required Machine machine,
    required FleetModel fleet,
    required Future<bool> Function() confirm,
    required bool Function() windowHere,
    required void Function(String operation) openOperation,
  }) async {
    bool lost() {
      final why = fleet.whyNotRecreated(task);
      if (why != null) fleet.say('${task.shown} was not removed: $why.');
      return why != null;
    }

    if (lost()) return;
    final agreed = await confirm();
    // Asked again: the machine may have been exchanged while the person read.
    if (!agreed || !windowHere() || !listed(machine) || lost()) return;
    final clear = await fleet.clearTheWayToRecreate(task.name);
    if (!clear || !windowHere() || !listed(machine)) return;

    final project = fleet.projects
        .where((each) => each.name == task.project)
        .map((each) => each.project.name)
        .firstOrNull;
    final again = fleet.againAs(task);
    final operation = operations.run(
      title: 'Recreate ${task.shown}',
      machine: machine.name,
      startsWork: true,
      // The same name and the same agent, mode, prompt and model: recreating changes the environment.
      output: fleet.backend.startTask(
        task: task.task,
        project: project,
        agent: task.agent.isEmpty ? null : task.agent,
        mode: task.mode.recognized ? task.mode : null,
        prompt: task.prompt.isEmpty ? null : task.prompt,
        model: task.model?.isEmpty ?? true ? null : task.model,
        repository: again.repository,
        noGate: again.noGate,
        readOnly: again.readOnly,
        allRepositories: again.allRepositories,
      ),
    );
    openOperation(operation.id);
  }
}
