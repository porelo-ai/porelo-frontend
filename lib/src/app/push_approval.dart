import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'gate.dart';
import 'machines.dart';
import 'settings.dart';

/// All branches of a repository, with its default where its address names one.
typedef OfferedBranches = ({List<String> branches, String? defaultBranch});

/// The branch a forward is offered first, and where that offer came from in words, empty where none was offered.
typedef FirstBranch = ({String branch, String source});

/// Asks onto which branch [PendingPush] goes, given what its forge offers and what is offered first; null where it is
/// not to go. Into a checkout an empty answer leaves the branch to the machine.
typedef AskWhichBranch = Future<String?> Function(PendingPush push, OfferedBranches? offered, FirstBranch first);

/// Brings the push being judged at the gate where its target says. To a forge it goes onto a branch the person names:
/// the target's own or the one last used offered first, the forge's branches read, the branch asked, the push forwarded
/// and that branch kept for the next forward. Into a checkout it goes once the person agreed, onto the machine's own
/// branch, or onto one the person names where that was refused. To each repository of a checkout Porelo made it goes
/// without a question. **Never onto the branch of a push other than the one shown when it was asked.**
class PushApproval {
  /// Constructor taking the gate judged at, the settings the last branch is kept in, and the machines watched.
  PushApproval({required this.gate, required this.settings, required this.machines});

  /// The gate whose shown push is forwarded.
  final Gate gate;

  /// Where the branch last forwarded to is kept.
  final Settings settings;

  /// The machines watched; the push's machine must still be among them.
  final Machines machines;

  /// Forwards the push shown at the gate for [owner], watched as [fleet]: the branches read by [branchesFor] and the
  /// branch asked by [askWhichBranch], given what is offered first. [stillOn] says whether the window still shows
  /// [owner]'s gate; after every wait the same push and project must be shown too, else nothing more is done. A
  /// branch that cannot be kept is said by [say]. Answers what the forward said, or null where nothing was forwarded.
  Future<String?> approve(
    Machine owner, {
    required FleetModel fleet,
    required bool Function() stillOn,
    required Future<OfferedBranches?> Function(PendingPush push) branchesFor,
    required AskWhichBranch askWhichBranch,
    required void Function(String words) say,
  }) async {
    final push = gate.looking;
    if (push == null) return null;
    final machine = owner.name;
    final project = gate.project?.name;
    if (project == null) return null;
    final tasks = _tasksOf(push, fleet);
    final known = _agreedOf(push, tasks);
    final directories = known?.directories;
    final target = push.target;
    // Only an offline project names no target: there a checkout Porelo made still wants no branch.
    if (target == null ? known?.made ?? false : target.kind == WorkTarget.sources) {
      if (!stillOn() || !machines.all.contains(owner)) return null;
      return (await gate.approve(fleet.backend, null, machine: machine, directories: directories)).said;
    }
    // The person or the forge may answer late; by then another push, project or machine may be shown.
    bool stillJudging() =>
        stillOn() && machines.all.contains(owner) && identical(gate.looking, push) && gate.project?.name == project;
    if (target != null && target.intoACheckout) {
      final refused = gate.refusedInTheCheckout;
      final named = await askWhichBranch(push, null, (branch: refused?.suggested ?? '', source: ''));
      if (named == null || !stillJudging()) return null;
      return (await gate.approve(fleet.backend, named.isEmpty ? null : named, machine: machine)).said;
    }
    final taskBranch = target?.branch ?? '';
    final lastBranch = settings.lastForwardedBranch(machine, project, push.repository, push.name);
    final initialBranch = taskBranch.isNotEmpty ? taskBranch : lastBranch ?? '';
    final offered = await branchesFor(push);
    if (!stillJudging()) return null;
    final branch = await askWhichBranch(push, offered, (
      branch: initialBranch,
      source: taskBranch.isNotEmpty
          ? "this task's branch"
          : initialBranch.isNotEmpty
          ? 'last used for this task'
          : '',
    ));
    if (branch == null || !stillJudging()) return null;
    final answer = await gate.approve(fleet.backend, branch, machine: machine, directories: directories);
    if (answer.forwarded) await rememberForward(machine, project, push, branch, say: say);
    return answer.said;
  }

  /// The tasks of [fleet] the push shown came from: a name can stand on several containers over time.
  List<Task> _tasksOf(PendingPush push, FleetModel fleet) => fleet.tasks
      .where(
        (task) =>
            task.project == gate.project?.name &&
            (gate.project?.waitsWhere(push.repository, task) ?? false) &&
            task.task == push.name,
      )
      .toList();

  /// What every one of [tasks] says of its checkout: whether Porelo made it, and its repositories' directories. Null
  /// where they differ, since which of them the push is of is not known.
  ({bool made, List<String>? directories})? _agreedOf(PendingPush push, List<Task> tasks) {
    final all = <({bool made, List<String>? directories})>[
      for (final task in tasks) (made: task.checkoutMade != null, directories: _directoriesOf(push, task)),
    ];
    final first = all.firstOrNull;
    bool asTheFirst(({bool made, List<String>? directories}) each) =>
        each.made == first?.made && setEquals(each.directories?.toSet(), first?.directories?.toSet());
    return all.every(asTheFirst) ? first : null;
  }

  /// The directories of the repositories [task] works on, empty where they are several but not named; null for one
  /// repository. A machine that says nothing of them on the task may still name them on its repository.
  List<String>? _directoriesOf(PendingPush push, Task task) {
    if (task.onSeveralRepositories) {
      return <String>[for (final each in task.sources ?? const <TaskSource>[]) each.directory];
    }
    if (task.sources != null) return null;
    final subtrees = gate.project?.repositoryStates.where((each) => each.name == push.repository).firstOrNull?.subtrees;
    return subtrees == null || subtrees.isEmpty ? null : <String>[for (final each in subtrees) each.directory];
  }

  /// Approves again what did not reach every repository, the kept commit onto the kept branch, and keeps that branch
  /// where it then went everywhere. A branch that cannot be kept is said by [say]. Answers what came of it.
  Future<String> approveAgain(
    Machine owner, {
    required FleetModel fleet,
    required void Function(String words) say,
  }) async {
    final push = gate.looking;
    final held = gate.sourcesHeld;
    final answer = await gate.approveAgain(fleet.backend, machine: owner.name);
    if (answer.forwarded && push != null && held?.branch != null) {
      await rememberForward(owner.name, held!.project, push, held.branch!, say: say);
    }
    return answer.said;
  }

  /// Keeps [key] for the refused forward's address of [owner]'s push, watched as [fleet], and forwards again onto
  /// the same branch, which is kept where it went. A branch that cannot be kept is said by [say]. Answers what the
  /// forward said.
  Future<String> keepKey(
    Machine owner, {
    required FleetModel fleet,
    required SshKey key,
    required void Function(String words) say,
  }) async {
    final push = gate.looking;
    final project = gate.project?.name;
    final branch = gate.keyRefused?.branch;
    final answer = await gate.keepKey(
      fleet.backend,
      key,
      machine: owner.name,
      directories: push == null ? null : _agreedOf(push, _tasksOf(push, fleet))?.directories,
    );
    if (answer.forwarded && push != null && project != null && branch != null) {
      await rememberForward(owner.name, project, push, branch, say: say);
    }
    return answer.said;
  }

  /// Drops the request judged at the gate of [machine], watched as [fleet], with why in the person's words, asked
  /// by [askWhy] (null when not to drop it). What the machine said is said on it; the gate opens again by [openGate]
  /// unless another problem stands, and what waits is read again at once. Nothing once [stillThere] says the window
  /// went, or the machine is no longer listed.
  Future<void> reject(
    Machine machine, {
    required FleetModel fleet,
    required Future<String?> Function() askWhy,
    required bool Function() stillThere,
    required void Function() openGate,
  }) async {
    final reason = await askWhy();
    if (reason == null || !stillThere() || !machines.all.contains(machine)) return;
    final said = await gate.reject(fleet.backend, reason: reason);
    if (said.isNotEmpty) fleet.say(said);
    if (gate.otherProblem == null) openGate();
    // What waits is read again at once: the project's badge said "1" after the push was through.
    unawaited(fleet.refresh(quietly: true));
  }

  /// Keeps [branch] as the one [push] of [project] on [machine] was forwarded to; a settings file that cannot be
  /// written loses only the prefill, which is said by [say].
  Future<void> rememberForward(
    String machine,
    String project,
    PendingPush push,
    String branch, {
    required void Function(String words) say,
  }) async {
    try {
      await settings.rememberForwardedBranch(machine, project, push.repository, push.name, branch);
    } on Exception catch (error) {
      say('The branch could not be kept for the next forward: $error');
    }
  }
}
