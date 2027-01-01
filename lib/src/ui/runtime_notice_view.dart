import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show taskProtectionSentences;
import 'package:porelo_frontend/client.dart' show RuntimeNotice;

import '../app/task_parts.dart' show machineWord;
import 'dialog_scroll.dart';
import 'told_parts.dart';
import 'tokens.dart';

/// What a person reads once before the first task under a weaker runtime starts on a machine: the runtime and what it
/// does not protect there.
class RuntimeNoticeView extends StatelessWidget {
  /// Constructor taking the machine's notice, and the machine as the window shows it.
  const RuntimeNoticeView({required this.notice, required this.machine, super.key});

  /// What the machine asks to be said.
  final RuntimeNotice notice;

  /// The machine, as the window shows it.
  final String machine;

  @override
  Widget build(BuildContext context) {
    final runtime = notice.runtime == 'gvisor'
        ? 'gVisor'
        : machineWord(notice.runtime, 'a runtime the machine did not name');
    return ToldWarning(
      key: const Key('runtime-notice'),
      icon: Icons.gpp_maybe_outlined,
      iconColor: StateColours.of(Theme.of(context).colorScheme).waiting,
      title: 'This task runs with less protection',
      children: <Widget>[
        Text('It runs under $runtime on $machine. There Porelo does not give it:'),
        for (final word in notice.lacks)
          _Listed(taskProtectionSentences[word] ?? '${machineWord(word, 'a protection the machine did not name')}.'),
        if (notice.lacks.isEmpty)
          const _Listed('The machine did not say what is missing, so no protection is certain.'),
        Padding(
          padding: const EdgeInsets.only(top: Space.tight),
          child: Text('This is said once for $runtime on $machine. Each of its tasks shows what it lacks.'),
        ),
      ],
    );
  }
}

class _Listed extends StatelessWidget {
  const _Listed(this.sentence);

  final String sentence;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.small,
    children: <Widget>[
      const ExcludeSemantics(child: Text('•')),
      Expanded(child: Text(sentence)),
    ],
  );
}

/// Shows [notice] before [task] is started again on [machine], and answers whether the person starts it.
Future<bool> confirmStartAgain(
  BuildContext context, {
  required String task,
  required String machine,
  required RuntimeNotice notice,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Start $task again?'),
        content: SizedBox(
          width: Sizes.dialog,
          child: DialogScroll(
            child: RuntimeNoticeView(notice: notice, machine: machine),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('start-again-it'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Start it'),
          ),
        ],
      ),
    ) ??
    false;
