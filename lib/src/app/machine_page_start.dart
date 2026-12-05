import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'machines.dart';
import 'shell_model.dart';

/// Starts work from the page of one machine an organization's card names.
class MachinePageStart {
  /// Constructor taking the machines watched and the window's place, and the window's ways to read the selected
  /// machine's model, to tell whether a project takes no work there, to start new work on a machine, to start in
  /// `default`, to start from the machine's page in a project, and whether the window is still open.
  MachinePageStart({
    required this.machines,
    required this.shell,
    required this.fleet,
    required this.takesNoWork,
    required this.newWork,
    required this.startInDefault,
    required this.startFromTheMachinePage,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is.
  final ShellModel shell;

  /// The model of the selected machine while it is watched.
  final FleetModel? Function() fleet;

  /// Whether the project named waits on [Machine] with nothing of it taken there.
  final bool Function(Machine machine, String project) takesNoWork;

  /// Starts new work on a machine.
  final Future<void> Function(Machine machine) newWork;

  /// Starts work in `default`.
  final Future<void> Function() startInDefault;

  /// Starts work in the project named from the page of the host named.
  final Future<String?> Function(String host, String project) startFromTheMachinePage;

  /// Whether the window is still open.
  final bool Function() open;

  /// Starts work on [host] from its page: in [project], or where none is named in `default`, or in the one project the
  /// machine lists; says why not where it cannot.
  Future<String?> start(String host, String? project) async {
    final machine = machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
    if (machine == null) return 'This window does not have $host among its machines, so it cannot start there.';
    machines.select(machine);
    if (project == null) {
      final model = fleet();
      if (model == null) {
        return '$host is not answering yet, as it is being opened, so no work can start there now.';
      }
      // The organization's view may be older than what the machine lists: Default is not taken unasked.
      await model.refresh(quietly: true);
      if (!open()) return null;
      final others = model.projects.where(
        (each) =>
            each.name != defaultProject &&
            (each.canBeActedOn || each.project.carried) &&
            !takesNoWork(machine, each.name),
      );
      if (others.isNotEmpty) {
        unawaited(newWork(machine));
        return null;
      }
      // Its output and its session are shown under Work, and not on this page.
      shell.goTo(Section.work);
      unawaited(startInDefault());
      return null;
    }
    return startFromTheMachinePage(host, project);
  }
}
