import 'package:flutter/widgets.dart';

import '../../app/machine_actions.dart';
import '../../app/machines.dart';
import '../unlock_terminal.dart';
import '../shell_services.dart';

/// What the machine's use cases ask of the shell: whether it still shows a machine, its words and its terminals.
class ShellWindow implements MachineWindow {
  /// Constructor taking whether the shell is still mounted, its services, its context, how it says a machine is not
  /// watched yet and how it says words, each read when asked.
  ShellWindow({
    required this.mounted,
    required this.services,
    required this.context,
    required this.notWatchedYetOn,
    required this.sayOn,
  });

  /// Whether the shell is still mounted.
  final bool Function() mounted;

  /// The services the shell was given.
  final ShellServices Function() services;

  /// The shell's context.
  final BuildContext Function() context;

  /// Says that nothing was done on a machine because it is not watched yet.
  final void Function(Machine machine) notWatchedYetOn;

  /// Says words in the status line of a machine.
  final void Function(String words, {Machine? on}) sayOn;

  @override
  bool stillThere(Machine machine) => mounted() && services().machines.all.contains(machine);

  @override
  void notWatchedYet(Machine machine) => notWatchedYetOn(machine);

  @override
  void say(String words, Machine machine) => sayOn(words, on: machine);

  @override
  Future<int?> inATerminal(
    Machine machine, {
    required String title,
    required String explanation,
    required List<String> command,
    bool forwardsALoginReply = false,
  }) async {
    if (!mounted()) return null;
    final end = await runInATerminal(
      context(),
      title: title,
      explanation: explanation,
      machine: machine,
      command: command,
      open: services().sessions.openTerminal,
      forwardsALoginReply: forwardsALoginReply,
    );
    return end.code;
  }
}
