import 'fleet_model.dart' show Refusal;
import 'machines.dart';
import 'shell_model.dart';

/// Whether *Running* is what is on screen, the one place a terminal is: nothing opened or refused in its place. Where
/// [running] says the work page shows its running work, [fleetRefusal] is the refusal of the selected machine's
/// model, read only where no other machine's page is shown.
bool runningIsShown({
  required ShellModel shell,
  required Machines machines,
  required bool Function() running,
  required Refusal? Function() fleetRefusal,
}) =>
    (shell.section == Section.work ||
        shell.section == Section.machine && shell.place.machineSection == MachineSection.tasks) &&
    running() &&
    !shell.anythingOpen &&
    (shell.section != Section.machine || machines.all.contains(shell.place.machine)) &&
    (shell.section == Section.machine && shell.place.machine != null
            ? machines.watching(shell.place.machine!)?.refusal
            : fleetRefusal()) ==
        null;
