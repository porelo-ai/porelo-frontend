import 'package:flutter/foundation.dart' show VoidCallback;

import '../telemetry/press_binding.dart';
import 'commands/command.dart';
import 'daemon_life.dart';
import 'host_runs.dart';
import 'machines.dart';
import 'page_project.dart';
import 'shell_model.dart';

/// What choosing a command in the finder leads to: it runs at once where it has no single place on screen, and is
/// shown where it lives otherwise, so the next time it is found there. It holds no state: it is made where it is
/// used, reading the machines and the window's place as they are then.
class FinderRun {
  /// Constructor taking the machines watched, the window's place, the servers in preparation, and the window's ways
  /// to read the machine whose place is shown, the organization read, the commands offered, to ask the finder, to ask
  /// a block before a place is left, and whether the window is still open.
  FinderRun({
    required this.machines,
    required this.shell,
    required this.hostRuns,
    required this.machinePlaceOwner,
    required this.organization,
    required this.commands,
    required this.ask,
    required this.beforeNavigation,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is, and what it shows.
  final ShellModel shell;

  /// The servers prepared from this window.
  final HostRuns hostRuns;

  /// The machine whose place is shown, or null where none is.
  final Machine? Function() machinePlaceOwner;

  /// The name of the organization this computer reads, or null where it reads none yet.
  final String? Function() organization;

  /// The commands the finder offers, those of the blocks among them.
  final List<Command> Function() commands;

  /// Shows the finder over `commands`, answering the one chosen, or null.
  final Future<Command?> Function(List<Command> commands) ask;

  /// Asks the block whose page is shown before a place other than its own takes its place; `resume` goes on once it
  /// agrees.
  final bool Function(Section destination, VoidCallback resume, {String? block}) beforeNavigation;

  /// Whether the window is still open.
  final bool Function() open;

  /// Finds a command and opens its home.
  Future<void> openFinder() async {
    final machine = machinePlaceOwner() ?? machines.current;
    // A project's commands are those of the project selected as the finder opens.
    final acting = machines.current;
    final project = machines.watching(acting)?.selectedProject?.name;
    final chosen = await ask(commands());
    if (chosen == null || !open()) return;
    // Something with no single place on screen runs at once; everything else is shown where it
    // lives, so the next time it is found there.
    switch (landFound(
      chosen,
      machine: machine,
      organization: organization(),
      preparing: [for (final run in hostRuns.preparing) (name: run.name, project: run.project)],
    )) {
      case FinderRuns():
        onCommand(chosen.id, chosen.run);
      case FinderReveals(:final place, :final unfold):
        _revealFoundAt(place, chosen.id, unfold: unfold);
      case FinderShows() when project != null && leftOutOfTheOwnPage.contains(chosen.id):
        // The project's page on its machine has it, where the one under My projects does not.
        _revealOnItsMachine(acting, project, chosen.id);
      case FinderShows(:final section):
        shell.show(chosen.id, section: section);
    }
  }

  void _revealOnItsMachine(Machine machine, String project, String command) {
    if (!beforeNavigation(Section.project, () => _revealOnItsMachine(machine, project, command))) return;
    shell.openProject(machine, project, onMachine: true);
    shell.showOnItem(command);
  }

  void _revealFoundAt(ShellPlace place, String command, {bool unfold = false}) {
    void resume() => _revealFoundAt(place, command, unfold: unfold);
    if (!beforeNavigation(place.section, resume, block: place.block)) return;
    shell.choosePlace(place);
    if (unfold && !shell.foldedOpen.contains(place.key)) shell.toggleFold(place.key);
    shell.showOnItem(command);
  }
}
