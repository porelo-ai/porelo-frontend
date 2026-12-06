import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'block_types.dart';

/// A building block compiled into the window.
///
/// The window guards every call and every listenable it reads, and logs a failure under [id]. What it cannot contain
/// is a call that never ends and what the block does to the process.
abstract interface class Block {
  /// Names the block; unique in a window.
  String get id;

  /// What the person calls it.
  String get name;

  /// The rows under [machine], or at the rail's top for null; none where it has nothing.
  ValueListenable<List<BlockEntry>> entries(String? machine);

  /// Draws the page at [place]. A text it does not know opens its first page.
  Widget page(BlockPlace place, BlockPageFrame frame);

  /// What its pages are for, behind the window's `i`.
  List<BlockHelp> get help;

  /// The title of the page at [place].
  String title(BlockPlace place);

  /// The place Back leads to from [place] within the block, or null where the window's own history decides.
  BlockPlace? above(BlockPlace place);

  /// The rows it brings into Needs you.
  ValueListenable<List<BlockPanel>> get panels;

  /// Says when [decorate], [taskFacts] or [reports] answers anew.
  Listenable get tasks;

  /// The elements [task] carries, none for a task it has nothing to say of.
  Map<BlockSlot, WidgetBuilder> decorate(BlockTask task);

  /// What it knows of [task] that the window decides by, or null for the window's own rule.
  BlockTaskFacts? taskFacts(BlockTask task);

  /// What of [task] it reports itself; nothing while its service does not answer.
  Set<BlockReported> reports(BlockTask task);

  /// Its commands in the finder on [machine], or on none.
  List<BlockCommand> commands(String? machine);

  /// Its lines in About.
  ValueListenable<List<String>> get about;

  /// The paths of its log files on this computer.
  List<String> get logFiles;

  /// Takes the level the person chose for the window's log; answers the level that holds, or why not.
  Future<BlockLevelAnswer> level(BlockLogLevel level);

  /// Whether the person may leave its page, asking them where something is not saved; [closing] when the window closes,
  /// so the question speaks of closing, false when the person goes to another page.
  Future<bool> mayLeave(BuildContext context, {bool closing = false});

  /// Whether [mayLeave] would ask.
  bool get asksToLeave;

  /// Forgets what it keeps of [project] on [machine], which the person removed there; answers what to tell them, or null.
  Future<String?> forgetProject(String machine, String project);

  /// Reads everything again.
  Future<void> refresh();

  /// Lets go of everything.
  void dispose();
}
