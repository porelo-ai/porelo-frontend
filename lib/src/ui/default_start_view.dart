import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/branch_review.dart';
import '../app/default_sources.dart';
import '../app/shown_address.dart';
import '../app/shown_text.dart';
import '../app/start_sources.dart';
import 'field_column.dart';
import 'pull_request_field.dart';
import 'reading.dart';
import 'start_parts.dart';
import 'tokens.dart';

/// What a place Default's repository is named in is called, on the machine called [machine].
String defaultPlaceWords(DefaultPlace place, {required String machine, required bool thisComputer}) => switch (place) {
  DefaultPlace.checkout => thisComputer ? 'On this machine' : 'On ${saidShown(machine)}',
  DefaultPlace.before => 'Worked on before',
  DefaultPlace.address => 'By its address',
};

/// The one repository a start in Default works on: a checkout on the machine, one worked on before, or its address.
class DefaultStartPanel extends StatefulWidget {
  /// Constructor taking what is chosen and the subtrees of the checkout, shown under it.
  const DefaultStartPanel({
    required this.sources,
    this.subtrees,
    this.underTheReviewsClass,
    this.branchesOf,
    super.key,
  });

  /// The branches of the repository at an address; null where no branch is offered.
  final SearchedRows<BranchListing, BranchRow> Function(String address)? branchesOf;

  /// What is chosen, and what can be.
  final DefaultSources sources;

  /// The subtrees of the checkout the work starts in; null where none are shown.
  final Widget? subtrees;

  /// Why a review cannot start in the class chosen, shown under the choice; null where nothing says so.
  final Widget? underTheReviewsClass;

  @override
  State<DefaultStartPanel> createState() => _DefaultStartPanelState();
}

class _DefaultStartPanelState extends State<DefaultStartPanel> {
  final _address = TextEditingController();
  final _name = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    super.dispose();
  }

  static TextEditingController _showing(TextEditingController field, String value) {
    if (field.text != value) field.text = value;
    return field;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.sources,
    builder: (context, _) {
      final sources = widget.sources;
      final scheme = Theme.of(context).colorScheme;
      return FieldColumn(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (sources.problem case final problem? when sources.speaksOfThis)
            Text(
              problem,
              key: const Key('default-problem'),
              style: TextStyle(color: scheme.error),
            ),
          if (sources.said case final said? when sources.speaksOfThis) Text(said, key: const Key('default-said')),
          ...switch (sources.place) {
            DefaultPlace.checkout => _checkout(context),
            DefaultPlace.before => _before(context),
            DefaultPlace.address => _byAddress(context),
          },
          if (sources.busy) Text('Asking ${sources.machineName}…', key: const Key('default-asking')),
          if (sources.pullRequest case final chosen? when !sources.busy) ...<Widget>[
            _ReviewSaid(sources: sources, chosen: chosen),
            _ReviewClassChoice(sources: sources, chosen: chosen),
            ?widget.underTheReviewsClass,
          ] else if (sources.offersTheClass && !sources.busy)
            _ClassChoice(sources: sources),
          ?widget.subtrees,
        ],
      );
    },
  );

  List<Widget> _checkout(BuildContext context) {
    final sources = widget.sources;
    final folder = sources.folder;
    return <Widget>[
      if (sources.inAVmOfThisMac)
        const Text(
          'The folders of this Mac are closed to the VM, so a checkout in one of them cannot be used here. Clone the '
          'repository a second time inside the VM: approved work arrives in that clone, and you push it from there.',
          key: Key('default-vm-folders'),
        ),
      CheckoutCard(
        folder: folder,
        checkout: sources.checkout,
        onChoose: sources.busy ? null : () => unawaited(sources.pickACheckout()),
        branch: _branch(),
      ),
      for (final (at, note) in sources.notes.indexed)
        SelectableText(lineWhole(withoutAddressSecrets(note)), key: ValueKey<String>('default-note $at')),
      if (folder != null && !sources.busy) ...<Widget>[
        // A machine that refuses the name git gives it leaves a person here no other way on.
        if (sources.problem != null || sources.name.isNotEmpty) _itsName(),
      ],
    ];
  }

  /// The field of the branch the start goes out from; null where none is offered.
  Widget? _branch() {
    final here = widget.sources.checkout;
    final of = widget.branchesOf;
    final branch = here?.branch;
    if (here == null || branch == null) return null;
    Widget pullRequest(double width) => PullRequestField(
      reviewerShown: widget.sources.reviewerShown,
      open: widget.sources.pullRequests,
      chosen: widget.sources.pullRequest,
      branch: branch,
      onChosen: widget.sources.pickPullRequest,
      width: width,
    );
    if (of == null || here.origin.isEmpty) {
      return widget.sources.hasPullRequests
          ? LayoutBuilder(builder: (context, room) => pullRequest(room.maxWidth))
          : null;
    }
    final branches = of(here.origin);
    Widget field(double width) => BranchField(
      address: here.origin,
      branches: branches,
      chosen: branch,
      defaultBranch: null,
      width: width,
      label: 'Branch',
      onChosen: (chosen) {
        final named = chosen ?? branches.answer?.defaultBranch;
        if (named != null) widget.sources.chooseBranch(named);
      },
    );
    return LayoutBuilder(
      builder: (context, room) {
        if (room.maxWidth < Sizes.sideBySide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.normal,
            children: <Widget>[field(room.maxWidth), pullRequest(room.maxWidth)],
          );
        }
        // Under the checkout's name; the pull request takes the larger part, for its title.
        const indent = Space.loose + Space.normal;
        final both = room.maxWidth - indent - Space.normal;
        return Padding(
          padding: const EdgeInsets.only(left: indent),
          child: Row(spacing: Space.normal, children: <Widget>[field(both * 2 / 5), pullRequest(both * 3 / 5)]),
        );
      },
    );
  }

  Widget _itsName() => TextField(
    key: const Key('default-name'),
    controller: _showing(_name, widget.sources.name),
    enabled: !widget.sources.busy,
    decoration: const InputDecoration(labelText: 'What its tasks name it (optional)', border: OutlineInputBorder()),
    onChanged: widget.sources.callIt,
  );

  List<Widget> _before(BuildContext context) {
    final sources = widget.sources;
    final repositories = sources.repositories;
    if (repositories == null) {
      return <Widget>[
        if (sources.notRead case final why?)
          Text(
            why,
            key: const Key('default-not-read'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (sources.reading)
          Reading(words: 'Asking ${sources.machineName} which repositories default holds…')
        else
          TextButton(
            key: const Key('default-again'),
            onPressed: () => unawaited(sources.read()),
            child: const Text('Try again'),
          ),
      ];
    }
    if (repositories.isEmpty) {
      return const <Widget>[Text('None was worked on in the Default project yet.', key: Key('default-none'))];
    }
    return <Widget>[
      StartCard(
        padding: const EdgeInsets.symmetric(vertical: Space.small),
        child: RadioGroup<String>(
          groupValue: sources.held,
          onChanged: (chosen) => chosen == null ? null : sources.chooseHeld(chosen),
          child: Column(
            children: <Widget>[
              for (final each in repositories)
                RadioListTile<String>(
                  key: ValueKey<String>('default-repository ${each.name}'),
                  value: each.name,
                  enabled: !sources.busy,
                  title: Text(saidShown(each.name)),
                  subtitle: Text(each.comesFromAndGoes),
                  secondary: IconButton(
                    key: ValueKey<String>('default-remove ${each.name}'),
                    tooltip: 'Take it out of default',
                    icon: const Icon(Icons.remove_circle_outline, size: Sizes.rowIcon),
                    onPressed: sources.busy ? null : () => unawaited(sources.takeOut(each)),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _byAddress(BuildContext context) {
    final sources = widget.sources;
    return <Widget>[
      // Two ways to fill the same field, side by side: typed, or picked at a forge.
      if (sources.picksAtAForge)
        WithItsButton(
          button: OutlinedButton(
            key: const Key('default-pick'),
            onPressed: sources.busy ? null : () => unawaited(sources.pickAtAForge()),
            child: const Text('or pick it at a forge'),
          ),
          child: _itsAddress(),
        )
      else
        _itsAddress(),
      _itsName(),
    ];
  }

  Widget _itsAddress() => TextField(
    key: const Key('default-address'),
    controller: _showing(_address, widget.sources.address),
    enabled: !widget.sources.busy,
    decoration: const InputDecoration(labelText: 'Its address, as git reaches it', border: OutlineInputBorder()),
    onChanged: widget.sources.typeAddress,
  );
}

/// What a start with a pull request picked does, where work says how it leaves the machine.
class _ReviewSaid extends StatelessWidget {
  const _ReviewSaid({required this.sources, required this.chosen});

  final DefaultSources sources;

  final OpenPullRequest chosen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final by = chosen.reviewedBy;
    final which = pullRequestWords(chosen);
    return StartCard(
      child: Row(
        spacing: Space.normal,
        children: <Widget>[
          Icon(Icons.rate_review_outlined, color: Theme.of(context).colorScheme.primary),
          Expanded(
            child: Text(
              by == null ? 'An agent reviews $which' : '${sources.reviewerShown(by)} reviews $which again',
              key: const Key('review-said'),
              style: text.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether what the agent of a review says and changes waits for the person or goes out at once. A task that reviewed the
/// pull request before keeps its class, which is then shown and not chosen.
class _ReviewClassChoice extends StatelessWidget {
  const _ReviewClassChoice({required this.sources, required this.chosen});

  final DefaultSources sources;
  final OpenPullRequest chosen;

  @override
  Widget build(BuildContext context) {
    final kept = sources.reviewersClass;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: <Widget>[
        StartCard(
          padding: const EdgeInsets.symmetric(vertical: Space.small),
          child: RadioGroup<bool>(
            groupValue: sources.online,
            onChanged: (online) => online == null ? null : sources.goOnline(chosen: online),
            child: Column(
              children: <Widget>[
                RadioListTile<bool>(
                  key: const Key('class-guarded'),
                  value: false,
                  enabled: kept == null,
                  title: const Text('Guarded'),
                  subtitle: const Text(BranchReview.guarded),
                ),
                RadioListTile<bool>(
                  key: const Key('class-online'),
                  value: true,
                  enabled: kept == null,
                  title: const Text('Online'),
                  subtitle: const Text(BranchReview.online),
                ),
              ],
            ),
          ),
        ),
        if (chosen.reviewedBy case final by?)
          Text(
            kept == null
                ? '${sources.reviewerShown(by)} reviewed it before, and whether it is guarded or online is not known here. A task '
                      'keeps its class, so the machine refuses another review by it in the other one.'
                : '${sources.reviewerShown(by)} reviewed it before and is $kept. A task keeps its class, so another review by it '
                      'cannot change that.',
            key: const Key('review-class-kept'),
          ),
      ],
    );
  }
}

/// Whether the work of a start from a checkout waits for a review or goes to the central forge at once.
class _ClassChoice extends StatelessWidget {
  const _ClassChoice({required this.sources});

  final DefaultSources sources;

  @override
  Widget build(BuildContext context) {
    final central = sources.central;
    final reachable = central != null && central.isNotEmpty;
    return StartCard(
      padding: const EdgeInsets.symmetric(vertical: Space.small),
      child: RadioGroup<bool>(
        groupValue: sources.online,
        onChanged: (chosen) => chosen == null ? null : sources.goOnline(chosen: chosen),
        child: Column(
          children: <Widget>[
            const RadioListTile<bool>(
              key: Key('class-guarded'),
              value: false,
              title: Text('Guarded'),
              subtitle: Text('Into the checkout as porelo/<task> after your review. You push it from there.'),
            ),
            RadioListTile<bool>(
              key: const Key('class-online'),
              value: true,
              enabled: reachable,
              title: const Text('Online'),
              subtitle: Text(switch (central) {
                null => sources.centralNotRead ?? 'Asking ${sources.machineName} where it would go…',
                '' => 'Not possible: the checkout names no central forge, and it has no origin.',
                final address =>
                  'Each push goes at once to the central forge at ${addressInShort(address)}, without a review.',
              }),
            ),
          ],
        ),
      ),
    );
  }
}
