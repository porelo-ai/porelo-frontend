import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show Task;

import '../app/fleet_model.dart';
import '../app/protections.dart';
import '../app/vm_life.dart';
import 'dialog_scroll.dart';
import 'protected_words.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// A stop's cost before confirmation, or a requested start's progress, with the command and its output to copy.
class VmLifeDialog extends StatefulWidget {
  /// Takes the operation owned by this dialog; closing it leaves a command already running to finish.
  const VmLifeDialog({required this.life, super.key});

  /// The requested operation and its answers from Lima or WSL.
  final VmLife life;

  @override
  State<VmLifeDialog> createState() => _VmLifeDialogState();
}

class _VmLifeDialogState extends State<VmLifeDialog> {
  List<Task>? _tasks;
  bool? _tasksRead;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(widget.life.start ? widget.life.run() : widget.life.load());
    });
  }

  @override
  void dispose() {
    widget.life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.life, widget.life.machines]),
    builder: (context, _) {
      final life = widget.life;
      final fleet = life.machines.watching(life.machine);
      final tasks = _tasks ?? fleet?.tasks.where((task) => task.running).toList() ?? const <Task>[];
      final names = tasks.map((task) => task.shown).join(', ');
      final tasksRead = _tasksRead ?? (fleet?.reachability == Reachability.connected && (fleet?.listRead ?? false));
      final noun = life.what;
      final verb = life.start ? 'Start' : 'Stop';
      return AlertDialog(
        key: const Key('vm-dialog'),
        title: Text(
          life.done ? 'The $noun is ${life.start ? 'running' : 'stopped'}' : '$verb the $noun${life.start ? '' : '?'}',
        ),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.normal,
              children: [
                Text(life.name),
                if (!life.start && !life.done) ...[
                  Text(
                    tasks.isNotEmpty
                        ? tasksRead
                              ? 'These tasks end: $names.'
                              : 'This window last saw these tasks running: $names. '
                                    'Any task still running there ends.'
                        : tasksRead
                        ? 'No task runs there.'
                        : 'This window has no current task list. Any task still running there ends.',
                    key: const Key('vm-tasks'),
                  ),
                  if (tasks.isNotEmpty)
                    WeakerTasks(
                      fleet: fleet,
                      machine: life.machine.name,
                      tasks: [for (final task in tasks) (shown: task.shown, own: OwnProtection.of(task))],
                    ),
                  Text('The $noun and everything saved in it stay. Nothing is removed.'),
                  if (life.machine.isLima && life.memory != null)
                    Text('This Mac gets the VM\'s memory back, up to ${life.memory}.'),
                  if (!life.machine.isLima) ...[
                    const Text('Everything else running in this distribution ends too.'),
                    const Text(
                      'All distributions share one virtual machine and its memory. With the usual settings of WSL, '
                      'the memory comes free about a minute after the last running distribution has ended, '
                      'not at once.',
                    ),
                  ],
                ],
                Folded(
                  what: 'the line that runs',
                  foldKey: const Key('vm-command-fold'),
                  child: ShellLines(life.line, key: const Key('vm-command')),
                ),
                if (life.busy)
                  life.start || _tasks != null
                      ? LongWork(
                          title: life.start ? 'Starting the $noun' : 'Stopping the $noun',
                          now: life.now,
                          nowKey: const Key('vm-now'),
                        )
                      : const ShortWait('Reading its state and memory…'),
                if (life.busy && (life.start || _tasks != null))
                  const Text(
                    'You can close this dialog. The command keeps running; what it printed is kept in Operations.',
                  ),
                if (life.problem case final problem?)
                  Text(
                    problem,
                    key: const Key('vm-problem'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                if (life.done)
                  CheckLine(
                    mark: CheckMark.passed,
                    words: life.start
                        ? 'Its machine page shows how Porelo and its vault stand.'
                        : 'Its files and settings stay.',
                    wordsKey: const Key('vm-done'),
                  ),
                if (life.output.isNotEmpty)
                  Folded(
                    what: 'what it printed',
                    foldKey: const Key('vm-output-fold'),
                    opens: life.problem != null,
                    child: ShellLines(life.output.join('\n'), key: const Key('vm-output')),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const Key('vm-close'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          if (!life.busy && !life.done)
            if (life.problem != null)
              FilledButton(
                key: const Key('vm-retry'),
                onPressed: () {
                  _tasks = null;
                  _tasksRead = null;
                  unawaited(life.start ? life.run() : life.load());
                },
                child: const Text('Try again'),
              )
            else if (life.read)
              FilledButton(
                key: const Key('vm-confirm'),
                onPressed: () {
                  _tasks = tasks;
                  _tasksRead = tasksRead;
                  unawaited(life.run());
                },
                child: Text('Stop the $noun'),
              ),
        ],
      );
    },
  );
}
