import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/builds.dart';
import '../app/missing_credentials.dart' show MissingCredentialWords;
import '../app/shown_address.dart';
import '../app/sources_said.dart';
import 'missing_credentials_view.dart';
import 'tokens.dart';

/// The repositories a task works on, one row each: where it is, the branch it goes to, how its push stands and what its
/// own builds did. Nothing is approved from here: where one did not get the work, its review is offered.
class TaskSourcesView extends StatelessWidget {
  /// Constructor taking the task, its machine, what the machine says of its repository and what the rows reach.
  const TaskSourcesView({
    required this.task,
    required this.machine,
    this.subtrees,
    this.onStoreTheBuildsCredential,
    this.onOpenTheReview,
    super.key,
  });

  /// The task.
  final Task task;

  /// The name of the machine it runs on, as the window shows it.
  final String machine;

  /// The repositories the machine names on the task's repository, which a machine that says nothing of them on the task
  /// may still do; null where it names none.
  final List<Subtree>? subtrees;

  /// Runs on [machine] its command for a credential the builds of one repository wait for; null where this window does
  /// not reach it.
  final Future<bool> Function(MissingCredential missing)? onStoreTheBuildsCredential;

  /// Opens the review of the task's waiting push; null where this window has none.
  final VoidCallback? onOpenTheReview;

  /// Whether there is anything to show of [task]: several repositories, or a machine that does not say how they stand.
  static bool shows(Task task, List<Subtree>? subtrees) =>
      task.onSeveralRepositories || (task.sources == null && (subtrees?.isNotEmpty ?? false));

  @override
  Widget build(BuildContext context) {
    final sources = task.sources;
    return Padding(
      key: const Key('task-sources'),
      padding: const EdgeInsets.symmetric(vertical: Space.tight),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Repositories', style: Theme.of(context).textTheme.labelLarge),
          if (sources == null)
            Text(
              task.sourcesUnread
                  ? SourcesSaid.unread
                  : 'It works on ${subtrees?.length ?? 0} repositories. ${SourcesSaid.needsNewer}',
              key: const Key('task-sources-not-said'),
            )
          else
            for (final (place, source) in sources.indexed) _row(context, source, place),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, TaskSource source, int place) {
    final text = Theme.of(context).textTheme;
    final push = source.push;
    // A repository the task did not change got no branch, so none is named for it.
    final named = source.branch.trim().isNotEmpty && (task.hasWorkWaiting || !(push?.unchanged ?? false));
    final builds = BuildsSaid.ofASource(task, source);
    return Padding(
      // By its place too: a directory named twice is still two rows.
      key: ValueKey<String>('task-source $place ${source.directory}'),
      padding: const EdgeInsets.only(top: Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.tight,
        children: <Widget>[
          SelectableText(SourcesSaid.heading(source.directory, place), style: text.titleSmall),
          SelectableText(addressShown(source.address) ?? 'Its address cannot be shown', style: text.bodySmall),
          if (named) SelectableText('Branch ${saidShown(source.branch)}'),
          for (final line in SourcesSaid.standing(task, source)) SelectableText(line),
          if (builds.isNotEmpty) SelectableText('Builds: ${builds.join('\n')}'),
          if (task.online)
            if (source.buildsCredential case final missing?)
              StoreTheBuildsCredential(
                // Its own for each repository: two on one forge each keep what their command did.
                key: ValueKey<(String, String, int, String, (String, String))>((
                  machine,
                  task.name,
                  place,
                  source.directory,
                  missing.identity,
                )),
                missing: missing,
                machine: machine.isEmpty ? 'the machine' : machine,
                onStore: onStoreTheBuildsCredential,
              ),
          if (push != null && !push.settled)
            if (!task.hasWorkWaiting)
              Text(
                task.online
                    ? 'Nothing waits for review in an online project.'
                    : 'The work no longer waits for review, so it cannot be approved again.',
              )
            else if (onOpenTheReview case final open?)
              OutlinedButton(
                key: ValueKey<String>('task-source-review $place'),
                onPressed: open,
                child: const Text('Open its review'),
              ),
        ],
      ),
    );
  }
}
