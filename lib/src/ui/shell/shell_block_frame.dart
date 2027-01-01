import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show BlockAgents, BlockRefusal, BlockSignIn, BlockTask, BlockWizardStep;
import 'package:porelo_frontend/client.dart';

import '../../app/agent_sign_in.dart' show SigningIn;
import '../../app/block_host.dart' show BlockFrame;
import '../../app/block_panels.dart';
import '../../app/chosen_path.dart';
import '../../app/fleet_model.dart';
import '../../app/links.dart' as links;
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../../app/shown_text.dart' show lineWhole;
import '../../app/take_out.dart' show SavePlace;
import '../../app/this_computer.dart';
import '../../app/window_log.dart' show windowLog;
import '../block_shell.dart';
import '../block_sign_in.dart';
import '../organization_access_dialogs.dart';
import '../pick_a_file.dart' show fileDialogStands, oneFileDialog;
import '../shell_services.dart';
import '../sign_in_dialog.dart';
import '../unlock_terminal.dart';
import '../tokens.dart' show Sizes;
import '../work_page.dart';

/// What this frame does for the building blocks.
class ShellBlockFrame implements BlockFrame {
  /// Constructor taking the shell's work view and, each read when asked, whether it is mounted, its services and
  /// context, and the things the blocks ask it to do.
  ShellBlockFrame({
    required this.mounted,
    required this.services,
    required this.context,
    required this.workView,
    required this.openPageMachine,
    required this.beforeNavigation,
    required this.notWatchedYet,
    required this.openWork,
    required this.openSessionOn,
    required this.unlockMachine,
    required this.signInOn,
    required this.openNeedsYouRow,
    required this.sayOn,
    required this.openChat,
    required this.showConsoleIn,
    required this.closeConsoleIn,
    required this.isInNoOrganization,
    this.handOn,
  });

  /// Whether the shell is still mounted.
  final bool Function() mounted;

  /// The services the shell was given.
  final ShellServices Function() services;

  /// The shell's context.
  final BuildContext Function() context;

  /// How the work page was left.
  final WorkView workView;

  /// Opens the page of a machine.
  final void Function(Machine machine) openPageMachine;

  /// Asks the block whose page is shown before anything but another place of it takes its place.
  final bool Function(Section destination, VoidCallback resume) beforeNavigation;

  /// Says that nothing was done on a machine because it is not watched yet.
  final void Function(Machine machine) notWatchedYet;

  /// Opens the work page.
  final void Function() openWork;

  /// Opens a session on a task.
  final void Function(Task task, {Machine? on}) openSessionOn;

  /// Unlocks the vault of a machine.
  final Future<void> Function(Machine machine) unlockMachine;

  /// Puts a sign-in on a machine: its name, how it is reached and the terminal there.
  final SigningIn Function(SigningIn signIn, Machine machine) signInOn;

  /// Opens Needs you at a row.
  final void Function(String? row) openNeedsYouRow;

  /// Says words in the status line of a machine.
  final void Function(String words, {Machine? on}) sayOn;

  /// Opens a conversation of a project on a machine in the person's own chat client, or tells the person why not.
  final Future<void> Function(Machine machine, String project, String conversation) openChat;

  /// Shows a task's console in the side panel, or says why not.
  final void Function(Machine? machine, BlockTask task, String agent) showConsoleIn;

  /// Closes the side panel while it shows a task.
  final void Function(BlockTask task) closeConsoleIn;

  /// Whether a project on a machine is surely in no organization.
  final Future<bool> Function(Machine machine, String project) isInNoOrganization;

  @override
  Future<bool> inNoOrganization(Machine machine, String project) => isInNoOrganization(machine, project);

  @override
  void showConsole(Machine? machine, BlockTask task, String agent) => showConsoleIn(machine, task, agent);

  @override
  void closeConsole(BlockTask task) => closeConsoleIn(task);

  /// This window has terminal sessions, so it shows a task's console.
  @override
  bool get canShowConsole => true;

  /// Hands the person's token for a forge's https origin on to this computer's vault, asking them in [context]; by
  /// default through this computer's own Porelo.
  final Future<void> Function(BuildContext context, String origin)? handOn;

  Future<void> _handOnHere(BuildContext context, String origin) =>
      prepareForgeForBlock(context, origin, open: services().sessions.openTerminal);

  @override
  void openMachine(Machine machine, {MachineSection? section}) {
    if (section == null) return openPageMachine(machine);
    final machines = services().machines;
    if (machines.all.contains(machine)) machines.select(machine);
    services().shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: section));
  }

  @override
  Future<void> openConversation(Machine machine, String project, String conversation) =>
      openChat(machine, project, conversation);

  @override
  void openTask(Machine machine, BlockTask task) {
    if (!beforeNavigation(Section.work, () => openTask(machine, task))) return;
    final fleet = services().machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    services().machines.select(machine);
    fleet
      ..selectProject(task.project)
      ..selectTask(task.name);
    services().shell.goTo(Section.work);
    openWork();
  }

  @override
  void openTerminal(Machine machine, BlockTask task, {required bool startedNow}) {
    if (!beforeNavigation(Section.work, () => openTerminal(machine, task, startedNow: startedNow))) return;
    final fleet = services().machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    final listed = fleet.tasks.where((each) => each.project == task.project && each.name == task.name).firstOrNull;
    if (listed == null) {
      unawaited(_openOnceListed(machine, fleet, task));
      return;
    }
    // One that is over has no terminal, and *Running* would show another task's in its place.
    if (!listed.running) {
      sayOn('${listed.shown} does not run on ${machine.name}, so its terminal was not opened.', on: machine);
      return openTask(machine, task);
    }
    if (startedNow) {
      workView.rememberStarted(machine.name, [listed], observed: fleet.tasks);
      workView.showNewTerminal(machine.name, listed);
    }
    openSessionOn(listed, on: machine);
  }

  /// A task just started stands before the list is pushed: it is read once more, and one still missing is said.
  Future<void> _openOnceListed(Machine machine, FleetModel fleet, BlockTask task) async {
    final from = services().shell.place;
    try {
      await fleet.refresh(quietly: true);
    } on Exception catch (error) {
      // Said below as not listed, with nothing opened.
      windowLog.warn(
        'The tasks could not be read to open a terminal: $error',
        machine: machine.name,
        sent: 'The tasks could not be read to open a terminal.',
        error: error,
      );
    }
    if (!mounted() || !identical(services().machines.watching(machine), fleet)) return;
    if (!fleet.tasks.any((each) => each.project == task.project && each.name == task.name)) {
      return sayOn(
        '${machine.name} does not list ${fleet.shownOf(task.name)} yet, so its terminal was not opened.',
        on: machine,
      );
    }
    // Whoever went on to another page meanwhile stays there.
    if (services().shell.place != from) return;
    openTerminal(machine, task, startedNow: true);
  }

  @override
  Future<BlockAgents> agents(Machine machine) async {
    final fleet = services().machines.watching(machine);
    if (fleet == null) {
      throw BlockRefusal('NotWatchedYet', '${machine.name} is not answering yet: it is being opened.');
    }
    final machines = services().machines;
    return blockAgentsOn(fleet.backend, machine, on: () => machines.watching(machine)?.backend, machines: machines);
  }

  @override
  BlockSignIn signIn(Machine machine) => AgentSignInForBlock(
    signInOn(SigningIn(), machine),
    machines: services().machines,
    on: () => services().machines.watching(machine)?.backend,
    left: (words) {
      if (mounted()) sayOn(words, on: machine);
    },
  );

  @override
  Future<bool> openSignIn(Machine machine, String agent, String? label) async {
    final backend = services().machines.watching(machine)?.backend;
    if (backend == null) {
      throw BlockRefusal('NotWatchedYet', '${machine.name} is not answering yet: it is being opened.');
    }
    if (!mounted()) return false;
    return signInOver(
      context(),
      signInOn(SigningIn(), machine),
      backend,
      agent: agent,
      label: label ?? '',
      left: (words) {
        if (mounted()) sayOn(words, on: machine);
      },
    );
  }

  @override
  Future<bool> unlockVaultHere() async =>
      _poreloHere('No vault was opened') &&
      await openedVaultHere(() => unlockMachine(Machine.local()), isThisComputersVaultOpen);

  /// Whether this computer has a Porelo of its own; where not, [what] is logged with why.
  bool _poreloHere(String what) {
    if (services().machines.poreloIsInstalledHere) return true;
    windowLog.warn('$what: $noPoreloHere', sent: 'A block asked for the Porelo this computer does not have.');
    return false;
  }

  @override
  Future<bool> handOnForgeTokenHere(String origin) async {
    if (!mounted() || !_poreloHere('No forge token was handed on')) return false;
    final String host;
    try {
      host = blockForgeHost(origin);
    } on OrganizationRefused catch (refused) {
      windowLog.warn(
        'No forge token was handed on: ${refused.words}',
        sent: 'No forge token was handed on.',
        error: refused,
      );
      return false;
    }
    try {
      await (handOn ?? _handOnHere)(context(), 'https://$host');
      return true;
    } on OrganizationRefused catch (refused) {
      windowLog.warn(
        'No token for $host was handed on: ${refused.words}',
        sent: 'No forge token was handed on.',
        error: refused,
      );
      return false;
    } on Exception catch (error) {
      windowLog.warn(
        'No token for $host was handed on: the hand-on could not be confirmed.',
        sent: 'Whether a forge token was handed on could not be told.',
        error: error,
      );
      return false;
    }
  }

  @override
  Future<bool> wizard(
    String block,
    BuildContext context, {
    required String title,
    required List<BlockWizardStep> steps,
    required Listenable changes,
    required String Function() startLabel,
    required Future<bool> Function() start,
    required bool Function() canCancel,
    String Function()? head,
    WidgetBuilder? lead,
  }) => showBlockWizard(
    context,
    blocks: services().blocks!.blocks,
    id: block,
    title: title,
    steps: steps,
    changes: changes,
    startLabel: startLabel,
    start: start,
    canCancel: canCancel,
    head: head,
    lead: lead,
  );

  @override
  Future<void> terminalHere(String? typedLine, {String? title, String? explanation}) async {
    final shell = loginShell();
    await runInATerminal(
      context(),
      key: const Key('block-terminal'),
      title: title ?? 'Terminal on this computer',
      explanation:
          explanation ??
          (typedLine == null
              ? 'A terminal of your own account on this computer.'
              : 'A command is typed in below and not run. Read it, then press Enter to run it.'),
      machine: Machine.local(),
      command: [shell],
      open: services().sessions.openTerminal,
      typedIn: typedLine,
      stillWorking: 'The terminal stays open until you close it.',
      cancel: 'Close the terminal',
    );
  }

  @override
  Future<void> terminalOn(
    Machine machine,
    List<String> command,
    String? typedLine, {
    String? title,
    String? explanation,
  }) async {
    await runInATerminal(
      context(),
      key: const Key('block-terminal'),
      title: title ?? 'Terminal on ${machine.name}',
      explanation:
          explanation ??
          (typedLine == null
              ? 'A terminal of your own account on ${machine.name}.'
              : 'A command is typed in below and not run. Read it, then press Enter to run it.'),
      machine: machine,
      command: command,
      open: services().sessions.openTerminal,
      typedIn: typedLine,
      stillWorking: 'The terminal stays open until you close it.',
      cancel: 'Close the terminal',
    );
  }

  @override
  Future<String?> chooseDirectory(String? initial) async {
    _refuseBesideAnother();
    return pickABlocksDirectory(initialDirectory: initial);
  }

  @override
  Future<String?> chooseFile() => _asked(() async {
    final path = await openABlocksFile();
    if (path == null) return null;
    refuseUnlessAFile(path);
    return path;
  });

  @override
  Future<String?> chooseSaveLocation(String suggestedName, {required bool Function() wanted}) async =>
      (await chooseSavePlace(suggestedName, wanted: wanted))?.path;

  /// Asks where a file proposed as [suggestedName] is saved, and for a place where one stands whether it is replaced;
  /// null where the person put either away, or where it is not [wanted] any more.
  Future<SavePlace?> chooseSavePlace(String suggestedName, {required bool Function() wanted}) => _asked(() async {
    final path = await placeABlocksFile(suggestedName: suggestedName);
    if (path == null) return null;
    if (!wouldReplaceAFile(path)) return (path: path, replace: false);
    if (!wanted() || !mounted()) return null;
    return await _replaces(path) ? (path: path, replace: true) : null;
  });

  static void _refuseBesideAnother() {
    if (fileDialogStands) throw const BlockRefusal('DialogOpen', 'Another file dialog is open.');
  }

  /// Runs [ask] as the window's one file dialog, its question about a file that stands there included; a dialog the
  /// desktop could not open is said to the block in words.
  Future<T?> _asked<T>(Future<T?> Function() ask) async {
    _refuseBesideAnother();
    try {
      return await oneFileDialog(ask);
    } on BlockRefusal {
      rethrow;
    } on Exception catch (error) {
      windowLog.warn('The file dialog failed: $error', sent: 'A file dialog failed.', error: error);
      throw BlockRefusal('DialogFailed', 'The file dialog failed: $error');
    }
  }

  /// Whether the person has the file at [path] replaced; Cancel holds the focus first.
  Future<bool> _replaces(String path) async =>
      await showDialog<bool>(
        context: context(),
        builder: (context) => AlertDialog(
          title: const Text('Replace it?'),
          content: SizedBox(
            width: Sizes.dialogSmall,
            child: Text('${lineWhole(path)} is there already. Replacing it loses what it holds now.'),
          ),
          actions: [
            TextButton(autofocus: true, onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(
              key: const Key('replace-file'),
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Replace it'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Future<void> openLink(Uri address) => links.openLink(address);

  @override
  void openNeedsYou(String block, String? panel) =>
      openNeedsYouRow(panel == null ? null : BlockPanels.rowId(block, panel));

  @override
  void say(String words, Machine? machine) => sayOn(words, on: machine);
}
