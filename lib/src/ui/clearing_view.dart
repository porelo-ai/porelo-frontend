import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/machine_clearing.dart';
import 'dialog_scroll.dart';
import 'tokens.dart';

/// Clears a machine, or a project on it, in one step: what would go is listed first, from the
/// machine's own dry run, and one confirmation does all of it; then what was removed and what was
/// left is said, thing by thing.
Future<void> openClearing(BuildContext context, MachineClearing clearing) async {
  unawaited(clearing.look());
  await showDialog<void>(context: context, builder: (_) => _ClearingDialog(clearing));
  // Closed: a look or a clearing still running says what it found to nobody.
  clearing.dispose();
}

class _ClearingDialog extends StatelessWidget {
  const _ClearingDialog(this.clearing);

  final MachineClearing clearing;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: clearing,
    builder: (context, _) {
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      final what = clearing.project ?? 'everything Porelo put there';
      final preview = clearing.preview;
      final words = clearing.words;
      final cleared = clearing.cleared;
      final over = cleared != null;
      return AlertDialog(
        key: const Key('clearing-dialog'),
        title: Text('Clear ${clearing.machineName} of $what?'),
        content: SizedBox(
          width: Sizes.dialog,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.tight,
              children: <Widget>[
                if (clearing.problem != null)
                  Text(
                    clearing.problem!,
                    key: const Key('clearing-problem'),
                    style: TextStyle(color: scheme.error),
                  ),
                if (preview == null && clearing.problem == null) const Text('Asking the machine what would go…'),
                if (words != null && cleared == null) ...<Widget>[
                  if (clearing.changed)
                    Text(
                      'Nothing was removed: what is there changed since it was shown. This is how it stands now.',
                      key: const Key('clearing-changed'),
                      style: TextStyle(color: scheme.error),
                    ),
                  if (words.takesAnything) ...<Widget>[
                    Text('This goes, on ${clearing.machineName}:'),
                    for (final (:id, words: line) in words.goes)
                      Padding(
                        key: ValueKey<String>('clearing-would $id'),
                        padding: const EdgeInsets.only(left: Space.small),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: Space.small,
                          children: [
                            const ExcludeSemantics(child: Text('•')),
                            Expanded(child: Text(line)),
                          ],
                        ),
                      ),
                  ] else
                    Text('Nothing can be cleared on ${clearing.machineName} now.', key: const Key('clearing-nothing')),
                  if (words.warnings.isNotEmpty)
                    Container(
                      key: const Key('clearing-warning'),
                      margin: const EdgeInsets.symmetric(vertical: Space.small),
                      width: double.infinity,
                      padding: const EdgeInsets.all(Space.normal),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(Radii.small),
                      ),
                      child: Text(words.warnings.join('\n'), style: TextStyle(color: scheme.onErrorContainer)),
                    ),
                  for (final item in preview!.items)
                    if (item.status == 'FOR_A_PERSON') Text('${words.whatOf(item)}\n${item.why}'),
                  for (final key in preview.keys) Text(key.title),
                  Text(words.stays, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ],
                if (clearing.clearedWords case final done? when over) ...<Widget>[
                  for (final item in cleared.items)
                    Text(
                      item.status == 'FOR_A_PERSON'
                          ? '${done.whatOf(item)}\n${item.why}'
                          : item.status == 'REMOVED'
                          ? 'Removed ${_kind(item.kind)} ${done.whatOf(item)}.'
                          : 'Left ${_kind(item.kind)} ${done.whatOf(item)}${item.why.isEmpty ? '' : ': ${item.why}'}.',
                      key: ValueKey<String>('clearing-done ${item.what}'),
                      style: item.status == 'REMOVED' ? null : TextStyle(color: scheme.error),
                    ),
                  for (final key in cleared.keys) Text(key.title),
                  for (final (index, each) in clearing.done.indexed)
                    Text(
                      each,
                      key: ValueKey<String>('clearing-forge $index'),
                      style: each.startsWith('Left') ? TextStyle(color: scheme.error) : null,
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: <Widget>[
          // Keeping it is the safe answer, and what a stray Return gives.
          FilledButton(
            key: const Key('clearing-close'),
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(over ? 'Done' : 'Keep it'),
          ),
          if (!over && (words?.takesAnything ?? false))
            FilledButton(
              key: const Key('clearing-go'),
              style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
              onPressed: clearing.busy ? null : () => unawaited(clearing.clearIt()),
              child: const Text('Clear it'),
            ),
        ],
      );
    },
  );

  /// The machine's kind of thing, as a person reads it: Porelo names them in lower case, `task`,
  /// `mirror`, `image`, `follow`, `conversation`, `transport`, `deploy key`, `signer` (measured on run 278).
  static String _kind(String kind) => switch (kind.toLowerCase().replaceAll('_', ' ')) {
    'task' => 'the work',
    'workspace' => 'the workspace',
    'follow' => 'following',
    'mirror' => 'the mirror',
    'image' => 'the image',
    'gate' => 'the gate',
    'homeserver' => 'the homeserver',
    'conversation' => 'the conversation',
    'transport' => 'of your messages:',
    'mailbox' => 'the mailbox',
    final other => other,
  };
}

/// What a person sees of [Cleared] as a whole: kept for tests and the record.
String clearedInWords(Cleared cleared) =>
    '${cleared.items.where((each) => each.status == 'REMOVED').length} removed, '
    '${cleared.items.where((each) => each.status == 'NOT_REMOVED').length} left';
