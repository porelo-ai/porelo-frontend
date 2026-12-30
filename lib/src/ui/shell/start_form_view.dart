import 'package:material_ui/material_ui.dart';

import '../../app/commands.dart';
import '../../app/machines.dart';
import '../../app/start_place.dart';
import '../../app/start_work.dart';
import '../start_work_view.dart';

/// Shows the form [starting] fills on [place], with what is offered there, and answers once it is closed.
Future<void> showTheStartForm(
  BuildContext context,
  StartWork starting,
  StartPlace place, {
  Machines? machines,
  void Function(Machine machine)? startVm,
}) => showDialog<void>(
  context: context,
  builder: (context) => ListenableBuilder(
    listenable: Listenable.merge([place, ?machines]),
    builder: (context, _) {
      final candidates = place.machines;
      final machine = place.machine ?? (candidates.length == 1 ? candidates.single.machine : null);
      if (machines != null && startVm != null && machine != null && machines.stoppedVm(machine)) {
        final command = vmCommands(
          machines,
          machine,
          run: (_) => startVm(machine),
        ).where((each) => each.id == 'machine.startVm').firstOrNull;
        if (command != null) {
          final noun = machine.isLima ? 'VM' : 'distribution';
          return AlertDialog(
            key: const Key('vm-start-work'),
            title: Text('The $noun is stopped'),
            content: Text(
              '${machine.name} keeps its files and settings. Start the $noun before starting work here.'
              '${command.unavailable == null ? '' : '\n${command.unavailable}'}',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
              FilledButton(
                key: Key(command.id),
                onPressed: command.available ? command.run : null,
                child: Text(command.label),
              ),
            ],
          );
        }
      }
      final on = place.handlers;
      return StartWorkDialog(
        // What the form reads of a machine is made once for it: another machine, or the first project, begins anew.
        key: ValueKey<(String?, bool)>((place.machine?.name, place.project == null)),
        starting: starting,
        place: place,
        inDefault: on?.inDefault,
        onStart: on?.onStart ?? () => false,
        onStoreTheCredential: on?.onStoreTheCredential,
        onImportTheSignIn: on?.onImportTheSignIn,
        onLogIn: on?.onLogIn,
        onOpenWithThisDevice: on?.onOpenWithThisDevice,
        onGrant: on?.onGrant,
        onFixInATerminal: on?.onFixInATerminal,
        onStoreTheMissing: on?.onStoreTheMissing,
        onInstallAnAgent: on?.onInstallAnAgent,
        machine: on?.machine ?? '',
        thisComputer: on?.thisComputer ?? false,
        checkoutsHere: on?.checkoutsHere ?? false,
      );
    },
  ),
);
