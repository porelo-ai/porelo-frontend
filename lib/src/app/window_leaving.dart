import 'package:porelo_frontend/client.dart' show Task;

import 'ending_signals.dart';
import 'machines.dart';

/// Leaving the window: what a building block has not saved and the work that goes on asked about first, then only what
/// this window raised let go.
class WindowLeaving {
  /// Constructor taking the machines watched.
  WindowLeaving(this.machines);

  /// The machines watched, whose tunnels are let go.
  final Machines machines;

  /// Answers whether the window may close: [confirmBlocks] asks about what each building block has
  /// not saved, [confirmQuit] about the tasks still running and the questions waiting on every machine. Once both agreed, the tunnels,
  /// [letGoOfTheForwards], [letGoOfTheServiceForwards] and [letGoOfTheViews] are let go together, so one that hangs does not hold up the
  /// others. Nothing more once [stillThere] says the window went.
  Future<bool> letGo({
    required Future<bool> Function() confirmBlocks,
    required Future<bool> Function(List<String> running, int waiting) confirmQuit,
    required Future<void> Function() letGoOfTheForwards,
    required Future<void> Function() letGoOfTheServiceForwards,
    required Future<void> Function() letGoOfTheViews,
    required bool Function() stillThere,
  }) async {
    if (!await confirmBlocks() || !stillThere()) return false;
    final running = <String>[
      for (final machine in machines.all)
        for (final task in machines.watching(machine)?.tasks ?? const <Task>[])
          if (task.running) '${task.shown} on ${machine.name}',
    ];
    final waiting = machines.all
        .map((machine) => machines.watching(machine)?.clearance.count ?? 0)
        .fold<int>(0, (all, some) => all + some);
    if (!await confirmQuit(running, waiting)) return false;
    // Only what this interface raised is taken down; nothing somebody else raised is in there.
    await letGoTogether([machines.letGoOfTheTunnels, letGoOfTheForwards, letGoOfTheServiceForwards, letGoOfTheViews]);
    return true;
  }
}
