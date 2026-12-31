import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/folder_choice.dart' show folderShown;
import 'explanation_dialog.dart';
import 'start_parts.dart' show StartCard;
import 'tokens.dart';
import 'told_parts.dart';

/// What a person accepts by the press that gives a task [folder] of [machine], or one not chosen yet.
class HostFolderReminder extends StatelessWidget {
  /// Constructor taking the folder, where one is chosen, and the machine as the window shows it.
  const HostFolderReminder({required this.folder, required this.machine, super.key});

  /// The folder, by its whole path; null while none is chosen, which the words then say.
  final String? folder;

  /// The machine, as the window shows it.
  final String machine;

  String get _named => switch (folder) {
    final folder? => folderShown(folder),
    null => 'the folder you choose',
  };

  @override
  Widget build(BuildContext context) => ToldWarning(
    key: const Key('start-host-folder-reminder'),
    title: 'This is potentially insecure',
    children: <Widget>[
      Text(
        'The task can read, change and delete everything in $_named on $machine. '
        'What it leaves there, such as a git hook or a script, runs as you once you use it. '
        'Porelo changes the access list of the folder, so that you and the task can both work with what is there and '
        'with what is made there later. Its owner stays the same.',
      ),
    ],
  );
}

/// The folder of the machine a task is given, with the way to choose one and to give none again. Folded it shows what it
/// is, that it is potentially insecure, and the `i` that says why.
class HostFolderCard extends StatelessWidget {
  /// Constructor taking the folder, the machine as the window shows it, whether it is unfolded, and what is done.
  const HostFolderCard({
    required this.folder,
    required this.machine,
    required this.open,
    required this.onFold,
    required this.onChoose,
    required this.onNone,
    super.key,
  });

  /// The folder, by its whole path; null while none is chosen.
  final String? folder;

  /// The machine, as the window shows it.
  final String machine;

  /// Whether the person unfolded it. With a [folder] it is never folded, so that nothing given is hidden.
  final bool open;

  /// Folds or unfolds it.
  final VoidCallback onFold;

  /// Asks for one; null while the machine cannot be asked.
  final VoidCallback? onChoose;

  /// Gives none.
  final VoidCallback onNone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = folder;
    final shown = open || at != null;
    final head = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.touchTarget),
      child: Row(
        spacing: Space.small,
        children: <Widget>[
          Expanded(
            child: Row(
              spacing: Space.small,
              children: <Widget>[
                Flexible(child: Text('A folder of $machine', style: theme.textTheme.titleSmall)),
                const PotentiallyInsecureSign(key: Key('start-host-folder-warning')),
              ],
            ),
          ),
          if (at == null) Icon(open ? Icons.expand_less : Icons.expand_more, size: Sizes.rowIcon),
        ],
      ),
    );
    return StartCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.small,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: at != null
                    ? head
                    : Semantics(
                        button: true,
                        expanded: open,
                        child: InkWell(key: const Key('start-host-folder-fold'), onTap: onFold, child: head),
                      ),
              ),
              // Beside the head, never in it: it folds nothing.
              IconButton(
                key: const Key('start-host-folder-why'),
                tooltip: 'Why this is potentially insecure',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.info_outline, size: Sizes.pageInfo),
                onPressed: () => unawaited(
                  showDialog<void>(
                    context: context,
                    builder: (context) => _WhyInsecure(machine: machine),
                  ),
                ),
              ),
            ],
          ),
          if (shown) HostFolderReminder(folder: at, machine: machine),
          if (shown && at == null)
            OutlinedButton(
              key: const Key('start-host-folder'),
              onPressed: onChoose,
              child: const Text('Choose a folder'),
            ),
          if (at != null)
            Row(
              spacing: Space.normal,
              children: <Widget>[
                Icon(Icons.folder_outlined, color: theme.colorScheme.primary),
                Expanded(child: Text(folderShown(at), key: const Key('start-host-folder-chosen'))),
                IconButton(
                  key: const Key('start-host-folder-remove'),
                  tooltip: 'Do not give it',
                  icon: const Icon(Icons.close, size: Sizes.rowIcon),
                  onPressed: onNone,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _WhyInsecure extends StatelessWidget {
  const _WhyInsecure({required this.machine});

  final String machine;

  @override
  Widget build(BuildContext context) => ExplanationDialog(
    key: const Key('start-host-folder-explanation'),
    title: 'Why a folder of $machine is potentially insecure',
    closeKey: const Key('start-host-folder-explanation-close'),
    parts: const <({String title, String words})>[
      (
        title: 'What the task can do',
        words: 'It can read, change and delete everything in the folder you choose, and in every folder below it.',
      ),
      (
        title: 'What it leaves there',
        words:
            'Nobody has reviewed it. A script or a git hook, for instance, runs as you, with all you may do on the '
            'machine, once you use it.',
      ),
      (
        title: 'Secrets in the folder',
        words: 'Keys, tokens and passwords that lie in it reach the agent. Choose a folder that holds none.',
      ),
      (
        title: 'What Porelo changes',
        words:
            'It changes the access list of the folder, so that you and the task can both work with what is there and '
            'with what is made there later. The owner of a file or a folder is never changed.',
      ),
    ],
  );
}
