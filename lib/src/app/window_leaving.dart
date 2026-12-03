import 'package:porelo_frontend/client.dart' show Task;

import 'ending_signals.dart';
import 'machines.dart';

/// Leaving the window: the planning's moves not yet saved and the work that goes on asked about first, then only what
/// this window raised let go.
class WindowLeaving {
  /// Constructor taking the machines watched.
  WindowLeaving(this.machines);

  /// The machines watched, whose tunnels are let go.
  final Machines machines;

  /// Answers whether the window may close: [confirmPlanning] asks about the planning's unsaved moves,
  /// [confirmBlocks] about what each building block has not saved, [confirmQuit]
  /// about the tasks still running and the questions waiting on every machine. Once both agreed, the tunnels and
  /// [letGoOfTheForwards] are let go together, so one that hangs does not hold up the other; the planner is the
  /// account's and outlives the window. Nothing more once [stillThere] says the window went.
  Future<bool> letGo({
    required Future<bool> Function() confirmPlanning,
    Future<bool> Function()? confirmBlocks,
    required Future<bool> Function(List<String> running, int waiting) confirmQuit,
    required Future<void> Function() letGoOfTheForwards,
    required bool Function() stillThere,
  }) async {
    final agreedToLeave = await confirmPlanning();
    if (!agreedToLeave || !stillThere()) return false;
    if (confirmBlocks != null && (!await confirmBlocks() || !stillThere())) return false;
    final running = <String>[
      for (final machine in machines.all)
        for (final task in machines.watching(machine)?.tasks ?? const <Task>[])
          if (task.running) '${task.name} on ${machine.name}',
    ];
    final waiting = machines.all
        .map((machine) => machines.watching(machine)?.clearance.count ?? 0)
        .fold<int>(0, (all, some) => all + some);
    if (!await confirmQuit(running, waiting)) return false;
    // Only what this interface raised is taken down; nothing somebody else raised is in there.
    await letGoTogether([machines.letGoOfTheTunnels, letGoOfTheForwards]);
    return true;
  }
}
