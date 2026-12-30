import 'package:material_ui/material_ui.dart';

import '../app/desk.dart';
import '../app/fleet_model.dart';
import '../app/machines.dart';
import '../app/tunnel.dart';
import 'tokens.dart';

/// What one machine says about itself, after its name: the kind of way in, and whether it is a second way in to
/// a node already listed. **That is asked, not worked out**: a hostname has many spellings, and a
/// forwarded socket looks nothing like a tunnel raised here. Empty for a plain
/// socket.
String machineKind(Machines machines, Machine machine) {
  final also = machines.sameNodeAs(machine);
  final same = also.isEmpty ? '' : '  ·  the same node as ${also.map((each) => each.name).join(', ')}';
  if (machine.isLima) return same;
  if (desk.isWindows && machine.kind.isEmpty && machine.needsATunnel) return '  ·  reached over ssh$same';
  return machine.needsATunnel ? '  ·  forward raised here$same' : same;
}

/// Whether one machine is answering, in the space of an icon.
class ReachIcon extends StatelessWidget {
  /// Constructor taking the machine's name, its model and the forward raised for it.
  const ReachIcon({required this.name, required this.fleet, this.tunnel, super.key});

  /// The machine, by the name on screen beside it — not the backend's own label, which is what
  /// the transport calls it and need not be what a person does.
  final String name;

  /// The machine's model.
  final FleetModel fleet;

  /// The forward this interface raised for it, or null when somebody else did.
  final Tunnel? tunnel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (IconData icon, Color color, String words) = switch (fleet.reachability) {
      _ when fleet.noProject => (Icons.cloud_outlined, scheme.outline, noProjectYet),
      _ when fleet.notNow?.stopped == true => (Icons.pause_circle_outline, scheme.outline, 'Stopped'),
      Reachability.connecting => (Icons.cloud_queue, scheme.outline, 'Connecting'),
      Reachability.connected => (Icons.cloud_done, scheme.primary, 'Answering'),
      Reachability.unreachable => (Icons.cloud_off, scheme.error, 'Not answering'),
      Reachability.incompatible => (Icons.warning_amber_outlined, scheme.error, 'Speaks nothing this build knows'),
    };
    // The transport's own sentence wins over ours. "Host key verification failed" is a different
    // problem from a machine that is simply not there, and only one of them can be acted on.
    final said = fleet.notNow?.stopped == true ? 'Stopped' : tunnel?.words;
    return Tooltip(
      message: said == null ? '$name: $words' : '$name: $said',
      child: Icon(icon, size: Sizes.mark, color: color),
    );
  }
}
