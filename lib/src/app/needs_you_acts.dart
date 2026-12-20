import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'attention.dart';
import 'host_runs.dart';
import 'shell_model.dart';

/// What a person does from the page of what needs them: reading how work ended, giving a host its token, opening what a
/// host prepares, and reviewing a push.
class NeedsYouActs {
  /// Constructor taking the window's place and what needs a person, and the window's ways to act on a tile, to enlarge a
  /// console, to ask which log, to open the gate and a host's run, to find the run preparing for a project, and to ask
  /// for a host's token.
  NeedsYouActs({
    required this.shell,
    required this.attention,
    required this.actOn,
    required this.enlargeConsole,
    required this.askWhichLog,
    required this.openTheGate,
    required this.openHostRun,
    required this.preparingFor,
    required this.showHostToGive,
  });

  /// Where the window is.
  final ShellModel shell;

  /// What needs a person.
  final Attention attention;

  /// Makes [Tile]'s work the one acted on.
  final void Function(Tile tile) actOn;

  /// Opens the log of an unattended [Tile] enlarged.
  final void Function(Tile tile) enlargeConsole;

  /// Asks which of a task's logs to open.
  final Future<void> Function(Task task) askWhichLog;

  /// Opens the gate on a task's push.
  final Future<void> Function(Task? task) openTheGate;

  /// Opens the dialog of a host's run.
  final Future<void> Function(HostPreparation run) openHostRun;

  /// The run preparing the project named, or null.
  final HostPreparation? Function(String project) preparingFor;

  /// Shows the host named as the one to give a token, under *Machines*, and redraws.
  final void Function(String host) showHostToGive;

  /// Opens a log of [tile]'s work: what its agent wrote where it wrote one, or the ones it has to choose
  /// from, since work in a terminal writes none of its own. Opening it is seeing how the work ended.
  void readLogOf(Tile tile) {
    final task = tile.task;
    if (task == null) return;
    attention.putAwayTheEnd(tile);
    actOn(tile);
    if (task.mode == Mode.unattended) {
      enlargeConsole(tile);
    } else {
      unawaited(askWhichLog(task));
    }
  }

  /// Takes the person to the host's token page, from this page.
  void giveToken(String host) {
    showHostToGive(host);
    shell.goTo(Section.machines);
  }

  /// Opens the run preparing [project], where one is.
  void openHost(String project) {
    final run = preparingFor(project);
    if (run != null) unawaited(openHostRun(run));
  }

  /// Opens the gate on [tile]'s push, which makes its work the one acted on first.
  void review(Tile tile) {
    actOn(tile);
    unawaited(openTheGate(tile.task));
  }
}
