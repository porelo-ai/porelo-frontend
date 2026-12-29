import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';

/// A tunnel boundary that records destinations without running SSH.
class RecordingTunnels extends Tunnels {
  /// The exact machines requested by the action.
  final requested = <Machine>[];

  /// The machines whose connection was taken down, in order.
  final dropped = <Machine>[];

  @override
  Future<void> dropFor(Machine machine) {
    dropped.add(machine);
    return super.dropFor(machine);
  }

  @override
  Future<bool> raiseFor(Machine machine, {bool onItsOwn = false}) async {
    requested.add(machine);
    return true;
  }
}
