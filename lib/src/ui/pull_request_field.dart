import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/branch_review.dart';
import '../app/shown_address.dart';
import 'reading.dart';
import 'start_parts.dart';
import 'tokens.dart';

/// A pull request by its number and, where the forge says it, its target branch.
String pullRequestWords(OpenPullRequest each) =>
    '#${each.number}${each.target == null ? '' : ' into ${saidShown(each.target!)}'}';

/// The field of the pull request open from the chosen branch, with the list of them.
class PullRequestField extends StatelessWidget {
  /// Constructor taking what is known of them, their branch, the one picked, what picking does, and how wide it is.
  const PullRequestField({
    required this.open,
    required this.branch,
    required this.chosen,
    required this.onChosen,
    required this.width,
    required this.reviewerShown,
    super.key,
  });

  /// What a person calls the task that reviewed one.
  final String Function(String task) reviewerShown;

  /// What is known of the pull requests open from the branch.
  final BranchReview open;

  /// The branch they are open from.
  final String branch;

  /// The one picked to be reviewed; null for work on the branch.
  final OpenPullRequest? chosen;

  /// Called with the one picked, null for none.
  final ValueChanged<OpenPullRequest?> onChosen;

  /// How wide the field and its list are.
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: DropDown(
      width: width,
      field: (context, toggle, {required open}) => InkWell(
        key: const Key('review-pull-request'),
        onTap: toggle,
        child: InputDecorator(
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
            labelText: 'Pull request',
            suffixIcon: Icon(Icons.arrow_drop_down),
          ),
          child: Text(_shown, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
      // It stands above the form, which redraws it no more once it is open.
      list: (context, close) => ListenableBuilder(listenable: open, builder: (context, _) => _list(context, close)),
    ),
  );

  String get _shown => switch (chosen) {
    // The title last, so that only it is cut.
    final one? => <String>[pullRequestWords(one), if (one.title.isNotEmpty) saidShown(one.title)].join(' · '),
    _ => 'None',
  };

  Widget _list(BuildContext context, VoidCallback close) {
    final scheme = Theme.of(context).colorScheme;
    final ground = scheme.primaryContainer.withValues(alpha: Opacities.chosenRow);
    void pick(OpenPullRequest? picked) {
      close();
      onChosen(picked);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: <Widget>[
              ListTile(
                key: const Key('review-none'),
                dense: true,
                selected: chosen == null,
                selectedColor: scheme.onSurface,
                selectedTileColor: ground,
                title: const Text('None'),
                onTap: () => pick(null),
              ),
              for (final each in open.rows)
                ListTile(
                  key: ValueKey<String>('review-pull-request ${each.number}'),
                  dense: true,
                  enabled: !each.beingReviewed,
                  selected: each.number == chosen?.number,
                  selectedColor: scheme.onSurface,
                  selectedTileColor: ground,
                  title: Text(pullRequestWords(each), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: each.title.isEmpty && each.reviewedBy == null
                      ? null
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (each.title.isNotEmpty)
                              Text(saidShown(each.title), maxLines: 2, overflow: TextOverflow.ellipsis),
                            if (each.reviewedBy case final task?)
                              Text(
                                each.beingReviewed
                                    ? '${reviewerShown(task)} reviews it now; wait until its agent has ended'
                                    : '${reviewerShown(task)} reviewed it and would run again',
                              ),
                          ],
                        ),
                  onTap: () => pick(each),
                ),
            ],
          ),
        ),
        if (open.reading)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.small, Space.small, Space.small, 0),
            child: Reading(words: open.rows.isEmpty ? 'Reading the open pull requests…' : 'Looking for more…'),
          )
        else if (open.problem case final problem?)
          ..._foot(
            Row(
              spacing: Space.small,
              children: <Widget>[
                Expanded(child: Text('Not read: ${saidShown(problem)}', style: Theme.of(context).textTheme.bodySmall)),
                TextButton(
                  key: const Key('review-again'),
                  onPressed: () => unawaited(open.read()),
                  child: const Text('Try again'),
                ),
              ],
            ),
          )
        else if (open.rows.isEmpty)
          ..._foot(
            Text('No pull request is open from ${saidShown(branch)}.', style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }

  static List<Widget> _foot(Widget said) => <Widget>[
    const Divider(height: Sizes.divider),
    Padding(padding: const EdgeInsets.all(Space.small), child: said),
  ];
}
