import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'connections.dart' show onTheMachine;
import 'fleet_model.dart';
import 'gate.dart';
import 'machines.dart';
import 'push_trial.dart';
import 'settings.dart';

/// Asks the person for the command a trial of [push] at [commit] on [machine] runs, offering [command], and by [ask]
/// the machine whether it can start; null where the person put it away.
typedef AskTrialCommand = Future<TrialAsked?> Function({
  required PendingPush push,
  required String commit,
  required String machine,
  required List<String>? command,
  required AskWhetherATrialCanStart ask,
});

/// What a terminal says while its program works without asking anything.
const stillRunningWords = 'Still running on the machine. It may print nothing for a while.';

/// Runs [command] on [machine] in a terminal the person sees, titled [title] and explained by [explanation], with
/// [typedIn] typed into it and not run, and [stillWorking] said while it works; [onExit] hears its exit code and [shown] what it showed. [key] names the
/// terminal for the window's tests.
typedef TrialTerminal = Future<void> Function({
  required String title,
  required String explanation,
  required Machine machine,
  required List<String> command,
  required String key,
  void Function(int exit)? onExit,
  void Function(String text)? shown,
  String? typedIn,
  String? stillWorking,
});

/// Says [words] why a trial that stands is not used; answers whether the person wants it stopped and removed, which
/// is offered only where [canEnd].
typedef AskToEndTrial = Future<bool> Function(String words, {required bool canEnd});

/// A trial of the push judged at the gate: started on its own machine in a container holding the reviewed commit,
/// opened as a shell with the person's command typed, and stopped and removed through the machine's own calls.
/// **Nothing a trial does reaches the gate.**
class PushTrials {
  /// Constructor taking the gate, the settings the command is kept in, the machines watched, and the window's ways
  /// to ask, to run a terminal, to say a machine is not watched yet, and whether a machine's place still shows.
  PushTrials({
    required this.gate,
    required this.settings,
    required this.machines,
    required this.askCommand,
    required this.terminal,
    required this.askToEnd,
    required this.notWatchedYet,
    required this.stillShows,
    required this.open,
  });

  /// The gate whose looked-at push is tried.
  final Gate gate;

  /// Where each machine's and project's trial command is kept.
  final Settings settings;

  /// The machines watched.
  final Machines machines;

  /// How the command is asked.
  final AskTrialCommand askCommand;

  /// How a terminal is run.
  final TrialTerminal terminal;

  /// How the person is asked to end a trial that is not used.
  final AskToEndTrial askToEnd;

  /// Says [Machine] is not watched yet, so nothing is done on it.
  final void Function(Machine machine) notWatchedYet;

  /// Whether the window still shows [Machine]'s place, so what follows still belongs to what the person sees.
  final bool Function(Machine machine) stillShows;

  /// Whether the window is still open at all.
  final bool Function() open;

  /// Starts a trial of the push looked at on [owner], its own machine: the person and the machine are asked first. It is
  /// pinned to the commit the review read, in a terminal so its start is seen; then its shell, with the person's
  /// command typed and not run.
  Future<void> tryThePush(Machine owner) async {
    final fleet = machines.watching(owner);
    if (fleet == null) return notWatchedYet(owner);
    final push = gate.looking;
    final commit = gate.reviewed;
    final project = gate.project?.name;
    if (push == null || project == null || commit == null || !isFullCommit(commit)) return;
    // One at a time per push: a second start would take the first one's place unseen.
    if (gate.trialOf(owner.name, project, push.id) != null) return;
    final repository = push.repository.isEmpty ? null : push.repository;
    final asked = await askCommand(
      push: push,
      commit: commit,
      machine: owner.name,
      command: settings.trialCommand(owner.name, project),
      ask: (abandoned) => fleet.backend.canStartTrial(
        project: project,
        repository: repository,
        place: trialPlace(push, commit),
        abandoned: abandoned,
      ),
    );
    if (asked == null || !stillShows(owner)) return;
    try {
      await settings.setTrialCommand(owner.name, project, asked.command);
    } on ArgumentError {
      fleet.say('The command could not be kept, so no trial was made.');
      return;
    }
    if (!stillShows(owner)) return;
    if (asked.moved) return _readAgainAsMoved(owner, fleet, push);
    final start = onTheMachine(owner, trialStart(project, push, commit, repository: repository), terminal: true);
    if (start == null || !open()) {
      fleet.say('${owner.name} is not a machine a terminal is opened on from here.');
      return;
    }
    int? code;
    var said = '';
    await terminal(
      title: 'A trial of ${push.subject} on ${owner.name}',
      explanation:
          'Its container is made from the project\'s image and holds the commit you reviewed. '
          'Nothing it does reaches the gate.',
      machine: owner,
      command: start,
      onExit: (exit) => code = exit,
      shown: (text) => said = text,
      key: 'trial-start-terminal',
      stillWorking: stillRunningWords,
    );
    // What the start made is kept even where the window shows another machine or push now: it stands until removed.
    if (!open() || !machines.all.contains(owner)) return;
    PushTrial trial({required String task, required String holds, bool usable = true}) => PushTrial(
      machine: owner.name,
      project: project,
      push: push.id,
      pushName: push.name,
      repository: repository,
      task: task,
      commit: holds,
      usable: usable,
    );
    switch (readTrialStart(code: code, said: said, reviewed: commit)) {
      case TrialMoved():
        await _readAgainAsMoved(owner, fleet, push);
      case TrialFailed(:final words):
        fleet.say(words);
        // A start that failed after making its container leaves a task only stopping ends.
        final left = await _trialTaskOn(fleet, project, push.name, repository, commit);
        if (left == null || !open()) return;
        final standing = trial(task: left.task.isEmpty ? left.name : left.task, holds: commit, usable: false);
        gate.keepTrial(standing);
        await _refuseTheTrial(
          owner,
          'A trial task ${fleet.shownOfTask(project: project, task: standing.task)} stands on this push, though its '
          'start did not answer as asked. $words',
          standing,
        );
      case TrialRefused(:final words, :final task, commit: final holds):
        final standing = task == null || holds == null ? null : trial(task: task, holds: holds, usable: false);
        if (standing != null) gate.keepTrial(standing);
        await _refuseTheTrial(owner, words, standing);
      case TrialStarted(:final task):
        final standing = trial(task: task, holds: commit);
        gate.keepTrial(standing);
        if (stillShows(owner) && gate.looking?.id == push.id) await openTheTrial(owner);
    }
  }

  /// Says that [push] moved since its review, so that no trial was made, and reads its review again.
  Future<void> _readAgainAsMoved(Machine owner, FleetModel fleet, PendingPush push) async {
    fleet.say('${push.subject} moved since you reviewed it, so no trial was made. Its review is read again.');
    // Only the review of that very push is read again: another may be looked at by now.
    if (stillShows(owner) && gate.looking?.id == push.id) await gate.movedSinceItsReview(fleet.backend);
  }

  /// The trial's task on [fleet]'s machine: the no-agent task of [project] on the push [push] at [commit], named
  /// [task] where given, from the list, read again once where it does not show one; null where none is.
  Future<Task?> _trialTaskOn(
    FleetModel fleet,
    String project,
    String push,
    String? repository,
    String commit, {
    String? task,
  }) async {
    Task? find() =>
        trialTaskIn(fleet.tasks, project: project, push: push, repository: repository, commit: commit, task: task);
    if (find() case final found?) return found;
    await fleet.refresh(quietly: true);
    return find();
  }

  /// Opens the shell of the trial standing for the push looked at on [owner], with the kept command typed into it on
  /// its first attach and not run; once it is put away, the push's review is read again, so what is beside it is
  /// what waits now.
  Future<void> openTheTrial(Machine owner) async {
    final fleet = machines.watching(owner);
    if (fleet == null) return notWatchedYet(owner);
    final project = gate.project?.name;
    final push = gate.looking;
    if (project == null || push == null) return;
    final trial = gate.trialOf(owner.name, project, push.id);
    if (trial == null) return;
    final called = fleet.shownOfTask(project: project, task: trial.task);
    if (!trial.usable || trial.commit != gate.reviewed) {
      fleet.say('The trial $called does not hold the commit reviewed here now, so its shell is not opened.');
      return;
    }
    final listed = await _trialTaskOn(fleet, project, trial.pushName, trial.repository, trial.commit, task: trial.task);
    if (!stillShows(owner)) return;
    if (listed == null) {
      fleet.say('The trial $called is not listed on this machine as a trial of this push, so its shell is not opened.');
      return;
    }
    final attach = onTheMachine(owner, trialAttach(trial.task), terminal: true);
    if (attach == null) {
      fleet.say('${owner.name} is not a machine a terminal is opened on from here.');
      return;
    }
    final command = settings.trialCommand(owner.name, project) ?? const <String>[];
    // Typed on the first attach alone: a reopened shell may be in the middle of something.
    final typed = trial.typed || command.isEmpty ? null : trialLine(command);
    trial.typed = true;
    if (!open()) return;
    await terminal(
      title: 'The trial $called on ${owner.name}',
      explanation: typed == null
          ? 'Its shell, in the trial container. Run its build or tests there.'
          : 'Its shell, in the trial container. Your command is typed and not run: press Enter to run it.',
      machine: owner,
      command: attach,
      typedIn: typed,
      key: 'trial-shell-terminal',
    );
    if (!stillShows(owner)) return;
    if (gate.looking case final now? when now.id == trial.push) await gate.look(fleet.backend, now);
  }

  /// Says why the trial that stands is not used, offering only to stop and remove it, where its task is known.
  Future<void> _refuseTheTrial(Machine owner, String words, PushTrial? trial) async {
    if (!open()) return;
    final end = await askToEnd(words, canEnd: trial != null);
    if (!end || trial == null || !open()) return;
    await _endTheTask(owner, trial);
  }

  /// Stops and removes the trial standing for the push looked at on [owner].
  Future<void> endTheTrial(Machine owner) async {
    final project = gate.project?.name;
    final push = gate.looking;
    if (project == null || push == null) return;
    final trial = gate.trialOf(owner.name, project, push.id);
    if (trial == null) return;
    await _endTheTask(owner, trial);
  }

  /// Stops [trial]'s task on its machine and removes it, through the machine's own calls, each said apart: only the
  /// no-agent task of its project on its push and commit, as the list shows it, never one by its name alone. Carried
  /// through where the window has moved on, since what is half done is said either way.
  Future<void> _endTheTask(Machine owner, PushTrial trial) async {
    final fleet = machines.watching(owner);
    if (fleet == null) return notWatchedYet(owner);
    final listed = await _trialTaskOn(
      fleet,
      trial.project,
      trial.pushName,
      trial.repository,
      trial.commit,
      task: trial.task,
    );
    // Taken before it leaves the list.
    final called = listed?.shownInItsProject ?? fleet.shownOfTask(project: trial.project, task: trial.task);
    if (listed == null) {
      fleet.say('The trial $called is not listed on this machine as a trial of this push, so nothing was stopped.');
      return;
    }
    try {
      await fleet.backend.stopTask(listed.name);
      fleet.say('The trial $called was stopped.');
    } on Object catch (fault) {
      fleet.say('The trial $called was not stopped: ${_trialFault(fault)}');
      return;
    }
    try {
      final removed = await fleet.backend.removeTask(listed.name);
      if (removed.removed) {
        gate.forgetTrial(trial);
        fleet.say('The trial $called was removed.');
      } else {
        fleet.say('The trial $called was stopped, and not removed: ${removed.outcome}.');
      }
    } on Object catch (fault) {
      fleet.say('The trial $called was stopped, and not removed: ${_trialFault(fault)}');
    }
  }

  /// What went wrong with a call about a trial, in words.
  static String _trialFault(Object fault) => switch (fault) {
    DaemonRefusal(:final parameters, :final name) => switch (parameters['message']) {
      final String message when message.isNotEmpty => '$message.',
      _ => '$name.',
    },
    UnreadableAnswer(:final message) => 'the machine answered what this window cannot read: $message',
    Disconnected(:final message) => 'lost contact with the machine: $message',
    _ => '$fault',
  };
}
