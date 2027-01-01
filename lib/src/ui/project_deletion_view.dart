import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/fleet_model.dart';
import '../app/project_deletion.dart';
import '../app/protections.dart';
import 'protection_mark.dart';
import 'tokens.dart';
import 'dialog_scroll.dart';

/// Asks before removing what Porelo built for a project, then says what is left.
///
/// Three things it will not do. **It never removes on the first press** — what would go is asked
/// for and shown first. **Leaving is the default**, so a stray Return carries nothing. And **it
/// never says "delete the project"**: the project file is still there afterwards, and somebody who
/// read this as deleting their work would spend an afternoon looking for a directory that never
/// moved.
Future<void> openProjectDeletion(
  BuildContext context, {
  required ProjectDeletion deleting,
  required FleetModel fleet,
  required String machine,
  required void Function({required bool force}) onRemove,
}) => showDialog<void>(
  context: context,
  builder: (context) => ProjectDeletionDialog(deleting: deleting, fleet: fleet, machine: machine, onRemove: onRemove),
);

/// The dialog itself, separated so it can be built directly in a test.
class ProjectDeletionDialog extends StatefulWidget {
  /// Constructor taking the model, the machine it is removed from, and what agreeing does.
  const ProjectDeletionDialog({
    required this.deleting,
    required this.fleet,
    required this.machine,
    required this.onRemove,
    super.key,
  });

  /// What would go, what did, and why it was refused.
  final ProjectDeletion deleting;

  /// The machine's model, whose list says how each running task is protected.
  final FleetModel fleet;

  /// The machine's name as the window shows it.
  final String machine;

  /// Removes it. `force` is a second, separate decision.
  final void Function({required bool force}) onRemove;

  @override
  State<ProjectDeletionDialog> createState() => _ProjectDeletionDialogState();
}

class _ProjectDeletionDialogState extends State<ProjectDeletionDialog> {
  // What the list last said of each task named here: once it is removed the list has it no more.
  final _known = <String, OwnProtection>{};

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.deleting, widget.fleet]),
    builder: (context, _) {
      final ProjectDeletionDialog(:deleting, :onRemove) = widget;
      final scheme = Theme.of(context).colorScheme;
      final answer = deleting.answer;

      return AlertDialog(
        title: Text(deleting.removed ? 'Removed' : 'Remove ${deleting.project}?'),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (deleting.problem != null)
                  _Block(
                    color: scheme.surfaceContainerLow,
                    child: Text(deleting.problem!, key: const Key('deletion-problem')),
                  )
                else if (deleting.busy && answer == null)
                  const Text('Asking what it would remove…')
                else if (answer != null) ...<Widget>[
                  Text(deleting.words, key: const Key('deletion-says'), style: Theme.of(context).textTheme.titleSmall),
                  if (deleting.refused) ...<Widget>[
                    const SizedBox(height: Space.wide),
                    _Block(
                      color: scheme.errorContainer,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            answer.outcome == DeleteOutcome.holdsWork
                                ? 'Commits nobody has reviewed'
                                : 'Work that is still running',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: Space.tight),
                          Text(deleting.whatForcingCosts, key: const Key('what-forcing-costs')),
                          const SizedBox(height: Space.small),
                          for (final each in answer.unreviewed) _line(each, textKey: _inTheWay),
                          for (final each in answer.running) _line(each, textKey: _inTheWay, mark: _markOf(each)),
                        ],
                      ),
                    ),
                  ],
                  if (answer.removes.isNotEmpty) ...<Widget>[
                    const SizedBox(height: Space.wide),
                    Text(deleting.removed ? 'What went' : 'What goes', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: Space.tight),
                    for (final removal in answer.removes)
                      _line(
                        '${removal.label}  ·  ${removal.what}',
                        textKey: const Key('what-goes'),
                        mark: removal.kind == 'TASK' ? _markOf(removal.what) : null,
                      ),
                  ],
                  if (answer.keeps.isNotEmpty) ...<Widget>[
                    const SizedBox(height: Space.wide),
                    Text('What is not touched', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: Space.tight),
                    // **Named by the contract rather than worked out here.** This end does not
                    // know which things are Porelo's, and a confirmation that guessed would
                    // sooner or later name the operator's own file among the casualties.
                    for (final kept in answer.keeps)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.tight),
                        child: Text(
                          kept,
                          key: const Key('what-is-kept'),
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                        ),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: <Widget>[
          if (deleting.removed || deleting.problem != null)
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Right'))
          else ...<Widget>[
            // The default and the primary button: a stray Return leaves rather than removes.
            FilledButton(
              key: const Key('leave-the-project-alone'),
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Leave it'),
            ),
            TextButton(
              key: const Key('remove-what-was-built'),
              onPressed: deleting.busy ? null : () => onRemove(force: deleting.refused),
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              // The word changes with what it now means. Pressing past a refusal is a second
              // decision about something the machine declined, not a retry of the first.
              child: Text(deleting.refused ? 'Remove it anyway' : 'Remove it'),
            ),
          ],
        ],
      );
    },
  );

  static const _inTheWay = Key('what-stands-in-the-way');

  Widget _markOf(String task) =>
      ProtectionMark.sign(fleet: widget.fleet, machine: widget.machine, own: _protectionOf(task));

  Widget _line(String words, {required Key textKey, Widget? mark}) => Padding(
    padding: const EdgeInsets.only(top: Space.tight),
    child: Row(
      children: <Widget>[
        Flexible(
          child: Text(
            words,
            key: textKey,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        ?mark,
      ],
    ),
  );

  /// What the machine's list says of the task the answer names [task]; or said before it was removed; not known
  /// where it never listed one, or lists several.
  OwnProtection _protectionOf(String task) {
    final found = [
      for (final each in widget.fleet.tasks)
        if (each.project == widget.deleting.project && (each.name == task || each.task == task)) each,
    ];
    return switch (found) {
      [] => _known[task] ?? const OwnProtection.unknown(),
      [final one] => _known[task] = OwnProtection.of(one),
      _ => const OwnProtection.unknown(),
    };
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(Space.normal),
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: Sizes.divider),
      borderRadius: BorderRadius.circular(Radii.small),
    ),
    child: child,
  );
}
