import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'gate.dart';
import 'machines.dart';
import 'push_approval.dart';
import 'shell_model.dart';

/// What a person does to the push judged at the gate: forward it onto a branch, keep the key a refused forward named,
/// drop the request. Each act first finds the machine still watched, says so where it is not, and goes back to the
/// gate once it is through.
class PushApprovalActs {
  /// Constructor taking the forward of the push judged, the machines, the gate, the shell's place, how a
  /// machine not watched yet and a word is said, the machine whose gate the window shows, the questions put to the
  /// person, and whether the window is still open.
  PushApprovalActs({
    required this.approval,
    required this.machines,
    required this.gate,
    required this.shell,
    required this.notWatchedYet,
    required this.say,
    required this.placeOwner,
    required this.askWhichBranch,
    required this.askWhy,
    required this.open,
  });

  /// The forward of the push judged at the gate, made anew for each act.
  final PushApproval Function() approval;

  /// The machines watched.
  final Machines Function() machines;

  /// The gate judged at.
  final Gate Function() gate;

  /// Where the window is; the gate is opened on it.
  final ShellModel Function() shell;

  /// Says a machine is not watched yet, so nothing was done on it.
  final void Function(Machine machine) notWatchedYet;

  /// Says words on a machine's status line.
  final void Function(String words, {Machine? on}) say;

  /// The machine whose page the window shows, or null where it shows none that counts.
  final Machine? Function() placeOwner;

  /// Asks which branch to forward [PendingPush] onto, given what the forge offers, what comes first, the push's
  /// upstream and whether it goes to the origin.
  final Future<String?> Function(
    PendingPush push,
    OfferedBranches? offered,
    FirstBranch first, {
    required String upstream,
    required bool toOrigin,
  })
  askWhichBranch;

  /// Asks why the request is dropped, in the person's words; null where it is not to be dropped.
  final Future<String?> Function() askWhy;

  /// Whether the window is still open.
  final bool Function() open;

  /// Forwards the push being judged, onto a branch somebody names.
  Future<void> approve({Machine? on}) async {
    final owner = on ?? machines().current;
    final fleet = machines().watching(owner);
    if (fleet == null) return notWatchedYet(owner);
    final said = await approval().approve(
      owner,
      fleet: fleet,
      stillOn: () => open() && (placeOwner() ?? machines().current) == owner,
      branchesFor: (push) => branchesFor(push, fleet.backend),
      askWhichBranch: (push, offered, first) => askWhichBranch(
        push,
        offered,
        first,
        upstream: _upstreamFor(push) ?? '',
        toOrigin: gate().project?.name == defaultProject,
      ),
      say: say,
    );
    if (said == null || !open()) return;
    afterAForward(said, on: owner);
  }

  /// Says what came of a forward and goes back to the gate, unless it was refused: a refused key's way
  /// through, and what did not reach every repository, stay in the review.
  void afterAForward(String said, {Machine? on}) {
    final machine = on ?? machines().current;
    if (!open() || !machines().all.contains(machine)) return;
    if (said.isNotEmpty) say(said, on: machine);
    // What an approval still on its way comes back with is said in the review, which stays open for it.
    if (gate().approvalOnItsWay) return;
    // Repositories that could not be read are said in the gate's list, not a reason to stay on a review gone.
    if (gate().otherProblem == null &&
        gate().keyRefused == null &&
        gate().sourcesHeld == null &&
        // Its page says so and offers to reject it.
        (gate().looking == null || gate().tooLarge == null)) {
      shell().openGate();
    }
    // What waits is read again at once: the project's badge said "1" after the push was through
    // (walk 8).
    unawaited(machines().watching(machine)?.refresh(quietly: true));
  }

  /// Approves again what did not reach every repository of the task.
  Future<void> approveAgain({Machine? on}) async {
    final owner = on ?? machines().current;
    final fleet = machines().watching(owner);
    if (fleet == null) return notWatchedYet(owner);
    final said = await approval().approveAgain(owner, fleet: fleet, say: say);
    if (!open()) return;
    afterAForward(said, on: owner);
  }

  /// Keeps [key] for the refused forward's address, then forwards again onto the same branch.
  Future<void> keepKey(SshKey key, {Machine? on}) async {
    final owner = on ?? machines().current;
    final fleet = machines().watching(owner);
    if (fleet == null) return notWatchedYet(owner);
    final said = await approval().keepKey(owner, fleet: fleet, key: key, say: say);
    if (!open()) return;
    afterAForward(said, on: owner);
  }

  /// Drops the request being judged, with why in the person's words for the task it came from.
  Future<void> reject({Machine? on}) async {
    final machine = on ?? machines().current;
    final fleet = machines().watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    await approval().reject(
      machine,
      fleet: fleet,
      askWhy: askWhy,
      stillThere: open,
      openGate: () => shell().openGate(),
    );
  }

  /// The upstream the machine names for the repository holding the push.
  String? _upstreamFor(PendingPush push) =>
      gate().project?.repositoryStates.where((each) => each.name == push.repository).firstOrNull?.upstream;

  /// The branches and default branch of the repository [push] waits in, as [machine] reads them; null where it does not
  /// answer all of them, so the branch is typed and none is called new for being missing from a part.
  Future<OfferedBranches?> branchesFor(PendingPush push, FleetBackend machine) async {
    final upstream = _upstreamFor(push);
    if (upstream == null || upstream.isEmpty) return null;
    try {
      final said = await machine.sources.repositoryBranches(BranchesOf.address(upstream));
      final branches = <String>[for (final each in said.branches) each.name];
      var paged = said.paged;
      var next = paged?.next;
      while (paged != null && next != null) {
        final page = await machine.sources.repositoryBranchesPage(paged.reading, next);
        branches.addAll(page.rows.map((each) => each.name));
        next = page.next;
      }
      return (branches: branches, defaultBranch: said.defaultBranch);
    } on Object {
      return null;
    }
  }
}
