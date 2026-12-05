import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;

import 'machines.dart';
import 'shell_model.dart';

/// Where the tree and the pages send the window: to a place of the tree, or to one section of a machine. The state
/// lives in the window and the model; this holds the order of what a move does.
class TreePlace {
  /// Constructor taking the machines watched and the window's place, and the window's ways to ask a block before
  /// leaving, to say a machine is being prepared, to close the drawer, to forget what a detail page was opened from, to
  /// clear the work search, to read a machine's section anew, and whether the window is still open.
  TreePlace({
    required this.machines,
    required this.shell,
    required this.beforeNavigation,
    required this.isPreparing,
    required this.leaveDrawer,
    required this.leaveDetails,
    required this.clearSearch,
    required this.readMachineSection,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is.
  final ShellModel shell;

  /// Asks the block whose page is shown before it is left: false where the move waits for the answer, which then
  /// resumes it.
  final bool Function(Section destination, VoidCallback resume, {String? block}) beforeNavigation;

  /// Whether the machine named is being prepared from this computer.
  final bool Function(String name) isPreparing;

  /// Closes the drawer the tree is in, when it is in one.
  final VoidCallback leaveDrawer;

  /// Forgets the organization's project and host pages and what they were opened from, and redraws.
  final VoidCallback leaveDetails;

  /// Clears the search of the work page.
  final VoidCallback clearSearch;

  /// Reads [MachineSection] of a machine anew.
  final Future<void> Function(Machine machine, MachineSection section) readMachineSection;

  /// Whether the window is still open.
  final bool Function() open;

  /// Goes to [place]; [branch] says it was chosen from a branch of the tree, which keeps the drawer open. The machine of
  /// the place is selected unless [selectMachine] is false.
  void choose(ShellPlace place, bool branch, {bool selectMachine = true}) {
    if (!beforeNavigation(
      place.section,
      () => choose(place, branch, selectMachine: selectMachine),
      block: place.block,
    )) {
      return;
    }
    if (place.machineSection != null &&
        place.machine != null &&
        (!machines.all.contains(place.machine) || isPreparing(place.machine!.name))) {
      place = ShellPlace(Section.machine, machine: place.machine);
    }
    if (!branch) leaveDrawer();
    leaveDetails();
    final machine = place.machine;
    if (selectMachine && machine != null && machines.all.contains(machine)) {
      machines.select(machine);
    }
    shell.choosePlace(place, branch: branch);
    if (place.section == Section.work) clearSearch();
  }

  /// Goes to [section] of [on] (the selected machine where none is named), or reads it anew where it is shown.
  void goToMachineSection(MachineSection section, {Machine? on}) {
    final machine = on ?? machines.current;
    if (!open() || !machines.all.contains(machine)) return;
    final place = ShellPlace(Section.machine, machine: machine, machineSection: section);
    if (shell.place.key == place.key) {
      unawaited(readMachineSection(machine, section));
    } else {
      choose(place, false, selectMachine: on == null);
    }
  }
}
