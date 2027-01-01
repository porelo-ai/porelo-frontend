import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/merge_by_git.dart' show isBranchName;
import '../app/protections.dart';
import 'field_column.dart';
import '../app/repository_names.dart' show fullNameOf;
import '../app/shown_address.dart';
import '../app/shown_text.dart';
import '../app/waiting_changes.dart';
import 'dialog_scroll.dart';
import 'protection_mark.dart';
import 'tokens.dart';

/// Opens [changes], and ends them once the dialog is closed.
Future<void> showWaitingChanges(BuildContext context, WaitingChanges changes) async {
  await showDialog<void>(
    context: context,
    builder: (_) => WaitingChangesDialog(changes: changes),
  );
  changes.dispose();
}

/// The changes to a project that wait at a machine's gate: each read as this computer's Porelo sees it, then signed and
/// pushed by it, or taken by hand with git where it cannot.
class WaitingChangesDialog extends StatefulWidget {
  /// Constructor taking the changes.
  const WaitingChangesDialog({required this.changes, super.key});

  /// What waits, and where the one being taken stands.
  final WaitingChanges changes;

  @override
  State<WaitingChangesDialog> createState() => _WaitingChangesDialogState();
}

class _WaitingChangesDialogState extends State<WaitingChangesDialog> {
  final _branch = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(widget.changes.load());
  }

  @override
  void dispose() {
    _branch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.changes,
    builder: (context, _) {
      final waiting = widget.changes;
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      final changes = waiting.changes;
      final machine = saidShown(waiting.machineName);
      return PopScope(
        // A key may be waited for: what becomes of it has to be seen.
        canPop: !waiting.signing,
        child: AlertDialog(
          key: const Key('project-forge-dialog'),
          title: Text(switch (fullNameOf(waiting.address)) {
            final name? => 'Changes waiting for ${lineWhole(name)} at $machine',
            null => 'Changes waiting at $machine',
          }),
          content: SizedBox(
            width: Sizes.dialog,
            child: DialogScroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'A task on $machine may propose a change to the project, for example to its project.yml. '
                    'Read the proposed change here and take it, signed with your key.',
                    style: text.bodySmall,
                  ),
                  TextButton(
                    key: const Key('binding-changes'),
                    onPressed: waiting.busy ? null : () => unawaited(waiting.load()),
                    child: const Text('Ask again what waits'),
                  ),
                  if (waiting.problem case final problem?)
                    Text(
                      problem,
                      key: const Key('binding-problem'),
                      style: TextStyle(color: scheme.error),
                    ),
                  for (final (index, each) in waiting.done.indexed)
                    Text(each, key: ValueKey<String>('binding-done $index'), style: text.bodySmall),
                  if (changes == null && waiting.problem == null) const Text('Asking what waits…'),
                  if (changes != null && changes.isEmpty) const Text('Nothing waits.', key: Key('binding-no-changes')),
                  for (final change in changes ?? const <PendingPush>[]) ..._change(context, change),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('binding-close'),
              onPressed: waiting.signing ? null : () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    },
  );

  List<Widget> _change(BuildContext context, PendingPush change) {
    final waiting = widget.changes;
    final step = switch (waiting.step) {
      final now? when now.change.name == change.name => now,
      _ => null,
    };
    final name = change.name;
    final byHand = switch (step) {
      MergeByHand(branch: _?) || MergeStillListed() => true,
      _ => false,
    };
    return <Widget>[
      const Divider(),
      Text('${lineWhole(change.subject)} (${saidShown(change.waiting)})', key: ValueKey<String>('change $name')),
      ProtectionMark(
        key: ValueKey<String>('change-protection $name'),
        fleet: waiting.fleet,
        machine: waiting.machineName,
        own: OwnProtection.recorded(change.protection),
        padding: const EdgeInsets.only(top: Space.small),
      ),
      Wrap(
        spacing: Space.small,
        children: <Widget>[
          if (waiting.canBeRead(change))
            TextButton(
              key: ValueKey<String>('review-change $name'),
              onPressed: waiting.busy ? null : () => unawaited(waiting.read(change)),
              child: const Text('Read it'),
            ),
          if (waiting.canBeRead(change))
            TextButton(
              key: ValueKey<String>('merge-change $name'),
              // Taken only once it was read, and only with a key to sign it.
              onPressed: switch (step) {
                MergeShown(key: _?) when !waiting.busy => () => unawaited(waiting.take()),
                _ => null,
              },
              child: const Text('Take it, signed'),
            ),
          if (byHand || waiting.pushUnconfirmed(change))
            TextButton(
              key: ValueKey<String>('pushed-change $name'),
              onPressed: waiting.busy || step is MergeBranchAsked
                  ? null
                  : () => unawaited(
                      waiting.saidPushed(
                        change,
                        branch: switch (step) {
                          MergeByHand(:final branch) => branch,
                          MergeStillListed(:final branch) => branch,
                          _ => null,
                        },
                      ),
                    ),
              child: Text(switch (step) {
                MergeStillListed(by: != PushedBy.already) => 'Ask ${saidShown(waiting.machineName)} again',
                _ => 'It is pushed',
              }),
            ),
        ],
      ),
      ...switch (step) {
        null => const <Widget>[],
        MergeReading() => _working('Reading the change…'),
        MergeAskingLanded() => _working('Asking ${saidShown(waiting.machineName)} whether it landed…'),
        MergeSigning(:final prepared) => <Widget>[
          ..._working(
            'Your key waits: touch it, or confirm where your ssh agent asks. This stays open until the merge is '
            'signed and pushed, or refused.',
          ),
          ..._prepared(context, change, prepared, null),
        ],
        MergeShown(:final prepared, :final key) => _prepared(context, change, prepared, key),
        MergeRefused(:final said) => <Widget>[_problem(context, said)],
        MergeStillListed(:final branch, :final by, :final said) => <Widget>[
          Text(switch (by) {
            PushedBy.porelo => 'The merge is pushed to ${lineWhole(branch)}, and the change is still listed.',
            PushedBy.perhaps => 'The merge may be pushed to ${lineWhole(branch)}: the answer was lost.',
            PushedBy.person => 'The change is still listed as not on ${lineWhole(branch)}.',
            PushedBy.already =>
              'Nothing is left to merge into ${lineWhole(branch)}. Say that it is pushed, and '
                  '${saidShown(waiting.machineName)} clears it.',
          }, key: const Key('merge-still-listed')),
          _problem(context, said),
        ],
        MergeByHand(:final why, :final branch) => <Widget>[
          _problem(context, why),
          if (branch == null)
            _askTheBranch('Show the steps', waiting.nameTheBranch)
          else
            ..._steps(context, change, branch),
        ],
        MergeBranchAsked(:final said) => <Widget>[
          if (said.isNotEmpty) _problem(context, said),
          _askTheBranch('It is pushed there', (named) => unawaited(waiting.saidPushed(change, branch: named))),
        ],
      },
    ];
  }

  List<Widget> _working(String words) => <Widget>[
    const LinearProgressIndicator(),
    Text(words, key: const Key('merge-working')),
  ];

  Widget _problem(BuildContext context, String words, {Key key = const Key('merge-problem')}) => SelectableText(
    words,
    key: key,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );

  /// The branch is typed where the machine does not name it, and never guessed.
  Widget _askTheBranch(String button, void Function(String branch) then) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: _branch,
    builder: (context, typed, _) {
      final named = typed.text.trim();
      final fits = isBranchName(named);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            key: const Key('merge-branch'),
            controller: _branch,
            decoration: InputDecoration(
              labelText: 'The branch it goes onto',
              helperText: 'The default branch of the repository, as its forge shows it.',
              helperMaxLines: 3,
              errorText: named.isEmpty || fits ? null : 'This is no name of a branch.',
            ),
          ),
          TextButton(
            key: const Key('merge-branch-named'),
            onPressed: fits ? () => then(named) : null,
            child: Text(button),
          ),
        ],
      );
    },
  );

  List<Widget> _steps(BuildContext context, PendingPush change, String branch) {
    final by = widget.changes.byGit(change, branch);
    if (by.whyNot case final why?) return <Widget>[_problem(context, why, key: const Key('merge-no-steps'))];
    return <Widget>[
      Text(
        'Take it with git instead, in a clone of ${addressShown(widget.changes.address) ?? addressNotShown} whose '
        'remote is origin. The lines are for a POSIX shell: run them one after the other, read what the fourth shows, '
        'and stop where one fails. The change is commit ${lineWhole(change.commit)}. Then say that it is pushed.',
      ),
      for (final (index, line) in by.lines.indexed)
        Padding(
          padding: const EdgeInsets.only(top: Space.small),
          child: SelectableText(line, key: ValueKey<String>('merge-step $index'), style: _code),
        ),
    ];
  }

  List<Widget> _prepared(BuildContext context, PendingPush change, PreparedMerge prepared, MergeKey? key) {
    final small = Theme.of(context).textTheme.bodySmall;
    final signing = widget.changes.signing;
    return <Widget>[
      Text(
        'This computer’s Porelo read it. It goes to ${addressShown(prepared.address) ?? addressNotShown}, onto '
        '${lineWhole(prepared.branch)} at ${lineWhole(prepared.branchCommit)}.',
        key: const Key('merge-goes-to'),
      ),
      const SizedBox(height: Space.small),
      const Text('Commits'),
      for (final each in prepared.commits)
        SelectableText(
          '${lineWhole(each.commit)}  ${lineWhole(each.subject)}  '
          '${each.author == null ? '(no author said)' : lineWhole(each.author!)}',
          style: small,
        ),
      const SizedBox(height: Space.small),
      const Text('Files'),
      if (prepared.files.isEmpty) const Text('It changes no files.'),
      for (final each in prepared.files)
        SelectableText(
          '${lineWhole(each.status)}  ${lineWhole(each.path)}  '
          '${each.added < 0 || each.removed < 0 ? 'binary' : '+${each.added} −${each.removed}'}'
          '${each.reason.isEmpty ? '' : '  ${lineWhole(each.reason)}'}',
          style: small,
        ),
      const SizedBox(height: Space.small),
      const Text('The whole diff'),
      _Diff(diff: prepared.diff, key: ValueKey<String>('change-diff ${change.name}')),
      const SizedBox(height: Space.small),
      const Text('The message that is signed'),
      SelectableText(writtenOut(prepared.message), key: const Key('merge-message'), style: small),
      if (!signing) ..._keys(prepared, key, small),
    ];
  }

  List<Widget> _keys(PreparedMerge prepared, MergeKey? key, TextStyle? small) {
    final explanation = SelectableText(
      key == null
          ? 'Choose the key to sign with.'
          : 'It will be signed with ${lineWhole(key.type)} ${lineWhole(key.fingerprint)}'
                '${key.comment.isEmpty ? '' : ' (${lineWhole(key.comment)})'}'
                '${key.configured ? ', the key git signs with' : ''}.',
      key: const Key('merge-key'),
      style: small,
    );
    return <Widget>[
      if (prepared.keys.length > 1)
        FieldGroup(
          field: DropdownButtonFormField<MergeKey>(
            key: ValueKey<String>('binding-key ${prepared.preparation}'),
            isExpanded: true,
            initialValue: key,
            decoration: const InputDecoration(labelText: 'The key you sign with'),
            items: <DropdownMenuItem<MergeKey>>[
              for (final each in prepared.keys)
                DropdownMenuItem<MergeKey>(
                  value: each,
                  child: Text(
                    each.comment.isEmpty ? lineWhole(each.fingerprint) : lineWhole(each.comment),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (chosen) => chosen == null ? null : widget.changes.choose(chosen),
          ),
          explanation: explanation,
        )
      else
        explanation,
    ];
  }
}

const _code = TextStyle(fontFamily: 'monospace', fontSize: 12);

/// A diff as git wrote it, every line of it: a header, a mode or a binary file is part of what is signed. Its lines are
/// built as they come into view, since a diff may be megabytes long.
class _Diff extends StatefulWidget {
  const _Diff({required this.diff, super.key});

  final String diff;

  @override
  State<_Diff> createState() => _DiffState();
}

class _DiffState extends State<_Diff> {
  final _scroll = ScrollController();
  late List<String> _lines = _of(widget.diff);

  static List<String> _of(String diff) {
    final lines = diff.split('\n');
    if (lines.last.isEmpty) lines.removeLast();
    return lines;
  }

  @override
  void didUpdateWidget(_Diff old) {
    super.didUpdateWidget(old);
    if (old.diff != widget.diff) _lines = _of(widget.diff);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _lines.isEmpty
      ? const Text('The diff is empty.')
      : ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: Sizes.mergeDiff),
          child: Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: SelectionArea(
              child: ListView.builder(
                controller: _scroll,
                shrinkWrap: _lines.length <= _few,
                itemCount: _lines.length,
                // A tab is layout; everything else that hides or turns text around is written out.
                itemBuilder: (context, index) => Text(writtenOut(_lines[index], keep: const {9}), style: _code),
              ),
            ),
          ),
        );

  /// As many lines as are measured for a box no taller than they are.
  static const _few = 40;
}
