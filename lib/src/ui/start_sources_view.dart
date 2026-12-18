import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/shown_address.dart';
import '../app/shown_text.dart';
import '../app/start_sources.dart';
import '../app/start_work.dart';
import 'missing_credentials_view.dart';
import 'pick_a_file.dart';
import 'reading.dart';
import 'tokens.dart';

/// What a way is called in its choice and in the review.
String startWayWords(StartWay way) => switch (way) {
  StartWay.oneRepository => 'One repository',
  StartWay.myForges => 'From my forges',
  StartWay.theProjects => 'The project’s',
};

/// The ways offered for [starting]: the project's own only where it has several to put together.
List<StartWay> waysOffered(StartWork starting) => <StartWay>[
  StartWay.oneRepository,
  StartWay.myForges,
  if (starting.offeredRepositories.length > 1 && starting.project?.name != defaultProject) StartWay.theProjects,
];

/// Where the repositories of a start come from, and for several of them which, at which branch and in which new
/// checkout.
class StartSourcesPanel extends StatelessWidget {
  /// Constructor taking the start, what it is chosen from, the machine's name, and the fields for one repository.
  const StartSourcesPanel({
    required this.starting,
    required this.sources,
    required this.machine,
    required this.oneRepository,
    this.thisComputer = false,
    this.pickAFolder = pickFolderWithTheDesktop,
    this.onStoreTheMissing,
    super.key,
  });

  /// The start being made.
  final StartWork starting;

  /// What its repositories are chosen from.
  final StartSources sources;

  /// The machine's name, as the window shows it.
  final String machine;

  /// What is asked for a start in one repository.
  final Widget oneRepository;

  /// Whether the work runs on this computer: only there does a folder picked here mean anything.
  final bool thisComputer;

  /// Asks the desktop for the folder the new checkout is made in.
  final PickAFolder pickAFolder;

  /// Runs on the machine the command it named for a credential it lacks, then asks again; null where not offered.
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ways = waysOffered(starting);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Where the repositories come from', style: text.labelLarge),
        const SizedBox(height: Space.tight),
        Wrap(
          spacing: Space.small,
          runSpacing: Space.tight,
          children: <Widget>[
            for (final way in ways)
              ChoiceChip(
                key: Key('start-way-${way.name}'),
                label: Text(startWayWords(way)),
                selected: starting.way == way,
                onSelected: (_) => unawaited(starting.chooseWay(way)),
              ),
          ],
        ),
        const SizedBox(height: Space.normal),
        if (!starting.inANewCheckout)
          oneRepository
        else if (starting.askingAboutTheWay)
          Reading(words: 'Asking $machine whether it starts work this way…')
        else if (starting.wayProblem case final problem?)
          Text(
            problem,
            key: const Key('start-way-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        else ...<Widget>[
          if (starting.way == StartWay.myForges)
            _FromMyForges(starting: starting, sources: sources, machine: machine)
          else
            _TheProjects(starting: starting),
          const SizedBox(height: Space.normal),
          if (starting.sources.isNotEmpty) ...<Widget>[
            Text('${starting.sources.length} chosen', key: const Key('start-sources-chosen'), style: text.labelLarge),
            for (final (at, source) in starting.sources.indexed)
              _ChosenRow(
                key: ValueKey<String>('start-source ${source.address}'),
                starting: starting,
                sources: sources,
                source: source,
                check: starting.sourceChecks.elementAtOrNull(at),
                machine: machine,
                onStoreTheMissing: onStoreTheMissing,
              ),
            const SizedBox(height: Space.normal),
            _TheNewCheckout(
              starting: starting,
              sources: sources,
              machine: machine,
              thisComputer: thisComputer,
              pickAFolder: pickAFolder,
            ),
          ],
        ],
      ],
    );
  }
}

/// The repositories the person's forges serve, searched and read on, with every forge that could not answer.
class _FromMyForges extends StatefulWidget {
  const _FromMyForges({required this.starting, required this.sources, required this.machine});

  final StartWork starting;
  final StartSources sources;
  final String machine;

  @override
  State<_FromMyForges> createState() => _FromMyForgesState();
}

class _FromMyForgesState extends State<_FromMyForges> {
  late final TextEditingController _search = TextEditingController(text: widget.sources.reached.search);

  @override
  void initState() {
    super.initState();
    if (widget.sources.reached.answer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.sources.reached.read());
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.sources.reached,
    builder: (context, _) {
      final reached = widget.sources.reached;
      final text = Theme.of(context).textTheme;
      final refused = reached.answer?.refused ?? const <ForgeRefusal>[];
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            key: const Key('start-forges-search'),
            controller: _search,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Type to narrow the list'),
            onChanged: reached.searchFor,
          ),
          for (final (at, each) in refused.indexed)
            Padding(
              padding: const EdgeInsets.only(top: Space.small),
              child: Text(
                forgeRefusalWords(each),
                key: ValueKey<String>('start-forge-refused $at'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (reached.rows.isNotEmpty) _Rows(count: reached.rows.length, row: (at) => _reachedRow(reached.rows[at])),
          if (reached.asking) Reading(words: 'Asking ${widget.machine} what your forges serve…'),
          if (reached.answer != null)
            Text(
              reached.rows.isNotEmpty
                  ? howManyShown(reached, one: 'repository', many: 'repositories')
                  : reached.rowsFor.isNotEmpty
                  ? 'Nothing ${refused.isEmpty ? 'here' : 'in the forges that answered'} matches.'
                  : refused.isEmpty && reached.complete
                  ? 'Your forges serve no repository to the credentials kept on ${widget.machine}.'
                  : 'No repository could be listed.',
              key: const Key('start-forges-count'),
              style: text.bodySmall,
            ),
          _MoreOrAgain(list: reached, id: 'start-forges'),
        ],
      );
    },
  );

  Widget _reachedRow(ReachedRepository each) {
    final starting = widget.starting;
    final chosen = starting.sources.any((source) => source.address == each.https);
    final empty = each.defaultBranch == null;
    return CheckboxListTile(
      key: ValueKey<String>('start-forge-repository ${each.fullName}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(nameShown(each.fullName)),
      subtitle: Text(
        <String>[
          saidShown(each.instance),
          if (empty) 'empty, so nothing can start from it',
          if (each.push == false) 'you may not push there',
        ].join(' · '),
      ),
      value: chosen,
      onChanged: empty && !chosen
          ? null
          : (wanted) {
              if (wanted ?? false) {
                widget.sources.defaults[each.https] = each.defaultBranch!;
                starting.putIn(ChosenSource(each.https));
              } else {
                starting.takeOut(each.https);
              }
            },
    );
  }
}

/// The project's repositories this machine has, each to be put into the new checkout.
class _TheProjects extends StatelessWidget {
  const _TheProjects({required this.starting});

  final StartWork starting;

  @override
  Widget build(BuildContext context) {
    final names = starting.offeredRepositories;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Rows(
          count: names.length,
          row: (at) => CheckboxListTile(
            key: ValueKey<String>('start-project-repository ${names[at]}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(nameShown(names[at])),
            value: starting.sources.any((source) => source.address == names[at]),
            onChanged: (wanted) =>
                wanted ?? false ? starting.putIn(ChosenSource(names[at])) : starting.takeOut(names[at]),
          ),
        ),
        if (starting.notOfferedWords case final words?) Text(words, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Rows in a box of their own, so a long list never pushes what follows it out of reach.
class _Rows extends StatefulWidget {
  const _Rows({required this.count, required this.row});

  final int count;
  final Widget Function(int at) row;

  @override
  State<_Rows> createState() => _RowsState();
}

class _RowsState extends State<_Rows> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: Sizes.sourceRows),
    child: Scrollbar(
      controller: _scroll,
      child: ListView.builder(
        controller: _scroll,
        shrinkWrap: true,
        itemCount: widget.count,
        itemBuilder: (_, at) => widget.row(at),
      ),
    ),
  );
}

/// Why a list could not be read, with the way to try it again, or the way to the rest of it.
class _MoreOrAgain extends StatelessWidget {
  const _MoreOrAgain({required this.list, required this.id});

  final SearchedRows<Object?, Object?> list;
  final String id;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      if (list.problem case final problem?)
        Text(
          problem,
          key: Key('$id-problem'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      Wrap(
        spacing: Space.small,
        children: <Widget>[
          if (list.more)
            TextButton(
              key: Key('$id-more'),
              onPressed: list.asking ? null : () => unawaited(list.readOn()),
              child: Text(list.problem == null ? 'Show more' : 'Try again'),
            )
          else if (list.problem != null)
            TextButton(
              key: Key('$id-again'),
              onPressed: list.asking ? null : () => unawaited(list.read()),
              child: const Text('Try again'),
            ),
          if (list.answer != null)
            TextButton(
              key: Key('$id-afresh'),
              onPressed: list.asking ? null : () => unawaited(list.read(afresh: true)),
              child: const Text('Read it anew'),
            ),
        ],
      ),
    ],
  );
}

/// One repository chosen: its branch, its directory, and what the machine found of it.
class _ChosenRow extends StatefulWidget {
  const _ChosenRow({
    required this.starting,
    required this.sources,
    required this.source,
    required this.check,
    required this.machine,
    required this.onStoreTheMissing,
    super.key,
  });

  final StartWork starting;
  final StartSources sources;
  final ChosenSource source;
  final SourceCheck? check;
  final String machine;
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  @override
  State<_ChosenRow> createState() => _ChosenRowState();
}

class _ChosenRowState extends State<_ChosenRow> {
  late final TextEditingController _directory = TextEditingController(text: widget.source.takes);

  @override
  void dispose() {
    _directory.dispose();
    super.dispose();
  }

  BranchesOf get _of => branchesOfSource(widget.starting, widget.source);

  Future<void> _chooseABranch() async {
    final picked = await showDialog<({String? branch})>(
      context: context,
      builder: (_) => _BranchDialog(
        branches: widget.sources.branchesOf(_of),
        chosen: widget.source.branch,
        defaultBranch: widget.sources.defaults[widget.source.address],
        of: sourceShown(widget.source),
      ),
    );
    if (picked == null || !mounted) return;
    widget.starting.putIn(
      ChosenSource(widget.source.address, branch: picked.branch, directory: widget.source.directory),
    );
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final check = widget.check;
    final words = check == null ? null : sourceCheckWords(check);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.small),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: SelectableText(sourceShown(source))),
              IconButton(
                key: ValueKey<String>('start-source-remove ${source.address}'),
                tooltip: 'Take it out',
                icon: const Icon(Icons.close, size: Sizes.rowIcon),
                onPressed: () => widget.starting.takeOut(source.address),
              ),
            ],
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: InkWell(
                  key: ValueKey<String>('start-source-branch ${source.address}'),
                  onTap: () => unawaited(_chooseABranch()),
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Branch', suffixIcon: Icon(Icons.arrow_drop_down)),
                    child: ListenableBuilder(
                      listenable: widget.sources.branchesOf(_of),
                      builder: (_, _) => Text(
                        branchShown(source, widget.sources.defaultBranchOf(source.address, _of)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.small),
              Expanded(
                child: TextField(
                  key: ValueKey<String>('start-source-directory ${source.address}'),
                  controller: _directory,
                  decoration: const InputDecoration(labelText: 'Its directory in the checkout'),
                  onChanged: (typed) => widget.starting.putIn(
                    ChosenSource(
                      source.address,
                      branch: source.branch,
                      directory: typed.trim() == ChosenSource(source.address).takes ? null : typed.trim(),
                    ),
                    typed: true,
                  ),
                ),
              ),
            ],
          ),
          if (words != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.tight),
              child: Text(
                words,
                key: ValueKey<String>('start-source-said ${source.address}'),
                style: TextStyle(color: check!.ready ? scheme.tertiary : scheme.error),
              ),
            ),
          if (check?.missing case final missing? when !check!.ready)
            MissingCredentials(
              missing: <MissingCredential>[missing],
              machine: widget.machine,
              onStore: widget.onStoreTheMissing,
            ),
        ],
      ),
    );
  }
}

/// The branches of one repository, searched; answers the one chosen, its branch null for the default one.
class _BranchDialog extends StatefulWidget {
  const _BranchDialog({required this.branches, required this.chosen, required this.defaultBranch, required this.of});

  final SearchedRows<BranchListing, BranchRow> branches;
  final String? chosen;
  final String? defaultBranch;
  final String of;

  @override
  State<_BranchDialog> createState() => _BranchDialogState();
}

class _BranchDialogState extends State<_BranchDialog> {
  late final TextEditingController _search = TextEditingController(text: widget.branches.search);

  @override
  void initState() {
    super.initState();
    if (widget.branches.answer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.branches.read());
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Sizes.dialogSmall, maxHeight: Sizes.finderHeight),
      child: Padding(
        padding: const EdgeInsets.all(Space.wide),
        child: ListenableBuilder(
          listenable: widget.branches,
          builder: (context, _) {
            final branches = widget.branches;
            final byDefault = branches.answer?.defaultBranch ?? widget.defaultBranch;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('Branch of ${widget.of}', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: Space.small),
                TextField(
                  key: const Key('start-branches-search'),
                  controller: _search,
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Type to narrow the list',
                  ),
                  onChanged: branches.searchFor,
                ),
                // A repository without a branch has no default one either.
                if (byDefault != null || branches.rows.isNotEmpty || !branches.complete || branches.search.isNotEmpty)
                  ListTile(
                    key: const Key('start-branch-default'),
                    dense: true,
                    selected: widget.chosen == null,
                    title: Text(defaultBranchWords(byDefault)),
                    onTap: () => Navigator.of(context).pop((branch: null)),
                  ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: branches.rows.length,
                    itemBuilder: (context, at) => ListTile(
                      key: ValueKey<String>('start-branch ${branches.rows[at].name}'),
                      dense: true,
                      selected: branches.rows[at].name == widget.chosen,
                      title: Text(nameShown(branches.rows[at].name)),
                      onTap: () => Navigator.of(context).pop((branch: branches.rows[at].name)),
                    ),
                  ),
                ),
                if (branches.asking) const Reading(words: 'Asking for the branches…'),
                if (branches.answer != null)
                  Text(
                    branches.rows.isEmpty && branches.rowsFor.isEmpty
                        ? 'This repository has no branch.'
                        : howManyShown(branches, one: 'branch', many: 'branches'),
                    key: const Key('start-branches-count'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                _MoreOrAgain(list: branches, id: 'start-branches'),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Where the new checkout is made and what it is called.
class _TheNewCheckout extends StatefulWidget {
  const _TheNewCheckout({
    required this.starting,
    required this.sources,
    required this.machine,
    required this.thisComputer,
    required this.pickAFolder,
  });

  final StartWork starting;
  final StartSources sources;
  final String machine;
  final bool thisComputer;
  final PickAFolder pickAFolder;

  @override
  State<_TheNewCheckout> createState() => _TheNewCheckoutState();
}

class _TheNewCheckoutState extends State<_TheNewCheckout> {
  late final TextEditingController _name = TextEditingController(text: widget.starting.checkoutName);
  String? _place;

  @override
  void initState() {
    super.initState();
    unawaited(_readThePlace());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _readThePlace() async {
    final place = await widget.sources.placeForCheckouts();
    if (mounted) setState(() => _place = place);
  }

  Future<void> _chooseAFolder() async {
    final folder = await widget.pickAFolder(initialDirectory: widget.starting.checkoutFolder, title: 'Make it in here');
    if (folder != null && mounted) widget.starting.makeItIn(folder);
  }

  @override
  Widget build(BuildContext context) {
    final starting = widget.starting;
    final text = Theme.of(context).textTheme;
    // A suggestion that came in since is shown, but never put over what is being typed.
    if (_name.text.trim() != starting.checkoutName) _name.text = starting.checkoutName;
    final folder = starting.checkoutFolder;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('The new checkout', style: text.labelLarge),
        Text(
          placeWords(folder: folder, place: _place, machine: widget.machine),
          key: const Key('start-checkout-place'),
        ),
        if (widget.thisComputer)
          Wrap(
            spacing: Space.small,
            children: <Widget>[
              OutlinedButton(
                key: const Key('start-checkout-folder'),
                onPressed: () => unawaited(_chooseAFolder()),
                child: const Text('Choose folder'),
              ),
              if (folder != null)
                TextButton(
                  key: const Key('start-checkout-no-folder'),
                  onPressed: () => starting.makeItIn(null),
                  child: const Text('Use Porelo’s place'),
                ),
            ],
          ),
        TextField(
          key: const Key('start-checkout-name'),
          controller: _name,
          decoration: InputDecoration(labelText: 'Its name', errorText: starting.checkoutNameProblem, errorMaxLines: 3),
          onChanged: starting.callTheCheckout,
        ),
        const SizedBox(height: Space.small),
        Text(
          'Porelo makes this checkout with each repository in its own directory, as one squashed copy. The agent sees '
          'plain directories, without addresses or history. When the work is handed back, each repository gets only '
          'its own changes, as a branch of its own.',
          style: text.bodySmall,
        ),
      ],
    );
  }
}

/// Where the new checkout is made, in words: [folder] chosen here, else [machine]'s [place], null where not known.
String placeWords({required String? folder, required String? place, required String machine}) =>
    switch ((folder, place)) {
      (final String folder, _) => 'Made in ${saidShown(folder)}.',
      (_, final String place) => 'Made in ${saidShown(place)} on $machine, its place for checkouts.',
      _ => 'Made in $machine’s own place for checkouts.',
    };

/// [source] as it is shown: its address without user information, or the repository's name in the project.
String sourceShown(ChosenSource source) => source.address.contains(RegExp('[:/]'))
    ? addressShown(source.address) ?? addressNotShown
    : oneLineShown(source.address, most: mostSaidCharacters);

/// What a start in a new checkout works on, for the review: where the checkout is made, and each repository with its
/// branch, its directory and what nobody could check of it.
List<String> sourcesSummary(StartWork starting, StartSources? sources, {required String machine}) => <String>[
  startWayWords(starting.way),
  if (starting.sources.isEmpty) 'None is chosen yet.',
  for (final (at, source) in starting.sources.indexed) ...<String>[
    <String>[
      sourceShown(source),
      _inASentence(branchShown(source, sources?.defaultBranchOf(source.address, branchesOfSource(starting, source)))),
      'in ${saidShown(source.takes)}/',
    ].join(', '),
    if (starting.sourceChecks.elementAtOrNull(at) case final check? when check.ready) ?sourceCheckWords(check),
  ],
  if (starting.checkoutName.isNotEmpty)
    'A new checkout ${saidShown(starting.checkoutName)} in '
        '${starting.checkoutFolder == null ? '$machine’s place for checkouts' : saidShown(starting.checkoutFolder!)}',
];

String _inASentence(String branch) => branch.startsWith('The default') ? 't${branch.substring(1)}' : branch;

/// How the branches of [source] are asked for: by its name in the project, or by its address.
BranchesOf branchesOfSource(StartWork starting, ChosenSource source) => starting.way == StartWay.theProjects
    ? BranchesOf.repository(starting.project!.name, source.address)
    : BranchesOf.address(source.address);

/// The default branch, named where it is known.
String defaultBranchWords(String? name) =>
    name == null ? 'The default branch' : 'The default branch (${nameShown(name)})';

/// The branch [source] is taken at, as it is sent: the one named, else the default one.
String branchShown(ChosenSource source, String? defaultBranch) =>
    source.branch == null ? defaultBranchWords(defaultBranch) : nameShown(source.branch!);

/// [name], a branch's or a repository's, on one line. **Never cleaned as an address**, which would show another name
/// than the one sent.
String nameShown(String name) => lineShownWithin(name, mostSaidCharacters);
