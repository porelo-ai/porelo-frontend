import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/checkout_subtrees.dart';
import '../app/shown_address.dart';
import '../app/start_sources.dart';
import 'missing_credentials_view.dart';
import 'reading.dart';
import 'tokens.dart';

/// The subtrees of the checkout a start works in, a row each; nothing where it holds none.
class CheckoutSubtreesView extends StatelessWidget {
  /// Constructor taking what was read of the checkout, the machine's name, and how a credential it lacks is stored.
  const CheckoutSubtreesView({required this.subtrees, required this.machine, this.onStoreTheMissing, super.key});

  /// What was read of the checkout, and what can be done to it.
  final CheckoutSubtrees subtrees;

  /// The machine's name, as the window shows it.
  final String machine;

  /// Runs on the machine the command it named for a credential it lacks, then asks again; null where not offered.
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  @override
  Widget build(BuildContext context) {
    final rows = subtrees.rows;
    final problem = subtrees.problem;
    if (rows.isEmpty && problem == null && !subtrees.known) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: Space.normal),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (rows.isNotEmpty) ...<Widget>[
            Text('Subtrees in its checkout', style: text.labelLarge),
            Text(
              'The work of each goes back to its own repository, the rest to the repository chosen.',
              style: text.bodySmall,
            ),
          ],
          if (subtrees.asking) const Reading(words: 'Asking for the subtrees of the checkout…'),
          if (problem != null)
            Text(
              problem,
              key: const Key('subtrees-problem'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (problem != null || subtrees.unchecked)
            TextButton(
              key: const Key('subtrees-again'),
              onPressed: subtrees.busy ? null : () => unawaited(subtrees.askAgain()),
              child: const Text('Try again'),
            ),
          for (final row in rows)
            _SubtreeRow(
              key: ValueKey<String>('subtree ${row.directory}'),
              subtrees: subtrees,
              row: row,
              machine: machine,
              onStoreTheMissing: onStoreTheMissing,
            ),
        ],
      ),
    );
  }
}

/// One directory: where it comes from, what holds it, and what can be done about that.
class _SubtreeRow extends StatefulWidget {
  const _SubtreeRow({
    required this.subtrees,
    required this.row,
    required this.machine,
    required this.onStoreTheMissing,
    super.key,
  });

  final CheckoutSubtrees subtrees;
  final SubtreeRow row;
  final String machine;
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  @override
  State<_SubtreeRow> createState() => _SubtreeRowState();
}

class _SubtreeRowState extends State<_SubtreeRow> {
  final _address = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final directory = widget.row.directory;
    final subtree = widget.row.subtree;
    final said = widget.subtrees.saidOf(directory);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.small),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SelectableText(
            directory.isEmpty ? 'A directory the machine did not name' : saidShown(directory),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (subtree != null) ...<Widget>[
            Text(_whereFrom(subtree)),
            if (_moved(subtree) case final words?) Text(words),
          ],
          for (final check in widget.row.checks) ...<Widget>[
            if (checkoutCheckWords(check) case final words?)
              Text(words, style: TextStyle(color: check.ready ? scheme.tertiary : scheme.error)),
            if (check.missing case final missing? when !check.ready)
              MissingCredentials(
                missing: <MissingCredential>[missing],
                machine: widget.machine,
                onStore: widget.onStoreTheMissing,
              ),
          ],
          if (subtree != null && !subtree.addressConfirmed) ..._toKeep(subtree),
          if (said != null && widget.subtrees.acting == directory)
            Reading(words: said.words)
          else if (said != null)
            Text(said.words, style: said.wrong ? TextStyle(color: scheme.error) : null),
          if (subtree != null && subtree.addressConfirmed)
            Wrap(
              spacing: Space.small,
              children: <Widget>[
                if (widget.subtrees.mayBringCurrent(subtree))
                  OutlinedButton(
                    key: ValueKey<String>('subtree-pull $directory'),
                    onPressed: widget.subtrees.busy ? null : () => widget.subtrees.bringCurrent(subtree),
                    child: const Text('Bring it current'),
                  ),
                if (subtree.addressFrom == 'kept')
                  TextButton(
                    key: ValueKey<String>('subtree-forget $directory'),
                    onPressed: widget.subtrees.busy ? null : () => unawaited(widget.subtrees.forget(directory)),
                    child: const Text('Forget its address'),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// The address to keep, suggested or typed, with the one press that keeps it.
  List<Widget> _toKeep(Subtree subtree) {
    final directory = subtree.directory;
    final address = widget.subtrees.addressIn(subtree);
    // What the machine suggests is shown once it is read, but never put over what is being typed.
    if (_address.text != address) _address.text = address;
    final branch = widget.subtrees.branchIn(subtree);
    return <Widget>[
      TextField(
        key: ValueKey<String>('subtree-address $directory'),
        controller: _address,
        decoration: const InputDecoration(labelText: 'Its address, as git reaches it'),
        onChanged: (typed) => widget.subtrees.typeAddress(directory, typed),
      ),
      Text(
        'Kept with ${branch == null ? 'its default branch' : 'the branch ${saidShown(branch)}'}, on ${widget.machine} '
        'alone and never in the repository.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      OutlinedButton(
        key: ValueKey<String>('subtree-keep $directory'),
        onPressed: widget.subtrees.busy ? null : () => unawaited(widget.subtrees.keep(subtree)),
        child: const Text('Keep it on this machine'),
      ),
    ];
  }
}

/// Where [subtree] comes from, its branch and whether it is squashed, in one line.
String _whereFrom(Subtree subtree) => <String>[
  if (subtree.address case final address?) ...<String>[
    if (subtree.addressConfirmed) addressShown(address) ?? addressNotShown,
    switch (subtree.addressFrom) {
      'kept' => 'kept on this machine',
      'made' => 'as Porelo made the checkout',
      'remote' when subtree.remote != null => 'suggested by the checkout’s remote ${saidShown(subtree.remote!)}',
      'remote' => 'suggested by a remote of the checkout',
      'project' => 'suggested by the project’s file',
      final String other => 'suggested, found by “${saidShown(other)}”',
      null => 'suggested; the machine did not say by what',
    },
  ],
  if (subtree.branch case final branch?) saidShown(branch) else 'no branch known',
  if (subtree.squashed) 'squashed' else 'not squashed',
].join(' · ');

/// Whether [subtree]'s source moved on, in words; null while there is no address that could have been asked.
String? _moved(Subtree subtree) => switch (subtree.moved) {
  true when subtree.addressConfirmed => 'Its source’s branch moved on since.',
  true => 'Its source’s branch moved on since; keep its address first to bring it current.',
  false => 'At the newest commit of its source’s branch.',
  null when subtree.address == null && subtree.movedWhy == null => null,
  null => switch (saidShown(subtree.movedWhy ?? '')) {
    '' => 'Whether its source moved on could not be checked.',
    final why => 'Whether its source moved on could not be checked: $why',
  },
};

/// What the machine found of a directory of a checkout, in words; null where it takes part without a warning.
String? checkoutCheckWords(SourceCheck check) {
  if (check.outcome != SourceOutcome.submodule) return sourceCheckWords(check);
  final detail = saidShown(check.detail);
  const words = 'It is a submodule, which cannot take part beside a subtree.';
  return detail.isEmpty ? words : '$words $detail';
}

/// The subtrees a start works on, for the review: each with its address, its branch and what nobody could check of it.
List<String> subtreesSummary(CheckoutSubtrees subtrees) => <String>[
  for (final row in subtrees.rows) ...<String>[
    <String>[
      'With ${saidShown(row.directory)}/',
      if (row.subtree case final subtree? when subtree.addressConfirmed) ...<String>[
        addressShown(subtree.address!) ?? addressNotShown,
        if (subtree.branch case final branch?) saidShown(branch),
      ],
    ].join(', '),
    for (final check in row.checks) ?checkoutCheckWords(check),
  ],
];
