import 'package:material_ui/material_ui.dart';

import '../app/gate.dart';
import '../app/shown_address.dart';
import '../app/sources_said.dart';
import 'tokens.dart';

/// The changed files of a push that no repository gets, named before it is approved: approving it loses them silently
/// otherwise.
class OutsideEveryRepository extends StatelessWidget {
  /// Constructor taking the files as the machine named them.
  const OutsideEveryRepository({required this.files, super.key});

  /// The files.
  final List<String> files;

  @override
  Widget build(BuildContext context) => _Notice(
    key: const Key('review-outside-sources'),
    warning: true,
    title: 'No repository gets these files',
    children: <Widget>[
      const Text('They lie outside every repository’s directory, so approving this work sends them nowhere:'),
      for (final file in SourcesSaid.files(files)) SelectableText(file),
    ],
  );
}

/// An approval that did not reach every repository: what each got, and approving the same commit again.
class NotEverywhere extends StatelessWidget {
  /// Constructor taking what came of it, whether the machine is being asked, and what approves it again.
  const NotEverywhere({required this.held, required this.busy, required this.onApproveAgain, super.key});

  /// What came of the approval.
  final SourcesHeld held;

  /// Whether the machine is being asked now.
  final bool busy;

  /// Approves the same commit again.
  final VoidCallback onApproveAgain;

  @override
  Widget build(BuildContext context) {
    final sources = held.sources;
    final unanswered = sources == null ? '' : SourcesSaid.unanswered(sources, held.directories ?? const <String>[]);
    return _Notice(
      key: const Key('review-not-everywhere'),
      warning: false,
      title: held.unread ? 'What this approval sent is not known' : 'Not every repository got this work',
      children: <Widget>[
        if (sources == null)
          Text(held.unread ? SourcesSaid.answerUnread : SourcesSaid.notNamed)
        else
          for (final (place, push) in sources.indexed) ...<Widget>[
            SelectableText(SourcesSaid.line(push, place), key: ValueKey<String>('review-source $place')),
            if (!push.settled)
              SelectableText(
                addressShown(push.address) ?? 'Its address cannot be shown',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        if (unanswered.isNotEmpty) SelectableText(unanswered),
        Text(
          'Approving again sends the same commit${held.branch == null ? '' : ' to the branch ${held.branch}'}. No push '
          'is forced, and a repository that holds the work already stays as it is.',
        ),
        FilledButton.tonal(
          key: const Key('review-approve-again'),
          onPressed: busy ? null : onApproveAgain,
          child: const Text('Approve again'),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.warning, required this.children, super.key});

  final String title;
  final bool warning;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(Space.normal),
      padding: const EdgeInsets.all(Space.normal),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border.all(color: warning ? scheme.error : scheme.outlineVariant, width: Sizes.divider),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.tight,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (warning) ...<Widget>[
                Icon(Icons.warning_amber_outlined, color: scheme.error, size: Sizes.rowIcon),
                const SizedBox(width: Space.small),
              ],
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
            ],
          ),
          ...children,
        ],
      ),
    );
  }
}
