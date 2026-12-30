import 'package:material_ui/material_ui.dart';

import '../../app/fleet_model.dart';
import '../../app/machines.dart';
import '../refusal.dart';
import '../shell_services.dart';
import '../status_line.dart';

/// One machine: its title and menu, then its projects and work, then what it ran.
class MachineArea extends StatelessWidget {
  /// Constructor taking what the area reads and the pieces it is made of.
  const MachineArea({
    required this.services,
    required this.fleet,
    required this.opened,
    required this.keepTheVaultButtonTrue,
    required this.body,
    super.key,
  });

  /// What the area renders: the machines, the operations, the notifications.
  final ShellServices services;

  /// What is on the machine, or null while it is listed and not watched yet.
  final FleetModel? fleet;

  /// What is open over the frame, or null when nothing is.
  final Widget? Function() opened;

  /// Reads the machine's vault, so its button tells the truth when drawn.
  final void Function(Machine machine, FleetModel? fleet) keepTheVaultButtonTrue;

  /// The machine's own page, shown where nothing is open.
  final Widget Function(Machine machine, FleetModel? fleet, String? highlight) body;

  @override
  Widget build(BuildContext context) {
    final machine = services.machines.current;
    final fleet = this.fleet;
    final highlight = services.shell.highlight;
    // A refusal takes the place of whatever was open: it is the most important thing on the
    // screen until somebody has decided about it.
    final opened = switch ((fleet, fleet?.refusal)) {
      (final fleet?, final refusal?) => RefusalView(refusal: refusal, fleet: fleet),
      _ => this.opened(),
    };
    keepTheVaultButtonTrue(machine, fleet);
    return Column(
      children: <Widget>[
        Expanded(child: opened ?? body(machine, fleet, highlight)),
        StatusLine(
          fleet: fleet,
          operations: services.operations,
          machine: machine.name,
          cannotNotify: services.notifications.problem,
          highlighted: highlight == 'operations.show',
          onShowOperations: services.shell.openOperations,
        ),
      ],
    );
  }
}
