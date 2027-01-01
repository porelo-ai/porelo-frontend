import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/checkout_subtrees.dart';
import '../app/shown_address.dart';
import '../app/shown_text.dart' show lineWhole;
import '../app/start_sources.dart';
import 'missing_credentials_view.dart';
import 'reading.dart';
import 'start_parts.dart';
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
          if (rows.isNotEmpty)
            Wrap(
              spacing: Space.small,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text('Subtrees found in it', style: text.titleSmall),
                Text(
                  subtrees.goBackWithIt
                      ? 'approved work in them goes back into ${saidShown(subtrees.checkoutName)} with the rest'
                      : 'each goes back to its own repository; the rest to ${saidShown(subtrees.checkoutName)}',
                  style: text.bodySmall,
                ),
              ],
            ),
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
          if (rows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.small),
              child: StartCard(
                padding: const EdgeInsets.symmetric(vertical: Space.tight),
                child: Column(
                  children: <Widget>[
                    for (final (at, row) in rows.indexed) ...<Widget>[
                      if (at > 0) const Divider(height: Sizes.divider),
                      _SubtreeRow(
                        key: ValueKey<String>('subtree ${row.directory}'),
                        subtrees: subtrees,
                        row: row,
                        machine: machine,
                        onStoreTheMissing: onStoreTheMissing,
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The subtrees of the checkout that may be brought up to their source, a line each with the press for it; nothing
/// where there is none.
class MovedSubtreesView extends StatelessWidget {
  /// Constructor taking what was read of the checkout.
  const MovedSubtreesView({required this.subtrees, super.key});

  /// What was read of the checkout, and what can be done to it.
  final CheckoutSubtrees subtrees;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wrong = text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final subtree in subtrees.behind)
          Padding(
            key: ValueKey<String>('subtree-moved ${subtree.directory}'),
            padding: const EdgeInsets.only(top: Space.small),
            child: WithItsButton(
              button: _bringCurrent(subtrees, subtree),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.tight,
                children: <Widget>[
                  Text('${lineWhole(subtree.directory)}/', style: text.bodyLarge),
                  if (_moved(subtree) case final words?) Text(words, style: text.bodySmall),
                  if (subtrees.saidOf(subtree.directory) case final said?)
                    if (subtrees.acting == subtree.directory)
                      Reading(words: said.words)
                    else
                      Text(said.words, style: said.wrong ? wrong : text.bodySmall),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The press that brings [subtree] up to its source's branch, where it may be.
Widget _bringCurrent(CheckoutSubtrees subtrees, Subtree subtree) => subtrees.mayBringCurrent(subtree)
    ? OutlinedButton(
        key: ValueKey<String>('subtree-pull ${subtree.directory}'),
        onPressed: subtrees.busy ? null : () => subtrees.bringCurrent(subtree),
        child: const Text('Bring it current'),
      )
    : const SizedBox.shrink();

/// One directory on a line with its sign: where it comes from, what holds it, and what can be done about that.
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

  /// Whether another address than the one suggested is being given.
  bool _another = false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  /// What only the person can settle in the line itself, which is no fault of the checkout's.
  static final _asked = <SourceOutcome>{SourceOutcome.addressUnknown, SourceOutcome.addressUnconfirmed};

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final tones = StateColours.of(scheme);
    final subtree = widget.row.subtree;
    final directory = widget.row.directory;
    final said = widget.subtrees.saidOf(directory);
    final holding = widget.row.checks.where((each) => !each.ready);
    final (icon, color, sign) = holding.isEmpty
        ? (Icons.check, tones.working, 'takes part')
        : holding.every((each) => _asked.contains(each.outcome))
        ? (Icons.warning_amber, tones.waiting, 'asks for its address')
        : (Icons.error_outline, scheme.error, 'cannot take part');
    final wrong = text.bodySmall?.copyWith(color: scheme.error);
    final doing = subtree == null ? const <Widget>[] : _doing(subtree, holds: holding.isNotEmpty);
    return LayoutBuilder(
      builder: (context, room) {
        final beside = room.maxWidth >= Sizes.sideBySide;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
          child: Row(
            spacing: Space.normal,
            children: <Widget>[
              Icon(icon, size: Sizes.pageInfo, color: color, semanticLabel: sign),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Space.tight,
                  children: <Widget>[
                    Text(
                      directory.isEmpty ? 'A directory the machine did not name' : '${saidShown(directory)}/',
                      style: text.bodyLarge,
                    ),
                    if (subtree != null && holding.every((each) => _asked.contains(each.outcome))) ...<Widget>[
                      Text(
                        _whereFrom(subtree, widget.subtrees.checkoutName, asked: !widget.subtrees.goBackWithIt),
                        style: text.bodySmall,
                      ),
                      if (_moved(subtree) case final words?) Text(words, style: text.bodySmall),
                    ],
                    for (final check in widget.row.checks)
                      if (_saidOf(check) case final words?) ...<Widget>[
                        Text(words, style: check.ready ? text.bodySmall : wrong),
                        if (check.missing case final missing? when !check.ready)
                          MissingCredentials(
                            missing: <MissingCredential>[missing],
                            machine: widget.machine,
                            onStore: widget.onStoreTheMissing,
                          ),
                      ],
                    if (subtree != null &&
                        !widget.subtrees.goBackWithIt &&
                        !subtree.addressConfirmed &&
                        (subtree.address == null || _another))
                      _itsAddress(subtree),
                    if (said != null && widget.subtrees.acting == directory)
                      Reading(words: said.words)
                    else if (said != null)
                      Text(said.words, style: said.wrong ? wrong : text.bodySmall),
                    if (!beside && doing.isNotEmpty) Wrap(spacing: Space.small, children: doing),
                  ],
                ),
              ),
              if (beside) ...doing,
            ],
          ),
        );
      },
    );
  }

  /// What the machine's [check] says in the line; null where the line says it already.
  String? _saidOf(SourceCheck check) => switch (check.outcome) {
    SourceOutcome.addressUnknown || SourceOutcome.addressUnconfirmed => null,
    SourceOutcome.notSquashed =>
      'Added without --squash: its whole history would reach the agent. Add it again squashed.',
    _ => checkoutCheckWords(check),
  };

  /// What can be done to [subtree] at the end of its line.
  List<Widget> _doing(Subtree subtree, {required bool holds}) {
    final directory = subtree.directory;
    final busy = widget.subtrees.busy;
    return <Widget>[
      if (!widget.subtrees.goBackWithIt &&
          !subtree.addressConfirmed &&
          subtree.address != null &&
          !_another) ...<Widget>[
        OutlinedButton(
          key: ValueKey<String>('subtree-keep $directory'),
          onPressed: busy ? null : () => unawaited(widget.subtrees.keep(subtree)),
          child: const Text('Confirm'),
        ),
        IconButton(
          key: ValueKey<String>('subtree-another $directory'),
          tooltip: 'Give another address',
          icon: const Icon(Icons.edit_outlined, size: Sizes.rowIcon),
          onPressed: busy ? null : () => setState(() => _another = true),
        ),
      ],
      if (widget.subtrees.mayBringCurrent(subtree)) _bringCurrent(widget.subtrees, subtree),
      if (subtree.addressFrom == 'kept' && !holds)
        IconButton(
          key: ValueKey<String>('subtree-forget $directory'),
          tooltip: 'Forget its address',
          icon: const Icon(Icons.close, size: Sizes.rowIcon),
          onPressed: busy ? null : () => unawaited(widget.subtrees.forget(directory)),
        ),
    ];
  }

  /// The field its address is typed in, with the press that keeps it.
  Widget _itsAddress(Subtree subtree) {
    final directory = subtree.directory;
    final address = widget.subtrees.addressIn(subtree);
    // What the machine suggests is shown once it is read, but never put over what is being typed.
    if (_address.text != address) _address.text = address;
    return WithItsButton(
      button: OutlinedButton(
        key: ValueKey<String>('subtree-keep $directory'),
        onPressed: widget.subtrees.busy ? null : () => unawaited(widget.subtrees.keep(subtree)),
        child: const Text('Confirm'),
      ),
      child: Semantics(
        label: 'Address of ${saidShown(directory)}',
        child: TextField(
          key: ValueKey<String>('subtree-address $directory'),
          controller: _address,
          decoration: const InputDecoration(isDense: true, hintText: 'Its address, as git reaches it'),
          onChanged: (typed) => widget.subtrees.typeAddress(directory, typed),
        ),
      ),
    );
  }
}

/// Where [subtree] of the checkout called [checkout] comes from, its branch and whether it is squashed, in one line;
/// [asked] is whether its address is needed.
String _whereFrom(Subtree subtree, String checkout, {required bool asked}) => subtree.address == null
    ? 'No remote of ${saidShown(checkout)} holds where it came from.'
          '${asked ? ' Asked once, kept on this machine, never in the repository.' : ''}'
    : <String>[
        switch (subtree.addressFrom) {
          'kept' => 'kept on this machine',
          'made' => 'as Porelo made the checkout',
          'remote' when subtree.remote != null => 'from its remote ${saidShown(subtree.remote!)}',
          'remote' => 'from a remote of the checkout',
          'project' => 'from the project’s file',
          final String other => 'found by “${saidShown(other)}”',
          null => 'the machine did not say by what it was found',
        },
        addressInShort(suggestedAddress(subtree) ?? subtree.address!),
        if (subtree.branch case final branch?) saidShown(branch) else 'no branch known',
        if (subtree.squashed) 'squashed' else 'not squashed',
      ].join(' · ');

/// Whether [subtree]'s source moved on, in words; null where nothing is to be said: it did not, or its address is still
/// to be confirmed.
String? _moved(Subtree subtree) => switch (subtree.moved) {
  _ when !subtree.addressConfirmed => null,
  true => 'Its source’s branch moved on since.',
  false => null,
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
