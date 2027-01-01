import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/block_tasks.dart';
import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/desk.dart';
import '../../app/fetch_here.dart' show reviewFetchConfig;
import '../../app/hand_in.dart';
import '../../app/take_out.dart';
import '../../app/machines.dart';
import '../../app/shell_model.dart';
import '../../app/unattended_run.dart';
import '../../app/agent_sign_in.dart';
import '../backups_view.dart';
import '../egress_view.dart';
import '../gate_view.dart';
import '../log_view.dart';
import '../operations.dart';
import '../shell_services.dart';
import '../sign_in_panel.dart';
import '../panes.dart';
import '../protected_words.dart';

import 'package:porelo_frontend/client.dart';

import '../../app/missing_credentials.dart';
import '../../app/connections.dart';

/// What a page opened over the frame asks of the frame: the flows its buttons start and the state it shows.
class OpenedViewPorts {
  /// Everything the opened pages reach in the frame.
  const OpenedViewPorts({
    required this.handing,
    required this.handIns,
    required this.takingOut,
    required this.fileCommands,
    required this.blockTasks,
    required this.focusNode,
    required this.runs,
    required this.signInsAfterAFailedStart,
    required this.chooseAgain,
    required this.tryAgain,
    required this.notWatchedYet,
    required this.storeOnTheHost,
    required this.restoreTheMirror,
    required this.removeTheBackup,
    required this.look,
    required this.approve,
    required this.approveAgain,
    required this.reviewOf,
    required this.reject,
    required this.fetchHere,
    required this.keepKey,
    required this.refusedKeyInATerminal,
    required this.tryThePush,
    required this.openTheTrial,
    required this.endTheTrial,
    required this.restartCommand,
  });

  /// A file being handed to work, and the last one's outcome.
  final HandingIn handing;

  /// What the open work's name has been handed.
  final HandInRecord handIns;

  /// A file being taken out of work.
  final TakingOut takingOut;

  /// Handing a file to a work and downloading one out of it, as the row's menu offers them.
  final List<Command> Function(Machine machine, FleetModel fleet, Task task) fileCommands;

  /// The building block's tasks, where this window has blocks.
  final BlockTasks? blockTasks;

  /// The focus of the opened page.
  final FocusNode focusNode;

  /// The unattended runs of this session, by operation.
  final Map<String, UnattendedRun> runs;

  /// The sign-in offered on a start that failed while its agent read not signed in, by operation.
  final Map<String, SigningIn> signInsAfterAFailedStart;

  /// Opens the choices again of a start whose repositories the machine refused, by operation; null for any other.
  final VoidCallback? Function(String operation) chooseAgain;

  /// Opens the start form on the choices of a start that failed for another reason, by operation; null for any other.
  final VoidCallback? Function(String operation) tryAgain;

  /// Says that nothing was done on a machine, as it is listed and not watched yet.
  final void Function(Machine machine) notWatchedYet;

  /// Stores the credential a build misses on the host itself.
  final Future<bool> Function(Machine machine, MissingCredential missing) storeOnTheHost;

  /// Restores the mirror of a backup.
  final Future<void> Function({required bool force, Machine? on}) restoreTheMirror;

  /// Removes a backup.
  final Future<void> Function({Machine? on}) removeTheBackup;

  /// Looks at a push.
  final Future<void> Function(PendingPush push, {Machine? on}) look;

  /// Approves the push shown.
  final Future<void> Function({Machine? on}) approve;

  /// Approves again what did not reach every repository.
  final Future<void> Function({Machine? on}) approveAgain;

  /// Opens the review of the push a task has waiting.
  final Future<void> Function(Task work, {Machine? on}) reviewOf;

  /// Rejects the push shown.
  final Future<void> Function({Machine? on}) reject;

  /// Fetches a push here.
  final Future<String?> Function(PendingPush push, {required Machine on, String? login}) fetchHere;

  /// Keeps a key the gate refused.
  final Future<void> Function(SshKey key, {Machine? on}) keepKey;

  /// Opens a terminal to handle a refused key.
  final Future<void> Function({Machine? on}) refusedKeyInATerminal;

  /// Tries a push.
  final Future<void> Function({Machine? on}) tryThePush;

  /// Opens the trial of a push.
  final Future<void> Function({Machine? on}) openTheTrial;

  /// Ends the trial of a push.
  final Future<void> Function({Machine? on}) endTheTrial;

  /// The command that starts an unattended run again.
  final Command Function(UnattendedRun run) restartCommand;
}

/// The page opened over the frame on [on] (the selected machine where none is named), without its explanation, or null
/// where nothing is open or what it points at has gone.
Widget? openedView(ShellServices services, OpenedViewPorts ports, {Machine? on}) {
  final opened = services.shell.opened;
  if (opened is NothingOpened) return null;
  final machine = on ?? services.machines.current;
  if (!services.machines.all.contains(machine) &&
      opened is! OperationsOpened &&
      opened is! OperationOpened &&
      opened is! LogOpened) {
    return null;
  }
  late final fleet = services.machines.watching(machine);
  switch (opened) {
    case NothingOpened():
      return null;
    case WorkOpened():
      final task = fleet?.selectedTask;
      if (fleet == null || task == null) return null;
      final project = fleet.projectOf(task);
      final repository = project?.repositoryOf(task);
      return WorkDetail(
        task: task,
        repository: repository,
        onOpenTheReview: () => unawaited(ports.reviewOf(task, on: machine)),
        held: services.held,
        handing: ports.handing,
        handIns: ports.handIns,
        takingOut: ports.takingOut,
        fileCommands: () => ports.fileCommands(machine, fleet, task),
        machine: machine.name,
        backend: fleet.backend,
        blockTasks: ports.blockTasks,
        fleet: fleet,
        onStoreTheBuildsCredential: reachesTheHostItself(machine)
            ? (missing) => ports.storeOnTheHost(machine, missing)
            : null,
        onClose: services.shell.close,
      );
    case BackupsOpened():
      return BackupsView(
        backups: services.backups,
        onConsider: (backup) =>
            fleet == null ? ports.notWatchedYet(machine) : unawaited(services.backups.consider(fleet.backend, backup)),
        onConsiderRestoring: (backup) => fleet == null
            ? ports.notWatchedYet(machine)
            : unawaited(services.backups.considerRestoring(fleet.backend, backup)),
        onRestore: ({required force}) => ports.restoreTheMirror(force: force, on: machine),
        onRemove: () => ports.removeTheBackup(on: machine),
        onLetItBe: services.backups.letItBe,
        onClose: services.shell.close,
      );
    case EgressOpened():
      return EgressView(egress: services.egress, onClose: services.shell.close);
    case GateOpened():
      return GateView(
        gate: services.gate,
        fleet: fleet,
        machine: machine.name,
        focusNode: ports.focusNode,
        onOpen: (push) => unawaited(ports.look(push, on: machine)),
        onClose: services.shell.close,
      );
    case ReviewOpened():
      final machine = services.machines.current;
      final login = machine.needsATunnel ? machine.host : null;
      final sshConfig = reviewFetchConfig(machine, windows: desk.isWindows);
      return ReviewView(
        trialCalled: fleet == null ? null : (trial) => fleet.shownOfTask(project: trial.project, task: trial.task),
        gate: services.gate,
        fleet: fleet,
        onBack: services.shell.openGate,
        onClose: services.shell.close,
        onApprove: () => unawaited(ports.approve(on: machine)),
        onApproveAgain: () => unawaited(ports.approveAgain(on: machine)),
        onReject: () => unawaited(ports.reject(on: machine)),
        login: login,
        sshConfig: sshConfig,
        onFetchHere: (push) => ports.fetchHere(push, on: machine, login: login),
        machine: machine.name,
        onRefreshKeys: () =>
            fleet == null ? ports.notWatchedYet(machine) : unawaited(services.gate.readKeys(fleet.backend)),
        onTryKey: (key) =>
            fleet == null ? ports.notWatchedYet(machine) : unawaited(services.gate.tryKey(fleet.backend, key)),
        onKeepKey: (key) => unawaited(ports.keepKey(key, on: machine)),
        onWithoutLineEndings: (without) => fleet == null
            ? ports.notWatchedYet(machine)
            : unawaited(services.gate.showWithoutLineEndings(fleet.backend, without)),
        onReadMoreDiff: () =>
            fleet == null ? ports.notWatchedYet(machine) : unawaited(services.gate.readMoreDiff(fleet.backend)),
        // Offered only where a terminal opens on the machine from here.
        onKeyTerminal: onTheMachine(machine, const <String>['porelo'], terminal: true) == null
            ? null
            : () => unawaited(ports.refusedKeyInATerminal(on: machine)),
        onTry: onTheMachine(machine, const <String>['porelo'], terminal: true) == null
            ? null
            : () => unawaited(ports.tryThePush(on: machine)),
        onOpenTrial: onTheMachine(machine, const <String>['porelo'], terminal: true) == null
            ? null
            : () => unawaited(ports.openTheTrial(on: machine)),
        onEndTrial: () => unawaited(ports.endTheTrial(on: machine)),
      );
    case LogOpened(machine: final onMachine, :final task, :final log, :final formatted):
      final tail = services.logs.find(task, log, machine: onMachine, formatted: formatted);
      if (tail == null) return null;
      // By the log's own machine, which need not be the one open now.
      final itsMachine = services.machines.all.where((each) => each.name == tail.machine).firstOrNull;
      return LogView(
        tail: tail,
        logs: services.logs,
        protection: TaskProtection.named(
          tail.task,
          fleet: itsMachine == null ? null : services.machines.watching(itsMachine),
          machine: tail.machine,
        ),
        onClose: services.shell.close,
      );
    case OperationsOpened():
      return OperationsList(
        operations: services.operations,
        machine: machine.name,
        focusNode: ports.focusNode,
        onOpen: services.shell.openOperation,
        onClose: services.shell.close,
      );
    case OperationOpened(:final id):
      final operation = services.operations.byId(id);
      if (operation == null) return null;
      // Open is seen, wherever it was opened from and whether it failed before or while it was.
      // Not now: this runs while the frame is drawn, and seeing it redraws the frame.
      if (operation.failed && !operation.seen) {
        scheduleMicrotask(() => services.operations.see(operation));
      }
      return OperationOutputView(
        key: ValueKey('operation ${operation.id}'),
        operation: operation,
        run: ports.runs[id],
        restart: ports.runs[id] == null ? null : ports.restartCommand(ports.runs[id]!),
        signIn: ports.signInsAfterAFailedStart[id] == null
            ? null
            : SignInPanel(signingIn: ports.signInsAfterAFailedStart[id]!, keyed: 'operation'),
        chooseAgain: ports.chooseAgain(operation.id),
        tryAgain: ports.tryAgain(operation.id),
        onBack: services.shell.openOperations,
        onClose: services.shell.close,
      );
  }
}
