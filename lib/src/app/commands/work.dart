import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../fleet_backend.dart';
import '../fleet_model.dart';
import '../hand_in.dart';
import '../machine_functions.dart';
import '../machines.dart';
import '../narrowing.dart';
import '../plan_chat.dart' show isPlansChat;
import '../session.dart';
import '../task_certifying.dart';
import '../widening.dart';
import 'command.dart';

/// Leaves a view onto work without interrupting the work itself.
Command leaveWorkCommand(VoidCallback leave, {String? unavailable}) => Command(
  id: 'work.leave',
  label: 'Leave',
  group: 'Work',
  home: Home.openedView,
  run: leave,
  unavailable: unavailable,
);

/// Starts the watched task again as it stands, so that its agent reads the messages that wait.
Command restartRunCommand({required Task? task, required VoidCallback again, String? unavailable}) => Command(
  id: 'work.restartRun',
  label: task?.inboxWaiting == null ? 'Start again' : 'Start again, ${task!.inboxWaiting} messages wait',
  group: 'Work',
  home: Home.openedView,
  run: again,
  unavailable:
      unavailable ??
      (task == null
          ? 'the task has not been reported'
          : task.activity.name != 'ENDED'
          ? 'the agent has not ended'
          : task.inboxWaiting == null
          ? 'the machine has not reported waiting messages'
          : task.inboxWaiting! <= 0
          ? 'no messages wait'
          : null),
);

/// What can be done to one piece of work, wherever it is offered.
///
/// One builder for the row's own menu and for the finder, so an action cannot be offered in one
/// place and forgotten in the other. Actions that no backend method can perform stay in the list
/// **named and unavailable, with the reason** — an action that simply is not there reads as one
/// nobody thought of, rather than as one the daemon cannot do yet. Left out are the actions of a function the
/// machine says it does not offer.
List<Command> workCommands({
  required Task? task,
  required FleetModel? fleet,
  required Machine machine,
  required void Function(Task task) askToRemove,
  required void Function(Task task) askWhichLog,
  required void Function(Task task) openSession,
  required void Function(Machine machine, Task task) startTheRunAgain,
  required void Function(Task task) recreate,
  required void Function(Task task) nameTheWork,
  required void Function(Task task) widenTheWork,
  required void Function(Task task) enforceOnTheWork,
  required void Function(Task task) narrowTheWork,
  void Function(Machine machine, Task task)? openView,
  bool Function(Machine machine, Task task)? holdsView,
  void Function(Task task)? talkForTheWork,
  void Function(Task task)? roomOfTheWork,
  void Function(Task task)? tellTheWork,
  void Function(Task task)? handInTo,
  void Function(Task task)? takeBackFrom,
  void Function(Task task)? takeOutOf,
  String? Function(Task? task, FleetBackend? on)? whyNotTakeOut,
  void Function(Task task)? refreshFromItsSource,
  VoidCallback? unlockTheVault,
  void Function(Task task)? certifyAgain,
}) {
  const nothingSelected = 'no work is selected';
  final offline = notAnswering(fleet);
  return <Command>[
    Command(
      id: 'work.resume',
      label: task?.startAction == StartAction.create ? 'Start it' : 'Start it again',
      group: 'Work',
      home: Home.tileMenu,
      // The start of an unattended task is answered only once its run is over, so its run is shown meanwhile.
      run: () => task!.mode == Mode.unattended ? startTheRunAgain(machine, task) : fleet?.startAgain(task),
      // The machine says beforehand what Start would do, so a refusal is never found by pressing.
      unavailable: task == null
          ? nothingSelected
          : whyNotStart(task) ?? (fleet == null ? notWatchedYet : fleet.whyNotNamed(task)),
    ),
    // Offered where the refusal is, rather than reported as a failure: unlocking is the one thing
    // that helps a task whose tokens are in a locked vault.
    if (task != null && task.startAction == StartAction.needsVault)
      Command(
        id: 'work.unlock',
        label: 'Unlock the vault, so this can start',
        group: 'Work',
        home: Home.tileMenu,
        run: () => unlockTheVault?.call(),
        unavailable: unlockTheVault == null ? 'this machine cannot be unlocked from here' : offline,
      ),
    Command(
      id: 'work.stop',
      label: 'Stop it, keeping its workspace',
      group: 'Work',
      home: Home.tileMenu,
      run: () => fleet?.stopWork(task!.name),
      unavailable: task == null
          ? nothingSelected
          : task.running
          ? null
          : 'it is not running',
    ),
    Command(
      id: 'work.session',
      label: 'Work in it by hand',
      group: 'Work',
      home: Home.tileMenu,
      run: () => openSession(task!),
      // **Both reasons are answerable from the task itself**, so this is offered as unavailable
      // with the reason rather than offered and refused.
      unavailable: task == null ? nothingSelected : Sessions.whyNot(task, machine)?.words,
    ),
    // Only where the machine says that the task has one; a task that does not run shows nothing.
    if (task != null && task.running && task.viewOpen != null)
      Command(
        id: 'work.view',
        label: 'View',
        group: 'Work',
        home: Home.tileMenu,
        run: () => openView?.call(machine, task),
        unavailable: task.viewOpen! || (holdsView?.call(machine, task) ?? false)
            ? 'it is open'
            : Sessions.whyNot(task, machine)?.words,
      ),
    Command(
      id: 'work.log',
      label: 'Read one of its logs',
      group: 'Work',
      home: Home.tileMenu,
      run: () => askWhichLog(task!),
      unavailable: task == null ? nothingSelected : null,
    ),
    // What moved in the checkout or the remote it works from, brought to it without stopping it.
    Command(
      id: 'work.refresh',
      label: 'Bring it up to its source',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Run',
      run: () => refreshFromItsSource!(task!),
      unavailable: refreshFromItsSource == null
          ? 'not offered here'
          : task == null
          ? nothingSelected
          : null,
    ),
    Command(
      id: 'work.recreate',
      label: 'Recreate it, so it picks up a newly built environment',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Run',
      run: () => recreate(task!),
      // A stopped task is recreated as readily as a running one, and that is often when it is.
      unavailable: task == null ? nothingSelected : fleet?.whyNotRecreated(task),
    ),
    Command(
      id: 'work.certifyAgain',
      label: 'Certify it for another week',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Run',
      run: () => certifyAgain!(task!),
      unavailable: certifyAgain == null
          ? 'not offered here'
          : task == null
          ? nothingSelected
          : (machine.isLima ? machine.isHere : machine.needsATunnel) ||
                (machine.host.isEmpty && machine.socketPath == Backend.local().socketPath)
          ? whyNoCertifyAgain(task)
          : 'the command line reaches this computer or a host over ssh, and not this machine',
    ),
    // Straight into its inbox, where its agent reads: a person's own words, which never leave the
    // machine and so are neither signed nor filtered.
    Command(
      id: 'work.tell',
      label: 'Write to its agent',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Write and hand over',
      run: () => tellTheWork?.call(task!),
      unavailable: task == null
          ? nothingSelected
          : tellTheWork == null
          ? 'not offered here'
          : null,
    ),
    Command(
      id: 'work.handIn',
      label: 'Hand it a file from this computer',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Write and hand over',
      run: () => handInTo!(task!),
      unavailable: handInTo == null ? 'not offered here' : HandingIn.whyNot(task),
    ),
    Command(
      id: 'work.takeBack',
      label: 'Take back a file it was handed',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Write and hand over',
      run: () => takeBackFrom!(task!),
      unavailable: takeBackFrom == null ? 'not offered here' : HandingIn.whyNotTakeBack(task),
    ),
    Command(
      id: 'work.takeOut',
      label: 'Download a file out of it',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Write and hand over',
      insecure: true,
      run: () => takeOutOf!(task!),
      unavailable: takeOutOf == null || whyNotTakeOut == null
          ? 'not offered here'
          : whyNotTakeOut(task, fleet?.backend),
    ),
    Command(
      id: 'work.widen',
      label: 'Let this work reach something new',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'What it may reach',
      run: () => widenTheWork(task!),
      // Both refusals the daemon would give are knowable here, so they are said, not discovered.
      unavailable: Widening.whyNot(task),
    ),
    Command(
      id: 'work.narrow',
      label: 'Take something back from this work',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'What it may reach',
      run: () => narrowTheWork(task!),
      unavailable: Narrowing.whyNot(task),
    ),
    Command(
      id: 'work.enforcement',
      label: 'Change what this work does with a blocked connection',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'What it may reach',
      run: () => enforceOnTheWork(task!),
      unavailable: task == null
          ? nothingSelected
          : !task.running
          ? 'it is not running, and there is nothing to change'
          : null,
    ),
    Command(
      id: 'work.talk',
      label: 'Hold messages to a peer',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'What it may reach',
      run: () => talkForTheWork?.call(task!),
      unavailable: task == null
          ? nothingSelected
          : task.project.isEmpty
          ? 'nothing recorded which project it belongs to, and its project says whom it may talk to'
          : talkForTheWork == null
          ? 'not offered here'
          : null,
    ),
    // Absent for a task that talks in none.
    if (task != null && (task.conversation?.isNotEmpty ?? false))
      Command(
        id: 'work.room',
        label: isPlansChat(task.conversation) ? "Open its plan's chat" : 'Open chat',
        group: 'Work',
        home: Home.tileMenu,
        submenu: 'What it may reach',
        run: () => roomOfTheWork?.call(task),
        unavailable: task.project.isEmpty
            ? 'nothing recorded which project it belongs to'
            : roomOfTheWork == null
            ? 'not offered here'
            : offline,
      ),
    Command(
      id: 'work.label',
      label: task != null && task.label.isNotEmpty
          ? 'Change what this work reads as'
          : 'Give this work something to read by',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Name',
      run: () => nameTheWork(task!),
      unavailable: task == null ? nothingSelected : null,
    ),
    Command(
      id: 'work.rename',
      label: 'Rename it',
      group: 'Work',
      home: Home.tileMenu,
      submenu: 'Name',
      run: () {},
      unavailable: 'Porelo has no method for renaming work',
    ),
    Command(
      id: 'work.remove',
      label: 'Remove it',
      group: 'Work',
      home: Home.tileMenu,
      danger: true,
      run: () => askToRemove(task!),
      unavailable: task == null ? nothingSelected : null,
    ),
  ].servedBy(fleet).map((command) => command.unless(offline)).toList();
}

/// Unlocks the named machine using the same terminal path as a work tile.
Command unlockWaitingMessages(Machine machine, FleetModel? fleet, VoidCallback? unlock) => Command(
  id: 'messages.unlock/${machine.name}',
  label: 'Unlock the vault on ${machine.name}',
  group: 'Messages',
  home: Home.attentionRow,
  run: () => unlock?.call(),
  unavailable: unlock == null ? 'this machine cannot be unlocked from here' : notAnswering(fleet),
);

/// Repeats the read that listed held messages, on that row's machine.
Command askForHeldMessages(Machine machine, FleetModel? fleet) => Command(
  id: 'messages.ask/${machine.name}',
  label: 'Ask again',
  group: 'Messages',
  home: Home.attentionRow,
  run: () => unawaited(fleet?.mailboxes.refresh()),
  unavailable: notAnswering(fleet),
);

/// Reconnects now instead of waiting for the machine's next automatic attempt.
Command retrySilentMachine(Machine machine, FleetModel? fleet) => Command(
  id: 'machine.retry/${machine.name}',
  label: 'Try again now',
  group: 'Machines',
  home: Home.attentionRow,
  run: () => unawaited(fleet?.connect()),
  unavailable: fleet == null
      ? notWatchedYet
      // The window's own tries come every few seconds: the button stays as it is through them.
      : fleet.reachability == Reachability.connecting && !fleet.triedAgainOnItsOwn
      ? 'the machine is still connecting'
      : null,
);

/// Why nothing can be asked of a server prepared with no project.
const noProjectThere = 'no project yet: this server has no daemon until a project is put on it';

/// Why nothing can be done on a machine listed and not watched yet, as while it reconnects.
const notWatchedYet = 'the machine is not answering yet: it is being opened';

/// Why nothing that needs [fleet]'s machine can be done now, or null while it answers; [notWatchedYet] where it is
/// listed and not watched yet, and [noProjectThere] where it is a server with no project.
String? notAnswering(FleetModel? fleet) => fleet == null
    ? notWatchedYet
    : fleet.noProject
    ? noProjectThere
    : fleet.reachability == Reachability.connected
    ? null
    : 'the machine is not answering';

/// Starts work in the named repository, shared by its row's button and menu item. [carriedHere] false, where the
/// machine does not carry it, never starts: a start there is refused. [refused] is why the machine would refuse it
/// there now, as one it has not taken yet, or one of a project that waits for its token.
Command repositoryStartCommand({
  required String repository,
  required void Function(String)? onStart,
  String? unavailable,
  bool? carriedHere,
  String? refused,
}) => Command(
  id: 'start-in $repository',
  label: 'Start work in $repository',
  group: 'Work',
  home: Home.repositoryRow,
  unavailable: carriedHere == false
      ? 'This machine does not carry $repository, so work cannot start in it here.'
      : refused ?? unavailable ?? (onStart == null ? 'work cannot start in this project' : null),
  run: () => onStart?.call(repository),
);

/// *Give it my … token…* for [host], which waits for it for [project]: offered beside every place that says so, to the
/// Machine Admin who can give it; [hidden] for anyone else. [busy] says, when asked, why it cannot run now, as while
/// the token is being given there already.
Command giveTokenCommand({
  required String host,
  required String project,
  required String forge,
  required void Function(String host)? give,
  String? Function()? busy,
  bool hidden = false,
}) => Command(
  id: 'giveToken/$host/$project',
  label: 'Give $host my $forge token…',
  group: 'Organization',
  home: Home.organizationRow,
  hidden: hidden,
  unavailable: give == null ? 'The token cannot be given from here.' : null,
  unavailableNow: busy,
  run: () => give?.call(host),
);

/// Why work cannot start in [project] on [host], which waits as [waits] says; null where it does not wait.
String? waitsWhyNot({required String host, required String project, required String? waits}) =>
    waits == null ? null : '$host $waits, and takes no repository of $project before then.';

/// Why `Start` would refuse [task], in words, or null when it would start it.
String? whyNotStart(Task task) {
  final detail = task.startDetail;
  // The list never names the start that runs an ended agent again in a container still up: it says it is running.
  final ended = task.mode == Mode.unattended && task.activity == Activity.ended;
  return switch (task.startAction) {
    StartAction.create || StartAction.resume => null,
    StartAction.running => ended ? null : 'it is already running',
    StartAction.needsVault => 'the vault is locked; unlock it and this can start',
    StartAction.supersededName =>
      'its name is from before one container per task, so it can '
          'only be removed${detail.isEmpty ? '' : ' (it belonged to $detail)'}',
    StartAction.notReady => detail.isEmpty ? 'its project is not ready' : 'its project is not ready: $detail',
    // The machine's own words carry the recovery, which is the one thing worth reading here.
    StartAction.predatesRestart =>
      detail.isEmpty ? 'it was started before this machine restarted, so it can only be recovered and removed' : detail,
    // A daemon too old to say, or a value this build does not know: the runtime's answer decides.
    _ => task.running && !ended ? 'it is already running' : null,
  };
}
