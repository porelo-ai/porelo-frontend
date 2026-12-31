import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;

import 'machine_tools.dart';
import 'machines.dart';
import 'shell_model.dart';

/// Imports the API key an agent holds for a provider into its machine's vault, and shows the providers once it is done.
class ProviderImport {
  /// Constructor taking the machines watched and the window's place, and the window's ways to tell whether a machine is
  /// still watched with its tools, to say it is not watched yet, to run something after the next frame, to show the
  /// providers of a machine, and whether the window is still open.
  ProviderImport({
    required this.machines,
    required this.shell,
    required this.stillWatching,
    required this.notWatchedYet,
    required this.afterFrame,
    required this.revealProviders,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is.
  final ShellModel shell;

  /// Whether [Machine] is still watched, with these [MachineTools].
  final bool Function(Machine machine, MachineTools tools) stillWatching;

  /// Says [Machine] is not watched yet, so nothing is done on it.
  final void Function(Machine machine) notWatchedYet;

  /// Runs the callback once the next frame is drawn.
  final void Function(VoidCallback callback) afterFrame;

  /// Scrolls the providers of [Machine] into view.
  final void Function(Machine machine) revealProviders;

  /// Whether the window is still open.
  final bool Function() open;

  /// Imports the API key [agent] holds on [machine] for [provider] into [machine]'s vault, then shows its providers
  /// where its agents page is still the one on screen.
  Future<void> run(Machine machine, MachineTools tools, {required String agent, required String provider}) async {
    if (!stillWatching(machine, tools)) return;
    final backend = machines.watching(machine)?.backend;
    if (backend == null) return notWatchedYet(machine);
    await tools.run(() => tools.authentication.importFor(backend, agent: agent, provider: provider));
    if (!open()) return;
    afterFrame(() {
      if (open() && shell.place.machine == machine && shell.place.machineSection == MachineSection.agents) {
        revealProviders(machine);
      }
    });
  }
}
