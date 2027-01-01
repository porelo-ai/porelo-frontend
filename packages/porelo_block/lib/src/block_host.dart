import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'block_starts.dart';
import 'block_types.dart';

/// What the window does for a block. It notifies its listeners when [place] changes.
///
/// Every `machine` is a [BlockMachine.id]; a call for a machine no longer listed throws a [BlockRefusal] and is never
/// made on another one. A call the window does not offer throws a [BlockRefusal] whose [BlockRefusal.notOffered] is
/// true; it never answers as if it had been done. [showConsole] and [closeConsole] are the exceptions: they never
/// throw, and the window says itself why a console did not open.
abstract interface class BlockHost implements Listenable {
  /// The machines the window lists.
  ValueListenable<List<BlockMachine>> get machines;

  /// The tasks [machine] lists, null while they have not been read: never an empty list in their place.
  ValueListenable<List<BlockTaskRow>?> tasks(String machine);

  /// The tasks [machine] lists, read afresh.
  Future<List<BlockTaskRow>> readTasks(String machine);

  /// The starts [machine] lists, whoever began them, null while it has not said: never an empty list in their place, for
  /// a machine that cannot say neither. A start leaves the list once its task is among [tasks].
  ValueListenable<List<BlockStart>?> starts(String machine);

  /// Stops the start [id] of [machine], and never another one; one that is over already is no error. Throws a
  /// [BlockRefusal] where the machine refused, whose [BlockRefusal.notOffered] is true where it cannot stop one.
  Future<void> stopStart(String machine, String id);

  /// Gives the window every start of [machine] this block holds back or had refused, in all its projects, for the page
  /// *Tasks*; each call replaces the one before.
  void holdStarts(String machine, List<BlockHeldStart> starts);

  /// The name of the project chosen in the window on the machine it shows, or null where none is.
  ValueListenable<String?> get chosenProject;

  /// Why [machine] cannot start a task in no repository ([discussion]) or in one, in words, or null where it can.
  Future<String?> whyNotStart(String machine, {bool discussion = false});

  /// Runs [argv] on [machine] as the person's account there. Throws a [BlockRefusal] whose [BlockRefusal.notOffered]
  /// is true where this window cannot run a command on [machine].
  Future<BlockRun> run(String machine, List<String> argv);

  /// Opens a terminal on [machine] as the person's account there, with [typedLine] typed and not sent, headed [title]
  /// and told of by [explanation], or in the window's own words; ends once the person closed it, never with what ran in
  /// it. Throws a [BlockRefusal] whose [BlockRefusal.notOffered] is true where this window cannot open one on [machine].
  Future<void> terminal(String machine, {String? typedLine, String? title, String? explanation});

  /// This account's runtime directory, or null where there is none.
  String? get runtimeDirectory;

  /// Opens the window's own page of [machine], or with [section] `installation` its *Installation* entry; another
  /// section is refused with `NoSection`.
  void openMachine(String machine, {String? section});

  /// Opens [task]'s page.
  void openTask(BlockTask task);

  /// Opens [task]'s terminal; [startedNow] also for a task the machine does not list yet.
  void openTerminal(BlockTask task, {bool startedNow = false});

  /// Why [task] cannot be opened now, or null when it can.
  String? whyNotOpen(BlockTask task);

  /// Whether this window can show a task's console beside a block's page at all; a block hides what would ask for one
  /// where it cannot.
  bool get canShowConsole;

  /// Shows the live console of [task], the terminal of its [agent], in the window's side panel beside the block's page,
  /// or that task in the panel already open; returns at once. The panel and its failures are the window's: where the
  /// console cannot open, the window says why and nothing is thrown. Called for the task already shown, it changes
  /// nothing but moves the keyboard to the panel.
  void showConsole(BlockTask task, String agent);

  /// Closes the side panel while it shows [task]; for another task, or with no panel open, does nothing. Never refused.
  void closeConsole(BlockTask task);

  /// The agents a start on [machine] may choose.
  Future<BlockAgents> agents(String machine);

  /// The window's sign-in on [machine] for the agent a page there chooses, shown in that page; the page follows its
  /// choice with [BlockSignIn.follow] and disposes it once it closes.
  BlockSignIn signIn(String machine);

  /// Opens the window's sign-in of [agent] on [machine] over the page, called [label] for the person; ends once it is
  /// closed, and answers whether the agent is signed in then.
  Future<bool> openSignIn(String machine, String agent, {String? label});

  /// What a start [machine] refused says to the person: what is wrong and what they can do. [name] and [parameters] are
  /// the machine's own, [detail] its words where it gave any, and [agentLabel] the refused agent's name in words where
  /// the block knows it. It never throws, for a machine no longer listed neither.
  String refusedStartWords(
    String machine,
    String name, {
    Map<String, Object?> parameters = const {},
    String? detail,
    String? agentLabel,
  });

  /// Opens the window's unlock of the vault on [machine]; answers whether the vault stands open now.
  Future<bool> unlockVault(String machine);

  /// Puts the person's token for [origin], a forge's https origin, into the vault of [machine]; answers whether it
  /// stands there now.
  Future<bool> handOnForgeToken(String machine, String origin);

  /// Shows [steps] and a review in the window's wizard, redrawn on each of [changes]; its last button reads
  /// [startLabel], runs [start] and closes when that answers true. Answers whether it was started. [head] is the line
  /// under the title that says what the work is, and [lead] what the block draws above the rows of the last page; a
  /// wizard without them is drawn as before, and a window may take them without drawing them.
  Future<bool> wizard(
    BuildContext context, {
    required String title,
    required List<BlockWizardStep> steps,
    required Listenable changes,
    required String Function() startLabel,
    required Future<bool> Function() start,
    required bool Function() canCancel,
    String Function()? head,
    WidgetBuilder? lead,
  });

  /// Holds a way open from this computer to [service] on [machine], as the window chooses to reach it. Throws a
  /// [BlockConnectRefused] where the machine refused, [BlockConnectFailure.wrongUse] before anything is asked where
  /// [BlockService.check] refuses the service, and a [BlockRefusal] whose [BlockRefusal.notOffered] is true where this
  /// window cannot connect at all.
  Future<BlockConnection> connect(String machine, BlockService service);

  /// Opens [conversation] of [project] on [machine] in the person's own chat client, signed in to that machine. Ends
  /// once the client was started at its room, the person left the question for their name, or they closed the window's
  /// dialog that says why the chat was not opened; which of these it was is not said, and a block says nothing of it.
  /// Throws a [BlockRefusal] only where nothing was tried: [BlockConversation.check] refuses the names, [machine] is
  /// none of this window's, or no window is on screen.
  Future<void> openConversation(String machine, String project, String conversation);

  /// Has the person certify keys for [purpose] in [project] of [machine], valid until [until]: the machine's stock
  /// makes them and they never leave it. [count] is the number of unused keys the plan's stock is to hold, never a
  /// number to add: the same count again makes nothing. [purpose] is passed on unread. [release] says what the press
  /// releases; its purpose, tasks and end are [purpose], [count] and [until], and the window signs its
  /// [BlockRelease.value] into each key. Tells each step and ends with [BlockCertified]. Ends with a
  /// [BlockCertifyRefused] where it was refused, [BlockCertifyFailure.wrongUse] before anyone is asked where
  /// [BlockCertifyOrder.check] refuses the order, [BlockCertifyFailure.tooLong] before anyone is asked where [until] is
  /// later than [latestReleaseEnd], which is never shortened, and with a [BlockRefusal] whose [BlockRefusal.notOffered]
  /// is true where this window cannot certify at all.
  Stream<BlockCertifyEvent> certify(
    String machine,
    String project,
    String purpose,
    int count,
    DateTime until, {
    required BlockRelease release,
  });

  /// Has the person certify [task], which stands already, anew until [until], so that what goes on in it may push. Done
  /// means that its certificate holds: one that has not ended is left as it is, whatever its end and its machine, and
  /// so is a task without one; nobody is asked then. Refused with a [BlockRefusal] whose words say why where its
  /// certificate has ended and it was not certified: as `TooLong` before anyone is asked where [until] is later than
  /// [latestReleaseEnd], which is never shortened, and with [BlockRefusal.notOffered] for a task on another machine than
  /// this computer.
  Future<void> certifyTask(BlockTask task, DateTime until);

  /// The latest end a release may have: now plus the certificate days of this account on this computer, or null while
  /// those are not known. Asks nobody and changes nothing.
  DateTime? latestReleaseEnd();

  /// The factors [machine] stretches the window's waits by.
  BlockLimits limits(String machine);

  /// Ends once the factors of this computer were asked for, or at once while its WSL distribution is stopped, since
  /// nothing gives them then; they hold as soon as it runs.
  Future<void> get limitsAsked;

  /// Asks the person for a directory of this computer, starting at [initial]; null where they chose none.
  /// Throws a [BlockRefusal] while another file dialog of the window is open.
  Future<String?> chooseDirectory({String? initial});

  /// Asks the person for a file of this computer to open; its absolute path, or null where they chose none or left the
  /// block's page meanwhile. Nothing of the file is read. Throws a [BlockRefusal] where this block's page is not on
  /// screen, another file dialog of the window is open or what was chosen is no file, and one whose
  /// [BlockRefusal.notOffered] is true where this window cannot ask at all.
  Future<String?> chooseFile();

  /// Asks the person where a new file called [suggestedName] goes; the absolute path they chose, or null as
  /// [chooseFile] answers it. Nothing is written. Where a file stands there already, the window has asked whether to
  /// replace it. Throws as [chooseFile] does, and before any dialog where `whyNotFileName` refuses the name.
  Future<String?> chooseSaveLocation(String suggestedName);

  /// Opens a web address in the person's browser.
  Future<void> openLink(Uri address);

  /// Where this block's page stands, or null while the window shows something else.
  BlockPlace? get place;

  /// Moves the window to [place] of this block, kept in the window's history.
  void go(BlockPlace place);

  /// Opens Needs you, at the panel of this block named [panel] where one is given.
  void openNeedsYou([String? panel]);

  /// What the block keeps over a restart of the window.
  BlockStore get store;

  /// Says [words] on the window's status line.
  void say(String words, {String? machine});

  /// Writes [words] into the window's log under the block's id.
  void log(BlockLogLevel level, String words, {String? machine});

  /// The level the window logs at.
  ValueListenable<BlockLogLevel> get logLevel;
}

/// A block's own kept values, text by key, apart from every other block's.
abstract interface class BlockStore {
  /// The value kept under [key], or null for none.
  String? read(String key);

  /// The most bytes a value may have in UTF-8: 4 MiB.
  static const most = 4 * 1024 * 1024;

  /// Keeps [value] under [key]; null removes it. Ends once it is on disk, and throws where it is not, or where the
  /// value is longer than [most], which changes nothing.
  Future<void> write(String key, String? value);
}
