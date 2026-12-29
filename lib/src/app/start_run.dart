import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:porelo_frontend/client.dart';

import 'agent_sign_in.dart';
import 'fleet_backend.dart';
import 'machines.dart';
import 'operations.dart';
import 'session.dart';
import 'shell_model.dart';
import 'start_work.dart';
import 'unattended_run.dart';

/// What the start form's press leads to: the run handed to an operation and opened, the session on the work it brought
/// up for somebody who chose to work by hand, the sign-in offered where a start failed for want of one, and the
/// unattended runs kept for their views. The state lives here, across calls, and goes with [dispose].
class StartRun {
  /// Constructor taking the machines watched, the operations, the form, the window's place and the sessions, and the
  /// window's ways to put a sign-in on a machine, to say a machine is not watched yet, to open a session on a task and
  /// show a new terminal of it, to redraw, and whether the window is still open.
  StartRun({
    required this.machines,
    required this.operations,
    required this.starting,
    required this.shell,
    required this.sessions,
    required this.signInOn,
    required this.notWatchedYet,
    required this.showNewTerminal,
    required this.openSession,
    required this.refusedLate,
    required this.changed,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// The operations, which a start is one of.
  final Operations operations;

  /// The start form.
  final StartWork starting;

  /// Where the window is, which a start's view is opened on.
  final ShellModel shell;

  /// The sessions, of which one is open at a time.
  final Sessions sessions;

  /// Puts a sign-in on a machine, with its terminal there.
  final SigningIn Function(SigningIn signIn, Machine machine) signInOn;

  /// Says [Machine] is not watched yet, so nothing is done on it.
  final void Function(Machine machine) notWatchedYet;

  /// Shows the new terminal of [Task] on the machine named, before the session open now is left.
  final void Function(String machine, Task task) showNewTerminal;

  /// Opens a session on [Task], on [Machine].
  final void Function(Task task, Machine machine) openSession;

  /// Told once a start was refused for its repositories or its checkout, so that its form can open again.
  final void Function(String operation) refusedLate;

  /// The starts from the form that failed, by operation, with the machine and what was pressed, whose choices are still
  /// there; and the refusal, where the machine refused the repositories or the checkout once it fetched them, so that
  /// the choices have to be changed first.
  final failedStarts = <String, ({Machine machine, StartPress pressed, Object? refusal})>{};

  /// Whether the start [operation] ran failed for what its choices have to be changed for.
  bool wasRefused(String operation) => failedStarts[operation]?.refusal != null;

  /// Whether the start [operation] ran failed and can be tried again on the same choices: not where they have to be
  /// changed first, not on a machine forgotten since, and not where the machine lists a task of an unattended start's
  /// name, as it does where only the agent's run failed. Until the machine's tasks are read, that is not known.
  bool canTryAgain(String operation) {
    final failed = failedStarts[operation];
    if (failed == null || failed.refusal != null || !machines.all.contains(failed.machine)) return false;
    final run = runs[operation];
    return run == null || (run.fleet?.listRead ?? false) && run.task == null;
  }

  /// Redraws what shows a sign-in offered after a failed start.
  final VoidCallback changed;

  /// Whether the window is still open.
  final bool Function() open;

  /// The unattended runs, by operation: each follows its work on the machine it started on.
  final runs = <String, UnattendedRun>{};

  /// The sign-in offered on a start that failed while its agent read not signed in, by operation: **never a second
  /// start**, only the sign-in.
  final signInsAfterAFailedStart = <String, SigningIn>{};

  // What waits on the end of a start to offer its sign-in, by operation: taken off when the window goes.
  final _waits = <String, VoidCallback>{};

  /// Runs it, on the machine its form was opened on, and hands the stream to the session record rather than to
  /// the form's view. Answers whether a start was sent: the form closes only then.
  bool begin(Machine machine) {
    // Taken at the press: the form closes with it.
    final pressed = starting.press();
    return pressed != null && _run(machine, pressed);
  }

  bool _run(Machine machine, StartPress pressed) {
    // The machine may have been forgotten since the press: nothing is sent then.
    if (!machines.all.contains(machine)) return false;
    final fleet = machines.watching(machine);
    if (fleet == null) {
      notWatchedYet(machine);
      return false;
    }
    final project = pressed.project;
    final named = pressed.named;
    // Somebody who chose to work by hand is taken into the work once it is up, not left at a log.
    final byHand = pressed.mode == Mode.shell || pressed.mode == Mode.agent;
    final runningBefore = <String>{
      for (final task in fleet.tasks)
        if (task.project == project && task.running) task.name,
    };
    late final Operation operation;
    operation = operations.run(
      title: pressed.title,
      machine: machine.name,
      startsWork: true,
      output: pressed
          .send()
          .map((event) {
            if (event is StartNamed) runs[operation.id]?.named = event.task;
            return event;
          })
          .handleError((Object error, StackTrace stack) {
            final refused = error is SourcesRefused || error is CheckoutRefused;
            failedStarts[operation.id] = (machine: machine, pressed: pressed, refusal: refused ? error : null);
            if (refused) {
              // After the operation itself ended with it.
              Timer.run(() {
                if (open()) refusedLate(operation.id);
              });
            }
            Error.throwWithStackTrace(error, stack);
          }),
    );
    if (pressed.mode == Mode.unattended) {
      runs[operation.id] = UnattendedRun(
        machine: machine,
        machines: machines,
        project: project,
        named: named,
        operation: operation,
        operations: operations,
      );
    }
    shell.openOperation(operation.id);
    if (byHand) {
      // In a checkout made for it the project holds work of any kind: only the one of its name is meant.
      unawaited(_workInItOnceUp(machine, operation, project, named, pressed.sources.isEmpty ? runningBefore : null));
    }
    final agent = pressed.agent;
    if (pressed.signsIn && agent != null) unawaited(_offerASignInIfItFails(machine, pressed.on, operation, agent));
    return true;
  }

  /// Starts the unattended [task] of [machine] again as it stands, by its project, its name and its repository alone,
  /// and opens its run. An operation like a first start: the machine answers only once the agent's run is over.
  void again(Machine machine, Task task) {
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    final project = fleet.projectNameOf(task);
    if (project == null || task.task.isEmpty) {
      return fleet.say('${task.shown} was not started: ${fleet.whyNotNamed(task)}.');
    }
    final again = fleet.againAs(task);
    final operation = operations.run(
      title: 'Start ${task.shown} again',
      machine: machine.name,
      startsWork: true,
      output: fleet.backend.startTask(
        project: project,
        task: task.task,
        repository: again.repository,
        noGate: again.noGate,
        readOnly: again.readOnly,
        allRepositories: again.allRepositories,
      ),
    );
    runs[operation.id] = UnattendedRun(
      machine: machine,
      machines: machines,
      project: task.project,
      named: task.task,
      operation: operation,
      operations: operations,
    );
    shell.openOperation(operation.id);
  }

  /// Once a start on [machine] has failed, asks that machine whether [agent] is signed in there, and where it is not
  /// offers the sign-in on the operation: a start refused for a sign-in gone missing meanwhile is **that start's
  /// failure, never retried**.
  Future<void> _offerASignInIfItFails(Machine machine, FleetBackend on, Operation operation, String agent) async {
    final ended = Completer<void>();
    void check() {
      if (!operation.running && !ended.isCompleted) ended.complete();
    }

    _waits[operation.id] = check;
    operations.addListener(check);
    check();
    await ended.future;
    if (!open()) return;
    operations.removeListener(check);
    _waits.remove(operation.id);
    if (!operation.failed || !machines.all.contains(machine)) return;
    final signIn = signInOn(SigningIn(), machine);
    await signIn.ask(on, agent: agent);
    if (!open() || !machines.all.contains(machine) || signIn.signedIn || signIn.served != true) {
      signIn.leave();
      signIn.dispose();
      return;
    }
    // Its view closed while the machine was asked: a sign-in found running there is not waited on.
    final opened = switch (shell.opened) {
      OperationOpened(:final id) => id,
      _ => null,
    };
    if (opened != operation.id) signIn.leave();
    signInsAfterAFailedStart[operation.id] = signIn;
    changed();
  }

  /// Opens the session on the work a start brought up on [machine], once the start has finished well: the one of
  /// the name it was given, or else the one of that project that was not [runningBefore], where that was read.
  Future<void> _workInItOnceUp(
    Machine machine,
    Operation operation,
    String project,
    String named,
    Set<String>? runningBefore,
  ) async {
    final ended = Completer<void>();
    void check() {
      if (!operation.running && !ended.isCompleted) ended.complete();
    }

    operations.addListener(check);
    check();
    await ended.future;
    operations.removeListener(check);
    if (!open() || operation.failed || !machines.all.contains(machine)) return;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    await fleet.refresh(quietly: true);
    if (!open() || !machines.all.contains(machine)) return;
    final up = fleet.tasks.where((task) => task.project == project && task.running).toList();
    final task =
        (named.isEmpty ? null : up.where((each) => each.task == named).firstOrNull) ??
        (runningBefore == null ? null : up.where((each) => !runningBefore.contains(each.name)).firstOrNull);
    if (task == null) return;
    // The start's own terminal may have ended with it, and a look would then say none is open: the
    // person came to meet the agent, so a new one opens, as *Open a new terminal* does.
    if (Sessions.whyNot(task, machine) == null) {
      // On the new task's tab before the session open now is left, so leaving it opens nothing again where it was.
      showNewTerminal(machine.name, task);
      await sessions.leave();
      if (!open() || !machines.all.contains(machine)) return;
    }
    openSession(task, machine);
  }

  /// Leaves the wait on the sign-in a failed start offered once its view is no longer open: **the sign-in goes on**
  /// on the machine, which [say] says; opened again, the view offers it again.
  void leaveTheSignInsWithTheirView(void Function(String words, {Machine? on}) say) {
    final shown = switch (shell.opened) {
      OperationOpened(:final id) => id,
      _ => null,
    };
    for (final MapEntry(key: id, value: signIn) in signInsAfterAFailedStart.entries) {
      // Whatever is still out is left too, a start or a question among them: its late answer opens nothing.
      if (id == shown || !(signIn.out || signIn.attaching)) continue;
      final left = signIn.leave();
      final machine = machines.all.where((each) => each.name == signIn.machine).firstOrNull;
      if (left != null && machine != null) say(left, on: machine);
    }
  }

  /// Lets go of the runs and the sign-ins held, and of what waits on the end of a start.
  void dispose() {
    for (final run in runs.values) {
      run.dispose();
    }
    for (final signIn in signInsAfterAFailedStart.values) {
      signIn.dispose();
    }
    for (final check in _waits.values) {
      operations.removeListener(check);
    }
    _waits.clear();
  }
}
