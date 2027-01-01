import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:porelo_frontend/client.dart';

import 'agent_sign_in.dart';
import 'fleet_backend.dart';
import 'machines.dart';
import 'operations.dart';
import 'shell_model.dart';
import 'start_work.dart';
import 'unattended_run.dart';

/// What the start form's press leads to: the run handed to an operation and opened, the sign-in offered where a start
/// failed for want of one, and the unattended runs kept for their views. No terminal opens by itself: work that came up
/// waits among the tasks until the person opens it. The state lives here, across calls, and goes with [dispose].
class StartRun {
  /// Constructor taking the machines watched, the operations, the form and the window's place, and the window's ways to
  /// put a sign-in on a machine, to say a machine is not watched yet, to redraw, and whether it is still open.
  StartRun({
    required this.machines,
    required this.operations,
    required this.starting,
    required this.shell,
    required this.signInOn,
    required this.notWatchedYet,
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

  /// Puts a sign-in on a machine, with its terminal there.
  final SigningIn Function(SigningIn signIn, Machine machine) signInOn;

  /// Says [Machine] is not watched yet, so nothing is done on it.
  final void Function(Machine machine) notWatchedYet;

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

  // The tasks whose machine is asked before they start again, until the person answered.
  final _asked = <(Machine, String)>{};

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
    // A folder is one of the machine it was chosen on, never of what took its place.
    if (pressed.givesHostFolder && !identical(fleet.backend, pressed.on)) return false;
    final project = pressed.project;
    final named = pressed.named;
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
            final refused = pressed.isRefusedBy(error);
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
    final agent = pressed.agent;
    if (pressed.signsIn && agent != null) unawaited(_offerASignInIfItFails(machine, pressed.on, operation, agent));
    return true;
  }

  /// Starts the unattended [task] of [machine] again as it stands, by its project, its name and its repository alone,
  /// and opens its run. An operation like a first start: the machine answers only once the agent's run is over.
  ///
  /// The machine is asked first whether something is still to be said of the runtime, which is said meanwhile; only then
  /// [confirm] shows it, and nothing is started where the person leaves it.
  Future<void> again(Machine machine, Task task, {required Future<bool> Function(RuntimeNotice notice) confirm}) async {
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    final project = fleet.projectNameOf(task);
    if (project == null || task.task.isEmpty) {
      return fleet.say('${task.shown} was not started: ${fleet.whyNotNamed(task)}.');
    }
    // Pressed twice, it is asked and started once.
    if (!_asked.add((machine, task.name))) return;
    final RuntimeNotice? notice;
    try {
      final before = fleet.status;
      final asking = 'Asking ${machine.name}…';
      fleet.say(asking);
      notice = await fleet.runtimeNoticeBefore(task);
      if (fleet.status == asking) fleet.say(before);
      if (!open()) return;
      if (notice != null && !await confirm(notice)) return;
    } finally {
      _asked.remove((machine, task.name));
    }
    // The machine may have been forgotten or exchanged while it was asked or the person read.
    if (!open() || !machines.all.contains(machine)) return;
    if (!identical(machines.watching(machine), fleet)) return notWatchedYet(machine);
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
        runtimeNoticeShown: notice?.id,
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
