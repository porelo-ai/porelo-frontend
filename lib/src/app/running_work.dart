import 'dart:async';

import 'package:porelo_block/porelo_block.dart' show BlockRefusal;
import 'package:porelo_frontend/client.dart';

import 'connections.dart' show onTheMachine;
import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'gate.dart';
import 'hand_in.dart';
import 'lost_contact.dart';
import 'machines.dart';
import 'mailboxes.dart';
import 'narrowing.dart';
import 'shell_model.dart';
import 'start_refusals.dart' show TaskCalled;
import 'start_terminals.dart' show StartTerminal;
import 'take_out.dart';
import 'tell_words.dart';
import 'widening.dart';

/// Shows whom [Task] may talk to, as the window does, where each peer can be held.
typedef ShowPeers = Future<void> Function({
  required FleetBackend backend,
  required Task task,
  required Mailboxes mailboxes,
  required Set<String> sameProject,
  required TaskCalled called,
});

/// Shows what [Narrowing] or [Widening] has worked out, and takes what the person chooses.
typedef ShowChange<T> = Future<void> Function(
  T change, {
  required void Function() onConsider,
  required void Function() onApply,
});

/// What a person does with running work from the window, on the machine acted on: how it treats a blocked connection,
/// its plan's chat, whom it talks to, a file handed in or taken back, a refresh from its source, words for its inbox, a
/// name taken back or let in, and a waiting push looked at. Each runs its steps, in their order and under their rules,
/// and shows and asks only through what it is given.
class RunningWork {
  /// Constructor taking what the flows read and keep, and the window's ways to ask, to show and to say.
  RunningWork({
    required this.machines,
    required this.shell,
    required this.gate,
    required this.narrowing,
    required this.widening,
    required this.handing,
    required this.handIns,
    required this.takingOut,
    required this.askWhichFileToTakeOut,
    required this.chooseWhereToSave,
    required this.notWatchedYet,
    required this.open,
    required this.pickAFile,
    required this.askHowToEnforce,
    required this.whatEnforcementDid,
    required this.openTheChat,
    required this.showPeers,
    required this.askWhichFileToTakeBack,
    required this.askWordsForTheInbox,
    required this.showNarrowing,
    required this.showWidening,
    required this.terminal,
    required this.askToStartTheRefusedKeyCommand,
  });

  /// The machines watched; the one acted on is their current one, read anew at every step.
  final Machines machines;

  /// Where the window is, which a waiting push looked at is opened on.
  final ShellModel shell;

  /// What is waiting at the gate of the project being looked at.
  final Gate gate;

  /// What is being taken back from running work.
  final Narrowing narrowing;

  /// What running work is being let reach.
  final Widening widening;

  /// A file being handed to work, and the last one's outcome.
  final HandingIn handing;

  /// What the open work's name has been handed.
  final HandInRecord handIns;

  /// A file being taken out of work.
  final TakingOut takingOut;

  /// Reminds of the risk and asks for the file, which the download then begins; false where the person went back before
  /// its first part came.
  final Future<bool> Function(Task task, FleetBackend backend, FileDownload download) askWhichFileToTakeOut;

  /// Asks where a file proposed under a name is saved and whether one standing there is replaced; null where the person
  /// put it away, or where it is not wanted any more.
  final Future<SavePlace?> Function(String suggestedName, {required bool Function() wanted}) chooseWhereToSave;

  /// Says [Machine] (the one acted on where none is named) is not watched yet, so nothing is done on it.
  final void Function([Machine? machine]) notWatchedYet;

  /// Whether the window is still open.
  final bool Function() open;

  /// Asks for a file on this computer; null where none was chosen.
  final Future<String?> Function({String? title}) pickAFile;

  /// Asks how [Task] treats a blocked connection now; answers the name chosen, null where none was.
  final Future<String?> Function(Task task) askHowToEnforce;

  /// What came of the change of enforcement, in words for the task of that name.
  final String Function(ClearanceSet said, String task) whatEnforcementDid;

  /// Opens the chat of [Task]'s plan on [Machine].
  final void Function(Machine machine, Task task) openTheChat;

  /// Shows whom a task may talk to.
  final ShowPeers showPeers;

  /// Asks which of the files to take back from [Task]; answers its name, null where none was chosen.
  final Future<String?> Function(Task task, List<HandedFile> files) askWhichFileToTakeBack;

  /// Asks for the words to write into the inbox of [Task]; null where none were given.
  final Future<String?> Function(Task task) askWordsForTheInbox;

  /// Shows the narrowing of a name.
  final ShowChange<Narrowing> showNarrowing;

  /// Shows the widening of a scope.
  final ShowChange<Widening> showWidening;

  /// How a terminal on a machine is run.
  final StartTerminal terminal;

  /// Shows the command, which the refusal of a key names, and asks whether to run it in a terminal on [Machine].
  final Future<bool?> Function(Machine machine, List<String> command) askToStartTheRefusedKeyCommand;

  /// What is on the machine acted on while it is watched, as it is at the moment asked.
  FleetModel? get _fleet => machines.watching(machines.current);

  /// Changes what running work does with a blocked connection. **It opens nothing.**
  Future<void> enforce() async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final task = fleet.selectedTask;
    if (task == null) return;
    final chosen = await askHowToEnforce(task);
    if (chosen == null || !open()) return;
    final said = await fleet.backend.setClearance(task.name, chosen);
    // Refreshed first, then said: a refresh announces itself.
    await fleet.refresh();
    fleet.say(whatEnforcementDid(said, task.shown));
  }

  /// Opens the chat of [task]'s plan, on the machine acted on.
  void room(Task task) {
    if (_fleet == null) return notWatchedYet();
    openTheChat(machines.current, task);
  }

  /// Shows whom the work may talk to, on its own machine, where each peer can be held.
  void talk(Task task) {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    unawaited(
      showPeers(
        backend: fleet.backend,
        task: task,
        mailboxes: fleet.mailboxes,
        sameProject: <String>{
          for (final each in fleet.tasks)
            if (each.project == task.project) each.name,
        },
        called: fleet.calledIn(task.project),
      ),
    );
  }

  /// Hands a file chosen on this computer to running work, in parts, and says what came of it.
  Future<void> handIn(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final path = await pickAFile(title: 'A file to hand to ${task.shown}');
    if (path == null || !open()) return;
    final backend = fleet.backend;
    await handing.give(backend, task, path);
    if (!open()) return;
    fleet.say(handing.said ?? '');
    unawaited(handIns.look(backend, task.name));
  }

  /// Brings [task]'s repository at the gate up to its source, and says what moved and whether its
  /// agent was told.
  Future<void> refreshFromItsSource(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    String said;
    try {
      said = (await fleet.backend.refreshTask(task.name)).wordsFor(task.shown);
    } on DaemonRefusal catch (refusal) {
      said = '${task.shown} was not brought up to its source: ${refusal.name}.';
    } on Disconnected catch (lost) {
      said = lostContact(lost);
    } on FeatureNotSupported catch (older) {
      said = '$older';
    }
    if (open()) fleet.say(said);
  }

  /// Takes back a file the work was handed, chosen from what it holds.
  Future<void> takeBack(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final name = await askWhichFileToTakeBack(task, task.files ?? const <HandedFile>[]);
    if (name == null || !open()) return;
    final backend = fleet.backend;
    await handing.takeBack(backend, task, name);
    if (!open()) return;
    fleet.say(handing.said ?? '');
    unawaited(handIns.look(backend, task.name));
  }

  /// Downloads a file out of [task] to where the person chooses, after the reminder, and says what came of it.
  Future<void> takeOut(Task task) async {
    // Another machine may be selected at any moment from here on: the download stays with this one.
    final machine = machines.current;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet();
    final backend = fleet.backend;
    if (takingOut.whyNot(task, backend) != null) return;
    bool still() => open() && identical(machines.watching(machine), fleet);
    final going = takingOut.of(
      backend,
      task,
      still: still,
      runNow: () => fleet.tasks.where((each) => each.name == task.name).firstOrNull?.run,
    );
    SavePlace? place;
    String? why;
    try {
      if (await askWhichFileToTakeOut(task, backend, going) && still()) {
        place = await chooseWhereToSave(going.name, wanted: still);
      }
    } on BlockRefusal catch (refusal) {
      why = 'Not saved: ${refusal.words}';
    } finally {
      // Put away at any point, it keeps no other download out.
      if (place == null || !still()) going.giveUp();
    }
    if (!still()) return;
    if (place != null) why = await going.save(place);
    if (why != null && still()) fleet.say(why);
  }

  /// A person's own words straight into the work's inbox, where its agent reads them.
  Future<void> tell(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final words = await askWordsForTheInbox(task);
    if (words == null || words.isEmpty || !open()) return;
    try {
      await fleet.backend.tell(task.name, words);
      fleet.say('Written into the inbox of ${task.shown}. Its agent reads it there.');
    } on DaemonRefusal catch (refusal) {
      fleet.say(tellRefusalWords(task.shown, refusal));
    } on Disconnected catch (ex) {
      fleet.say(
        ex is UnreadableAnswer
            ? '${lostContact(ex)}. Whether it was written is not known.'
            : 'Lost contact before it was written: ${ex.message}',
      );
    }
  }

  /// Takes a name back from work that is already running, previewed every time.
  Future<void> narrow() async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final task = fleet.selectedTask;
    if (task == null) return;
    narrowing.open(task);
    await showNarrowing(
      narrowing,
      onConsider: () => narrowing.consider(fleet.backend),
      onApply: () => narrowing.apply(fleet.backend),
    );
    final said = narrowing.words;
    if (said.isNotEmpty) fleet.say(said);
    narrowing.close();
  }

  /// Lets the selected work reach something it could not reach before.
  Future<void> widen() async {
    final fleet = _fleet;
    if (fleet == null) return notWatchedYet();
    final task = fleet.selectedTask;
    if (task == null) return;
    widening.open(task);
    await showWidening(
      widening,
      onConsider: () => widening.consider(fleet.backend),
      onApply: () => widening.apply(fleet.backend),
    );
    widening.close();
  }

  /// Opens one waiting push, and reads what it contains.
  Future<void> look(PendingPush push, {Machine? on}) async {
    final fleet = machines.watching(on ?? machines.current);
    if (fleet == null) return notWatchedYet(on ?? machines.current);
    shell.openReview();
    await gate.look(fleet.backend, push);
  }

  /// Opens the review of the push [work] has waiting on [on], or that project's gate where none of it waits any more.
  Future<void> reviewOf(Task work, {Machine? on}) async {
    final machine = on ?? machines.current;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    final project = fleet.projectOf(work);
    if (project == null) return;
    // A review acts on the machine selected, so it is the work's own before anything of it is shown.
    machines.select(machine);
    shell.openGate();
    await gate.lookAt(fleet.backend, project);
    if (!open() || !machines.all.contains(machine) || gate.project?.name != project.name) return;
    final push = gate.waiting
        .where((each) => each.name == work.task && project.waitsWhere(each.repository, work))
        .firstOrNull;
    // The gate shown says what could not be read; whether the work waits there is then not known.
    if (push == null && gate.problem != null) return;
    if (push == null) return fleet.say('The work of ${work.shown} no longer waits for review.');
    await look(push, on: machine);
  }

  /// Opens a terminal on [on] (the machine acted on where none is named) with what the refusal of a key names to run,
  /// shown first and started only when the person says so; then reads the keys again.
  Future<void> refusedKeyInATerminal({Machine? on}) async {
    final refused = gate.keyRefused?.refused;
    final machine = on ?? machines.current;
    final fleet = machines.watching(machine);
    if (fleet == null) return notWatchedYet(machine);
    if (refused == null || refused.command.isEmpty) return;
    final command = onTheMachine(machine, refused.command, terminal: true);
    if (command == null) {
      fleet.say('${machine.name} is not a machine a terminal is opened on from here.');
      return;
    }
    final start = await askToStartTheRefusedKeyCommand(machine, refused.command);
    if (start != true || !open()) return;
    await terminal(
      title: 'On ${machine.name}',
      explanation: 'It runs on the machine. Nothing it shows goes through this program.',
      machine: machine,
      command: command,
    );
    if (!open() || !machines.all.contains(machine)) return;
    await gate.readKeys(fleet.backend);
  }
}
