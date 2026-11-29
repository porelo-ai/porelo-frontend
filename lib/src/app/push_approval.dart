import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'gate.dart';
import 'machines.dart';
import 'settings.dart';

/// The branches a forge reports for a repository, with its default.
typedef OfferedBranches = ({List<String> branches, String defaultBranch});

/// The branch a forward is offered first, and where that offer came from in words, empty where none was offered.
typedef FirstBranch = ({String branch, String source});

/// Forwards the push being judged at the gate onto a branch the person names: the task's own forge branch or the
/// one last used offered first, the forge's branches read, the branch asked, the push forwarded and that branch kept
/// for the next forward. **Never onto the branch of a push other than the one shown when it was asked.**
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
    required Future<String?> Function(PendingPush push, OfferedBranches? offered, FirstBranch first) askWhichBranch,
    required void Function(String words) say,
  }) async {
    final push = gate.looking;
    if (push == null) return null;
    final machine = owner.name;
    final project = gate.project?.name;
    if (project == null) return null;
    final taskBranch =
        fleet.tasks
            .where(
              (task) =>
                  task.project == project &&
                  (task.repository == push.repository || gate.project?.repositoryOf(task) == push.repository) &&
                  task.task == push.name &&
                  task.forgeBranch.isNotEmpty,
            )
            .firstOrNull
            ?.forgeBranch ??
        '';
    final lastBranch = settings.lastForwardedBranch(machine, project, push.repository, push.name);
    final initialBranch = taskBranch.isNotEmpty ? taskBranch : lastBranch ?? '';
    // The forge may answer late; by then another push, project or machine may be shown.
    bool stillJudging() =>
        stillOn() && machines.all.contains(owner) && identical(gate.looking, push) && gate.project?.name == project;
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
    final answer = await gate.approve(fleet.backend, branch);
    if (answer.forwarded) await rememberForward(machine, project, push, branch, say: say);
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
    final answer = await gate.keepKey(fleet.backend, key);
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
