import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'block_types.dart';

/// What the window does for a block. It notifies its listeners when [place] changes.
///
/// Every `machine` is a [BlockMachine.id]; a call for a machine no longer listed throws a [BlockRefusal] and is never
/// made on another one. A call the window does not offer throws a [BlockRefusal] whose [BlockRefusal.notOffered] is
/// true; it never answers as if it had been done.
abstract interface class BlockHost implements Listenable {
  /// The machines the window lists.
  ValueListenable<List<BlockMachine>> get machines;

  /// The tasks [machine] lists, null while they have not been read: never an empty list in their place.
  ValueListenable<List<BlockTaskRow>?> tasks(String machine);

  /// The tasks [machine] lists, read afresh.
  Future<List<BlockTaskRow>> readTasks(String machine);

  /// Starts [order] on [machine] and answers once the task stands, not when its agent's run ends. Throws a
  /// [BlockRefusal] with the machine's own name and parameters where nothing was started, [BlockUnanswered] where the order
  /// went out and its answer was lost: the task may stand then, and its caller key finds it.
  Future<BlockStarted> startTask(
    String machine,
    BlockStartOrder order, {
    void Function(BlockStartEvent event)? onEvent,
  });

  /// The name of the project chosen in the window on the machine it shows, or null where none is.
  ValueListenable<String?> get chosenProject;

  /// Why [machine] cannot start a task in no repository ([discussion]) or in one, in words, or null where it can.
  Future<String?> whyNotStart(String machine, {bool discussion = false});

  /// Stops [task]'s container.
  Future<void> stopTask(BlockTask task);

  /// The result file [task] handed back.
  Future<BlockResult> taskResult(BlockTask task);

  /// Offers the sign-in of [agent], called [label], on [machine] in Needs you; answers whether it stands there now.
  bool signInNeeded(String machine, String agent, String label);

  /// Runs [argv] on this computer as the person's account.
  Future<BlockRun> runHere(List<String> argv);

  /// Opens a terminal on this computer with [typedLine] typed and not sent, headed [title] and told of by
  /// [explanation], or in the window's own words. Ends once the person closed it, never with what ran in it.
  Future<void> terminalHere({String? typedLine, String? title, String? explanation});

  /// Runs [argv] on [machine] as the person's account there. Throws a [BlockRefusal] whose [BlockRefusal.notOffered]
  /// is true where this window cannot run a command on [machine].
  Future<BlockRun> run(String machine, List<String> argv);

  /// Opens a terminal on [machine] as the person's account there, as [terminalHere] does on this computer. Throws a
  /// [BlockRefusal] whose [BlockRefusal.notOffered] is true where this window cannot open one on [machine].
  Future<void> terminal(String machine, {String? typedLine, String? title, String? explanation});

  /// Porelo's executable on this computer, as the window vouches for it.
  BlockPorelo whereIsPorelo();

  /// This account's runtime directory, or null where there is none.
  String? get runtimeDirectory;

  /// The arguments that hand this computer's limit factors to a program started here; empty for none.
  List<String> get limitsLine;

  /// Opens the window's own page of [machine].
  void openMachine(String machine);

  /// Opens [task]'s page.
  void openTask(BlockTask task);

  /// Opens [task]'s terminal; [startedNow] also for a task the machine does not list yet.
  void openTerminal(BlockTask task, {bool startedNow = false});

  /// Why [task] cannot be opened now, or null when it can.
  String? whyNotOpen(BlockTask task);

  /// The agents a start on [machine] may choose.
  Future<BlockAgents> agents(String machine);

  /// Opens the window's unlock of the vault on [machine]; answers whether the vault stands open now.
  Future<bool> unlockVault(String machine);

  /// Puts the person's token for [origin], a forge's https origin, into the vault of [machine]; answers whether it
  /// stands there now.
  Future<bool> handOnForgeToken(String machine, String origin);

  /// Shows [steps] and a review in the window's wizard, redrawn on each of [changes]; its last button reads
  /// [startLabel], runs [start] and closes when that answers true. Answers whether it was started.
  Future<bool> wizard(
    BuildContext context, {
    required String title,
    required List<BlockWizardStep> steps,
    required Listenable changes,
    required String Function() startLabel,
    required Future<bool> Function() start,
    required bool Function() canCancel,
  });

  /// Holds a way open from this computer to [service] on [machine], as the window chooses to reach it. Throws a
  /// [BlockConnectRefused] where the machine refused, [BlockConnectFailure.wrongUse] before anything is asked where
  /// [BlockService.check] refuses the service, and a [BlockRefusal] whose [BlockRefusal.notOffered] is true where this
  /// window cannot connect at all.
  Future<BlockConnection> connect(String machine, BlockService service);

  /// Has the person certify keys for [purpose] in [project] of [machine], valid until [until] at the latest: the
  /// machine's stock makes them and they never leave it. [count] is the number of unused keys the plan's stock is to
  /// hold, never a number to add: the same count again makes nothing. [purpose] is passed on unread. Tells each step
  /// and ends with [BlockCertified]. Ends with a [BlockCertifyRefused] where it was refused,
  /// [BlockCertifyFailure.wrongUse] before anyone is asked where [BlockCertifyOrder.check] refuses the order, and with a
  /// [BlockRefusal] whose [BlockRefusal.notOffered] is true where this window cannot certify at all.
  Stream<BlockCertifyEvent> certify(String machine, String project, String purpose, int count, DateTime until);

  /// The factors [machine] stretches the window's waits by.
  BlockLimits limits(String machine);

  /// Ends once the factors of this computer were asked for.
  Future<void> get limitsAsked;

  /// Asks the person for a directory of this computer, starting at [initial]; null where they chose none.
  Future<String?> chooseDirectory({String? initial});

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
