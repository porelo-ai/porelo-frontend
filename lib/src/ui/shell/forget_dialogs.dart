import 'package:flutter/material.dart';

import '../../app/commands.dart';
import '../../app/machines.dart';
import '../../app/machine_actions.dart';
import '../../app/shell_model.dart';
import '../dialog_scroll.dart';
import '../shell_services.dart';
import '../tokens.dart';

/// The dialogs forgetting a machine asks through.
class ForgetDialogs implements ForgetAsks {
  /// Constructor taking the shell's context, the commands of a machine's host and the services, each read when asked.
  ForgetDialogs({required this.context, required this.hostCommands, required this.services});

  /// The shell's context.
  final BuildContext Function() context;

  /// The commands of the host of a machine.
  final List<Command> Function(Machine machine) hostCommands;

  /// The services the shell was given.
  final ShellServices Function() services;

  Command _takeDownOf(Machine machine) =>
      hostCommands(machine).singleWhere((command) => command.id == 'machine.takeDown');

  @override
  Future<ForgetWarning> warn(Machine machine) async {
    final takeDown = _takeDownOf(machine);
    final decision = await showDialog<ForgetWarning>(
      context: context(),
      builder: (context) => AlertDialog(
        key: const Key('host-forget-warning'),
        title: Text('Forget ${machine.name}?'),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(MachineActions.forgetting),
                const SizedBox(height: Space.normal),
                const Text(
                  'It keeps running, and stands on under Organization. A rented one goes on billing at its provider.',
                ),
                if (takeDown.unavailable != null) Text('This action is unavailable: ${takeDown.unavailable}'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: takeDown.available ? () => Navigator.pop(context, ForgetWarning.takeDown) : null,
            child: Text(takeDown.label),
          ),
          FilledButton(
            key: const Key('forget-it'),
            onPressed: () => Navigator.pop(context, ForgetWarning.forget),
            child: const Text('Forget it'),
          ),
        ],
      ),
    );
    return decision ?? ForgetWarning.cancel;
  }

  @override
  void takeDown(Machine machine) => _takeDownOf(machine).run();

  @override
  Future<bool> confirm(Machine machine) async {
    final yes = await showDialog<bool>(
      context: context(),
      builder: (context) => AlertDialog(
        title: Text('Forget ${machine.name}?'),
        content: const SizedBox(width: Sizes.dialogMedium, child: Text(MachineActions.forgetting)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('forget-it'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Forget it'),
          ),
        ],
      ),
    );
    return yes == true;
  }

  @override
  Future<bool?> confirmWithTheEntry(Machine machine) async {
    var removeEntry = false;
    final yes = await showDialog<bool>(
      context: context(),
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Forget ${machine.name}?'),
          content: SizedBox(
            width: Sizes.dialogMedium,
            child: DialogScroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(MachineActions.forgetting),
                  const SizedBox(height: Space.normal),
                  CheckboxListTile(
                    key: const Key('forget-host-entry'),
                    contentPadding: EdgeInsets.zero,
                    value: removeEntry,
                    onChanged: (value) => setState(() => removeEntry = value ?? false),
                    title: Text('Also remove Host ${machine.host} from ~/.ssh/config'),
                    subtitle: const Text('The entry setting it up wrote; the file as it was is kept.'),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('forget-it'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Forget it'),
            ),
          ],
        ),
      ),
    );
    return yes == true ? removeEntry : null;
  }

  @override
  void leave(Machine machine) => services().shell.goTo(Section.machines);
}
