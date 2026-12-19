import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/default_sources.dart';
import '../app/project_checkout.dart';
import '../app/shown_address.dart';
import '../app/shown_text.dart';
import '../app/start_sources.dart';
import '../app/start_work.dart';
import 'default_start_view.dart';
import 'missing_credentials_view.dart';
import 'pick_a_file.dart';
import 'reading.dart';
import 'start_parts.dart';
import 'tokens.dart';

/// What a way is called in its choice and in the review.
String startWayWords(StartWay way) => switch (way) {
  StartWay.oneRepository => 'One repository',
  StartWay.myForges => 'From my forges',
  StartWay.theProjects => 'The project’s',
};

/// Where the repositories of a start come from, and for several of them which, at which branch and in which new
/// checkout.
class StartSourcesPanel extends StatelessWidget {
  /// Constructor taking the start, what it is chosen from, the machine's name, what names the one repository of a start
  /// in Default or a checkout here of the project's, and the subtrees of the checkout it starts in.
  const StartSourcesPanel({
    required this.starting,
    required this.sources,
    required this.machine,
    this.inDefault,
    this.ofTheProject,
    this.subtrees,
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

  /// What names the one repository of a start in Default, each of its places a tab; null for any other start.
  final DefaultSources? inDefault;

  /// What names a project's repository by a checkout on this computer; null where the work runs elsewhere, and in
  /// Default.
  final ProjectCheckout? ofTheProject;

  /// The subtrees of the checkout the work starts in; null where none are shown.
  final Widget? subtrees;

  /// Whether the work runs on this computer: only there does a folder picked here mean anything.
  final bool thisComputer;

  /// Asks the desktop for the folder the new checkout is made in.
  final PickAFolder pickAFolder;

  /// Runs on the machine the command it named for a credential it lacks, then asks again; null where not offered.
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  ({String id, String words, bool shown, VoidCallback? choose}) _way(StartWay way) => (
    id: way.name,
    words: startWayWords(way),
    shown: starting.way == way,
    choose: (inDefault?.busy ?? false) || (ofTheProject?.busy ?? false)
        ? null
        : () {
            ofTheProject?.hide(another: true);
            unawaited(starting.chooseWay(way));
          },
  );

  bool get _fromACheckout => !starting.inANewCheckout && (ofTheProject?.shown ?? false);

  /// The tabs of a start in a project: a checkout here, the person's forges, and its own repositories.
  List<({String id, String words, bool shown, VoidCallback? choose})> _ofAProject() {
    final here = ofTheProject;
    final held = here?.busy ?? false;
    void back() {
      if (starting.way == StartWay.myForges) unawaited(starting.chooseWay(StartWay.oneRepository));
    }

    return <({String id, String words, bool shown, VoidCallback? choose})>[
      if (here != null)
        (
          id: DefaultPlace.checkout.name,
          words: defaultPlaceWords(DefaultPlace.checkout),
          shown: _fromACheckout,
          choose: held ? null : here.show,
        ),
      _way(StartWay.myForges),
      (
        id: StartWay.theProjects.name,
        words: startWayWords(StartWay.theProjects),
        shown: starting.way != StartWay.myForges && !_fromACheckout,
        choose: held
            ? null
            : () {
                back();
                here?.hide();
              },
      ),
    ];
  }

  ({String id, String words, bool shown, VoidCallback? choose}) _place(DefaultSources from, DefaultPlace place) => (
    id: place.name,
    words: defaultPlaceWords(place),
    shown: !starting.inANewCheckout && from.place == place,
    choose: from.busy
        ? null
        : () {
            from.choosePlace(place);
            unawaited(starting.chooseWay(StartWay.oneRepository));
          },
  );

  Widget _tabs(BuildContext context) => StartTabs(
    tabs: switch (inDefault) {
      final from? => [
        if (from.thisComputer) _place(from, DefaultPlace.checkout),
        _way(StartWay.myForges),
        _place(from, DefaultPlace.before),
        _place(from, DefaultPlace.address),
      ],
      _ => _ofAProject(),
    },
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Where the repositories come from', style: text.titleSmall),
        const SizedBox(height: Space.tight),
        ListenableBuilder(
          listenable: Listenable.merge(<Listenable?>[inDefault, ofTheProject]),
          builder: (context, _) => _tabs(context),
        ),
        const SizedBox(height: Space.normal),
        if (starting.way == StartWay.myForges) ...<Widget>[
          if (_howTheWayStands(context) case final held?)
            held
          else ...<Widget>[
            _FromMyForges(starting: starting, sources: sources, machine: machine, onStoreTheMissing: onStoreTheMissing),
            ..._made(),
          ],
        ] else if (inDefault case final named? when !starting.inANewCheckout)
          DefaultStartPanel(sources: named, subtrees: subtrees)
        else if (_fromACheckout)
          ListenableBuilder(
            listenable: ofTheProject!,
            builder: (context, _) => _ProjectCheckoutPanel(checkout: ofTheProject!, subtrees: subtrees),
          )
        else if (starting.offeredRepositories.isEmpty && starting.sources.isEmpty) ...<Widget>[
          Text(starting.notOfferedWords ?? 'This machine names no repository of the project to choose.'),
        ] else ...<Widget>[
          _TheProjects(starting: starting, sources: sources, machine: machine, onStoreTheMissing: onStoreTheMissing),
          if (!starting.inANewCheckout)
            ?subtrees
          else if (_howTheWayStands(context) case final held?)
            Padding(
              padding: const EdgeInsets.only(top: Space.normal),
              child: held,
            )
          else
            ..._made(),
        ],
      ],
    );
  }

  /// What is said while several cannot be put together here, or not yet; null where they can.
  Widget? _howTheWayStands(BuildContext context) => starting.askingAboutTheWay
      ? Reading(words: 'Asking $machine whether it starts work this way…')
      : switch (starting.wayProblem) {
          final problem? => Text(
            problem,
            key: const Key('start-way-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          _ => null,
        };

  List<Widget> _made() => <Widget>[
    if (starting.sources.isNotEmpty) ...<Widget>[
      const SizedBox(height: Space.normal),
      _TheNewCheckout(
        starting: starting,
        sources: sources,
        machine: machine,
        thisComputer: thisComputer,
        pickAFolder: pickAFolder,
      ),
    ],
  ];
}

/// The checkout on this computer a start in a project goes out from.
class _ProjectCheckoutPanel extends StatelessWidget {
  const _ProjectCheckoutPanel({required this.checkout, required this.subtrees});

  final ProjectCheckout checkout;
  final Widget? subtrees;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.small,
    children: <Widget>[
      CheckoutCard(
        folder: checkout.folder,
        checkout: checkout.checkout,
        onChoose: checkout.busy ? null : () => unawaited(checkout.pick()),
      ),
      ?subtrees,
    ],
  );
}

/// The repositories the person's forges serve, searched and read on, with every forge that could not answer.
class _FromMyForges extends StatefulWidget {
  const _FromMyForges({
    required this.starting,
    required this.sources,
    required this.machine,
    required this.onStoreTheMissing,
  });

  final StartWork starting;
  final StartSources sources;
  final String machine;
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  @override
  State<_FromMyForges> createState() => _FromMyForgesState();
}

class _FromMyForgesState extends State<_FromMyForges> {
  /// Every forge and owner seen, which stay searched though a search finds nothing of theirs.
  final _owners = <String>{};

  Set<String> _searched(List<ReachedRepository> rows) => _owners
    ..addAll(<String>[
      for (final each in rows) '${forgeShown(each.instance)} ${nameShown(each.fullName.split('/').first)}',
    ]);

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
      final shown = <String>{for (final each in reached.rows) each.https};
      // One chosen stays in sight, whatever is looked for after.
      final apart = <ChosenSource>[
        for (final each in widget.starting.sources)
          if (!shown.contains(each.address)) each,
      ];
      final chosen = widget.starting.sources.length;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.small,
        children: <Widget>[
          TextField(
            key: const Key('start-forges-search'),
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search the repositories of my forges',
              border: const OutlineInputBorder(),
              suffixIconConstraints: const BoxConstraints(maxWidth: Sizes.forgesSearched),
              suffixIcon: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.normal),
                child: Text(
                  _searched(reached.rows).join(' · '),
                  key: const Key('start-forges-searched'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall,
                ),
              ),
            ),
            onChanged: reached.searchFor,
          ),
          for (final (at, each) in refused.indexed)
            Text(
              forgeRefusalWords(each),
              key: ValueKey<String>('start-forge-refused $at'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          StartCard(
            padding: const EdgeInsets.symmetric(vertical: Space.small),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (apart.isNotEmpty || reached.rows.isNotEmpty)
                  _Rows(
                    count: apart.length + reached.rows.length,
                    row: (at) =>
                        at < apart.length ? _apartRow(apart[at]) : _reachedRow(reached.rows[at - apart.length]),
                  ),
                if (reached.asking) _inTheCard(Reading(words: 'Asking ${widget.machine} what your forges serve…')),
                if (reached.answer != null || chosen > 0)
                  _inTheCard(
                    Text(
                      <String>[
                        if (chosen > 0) '$chosen chosen',
                        if (reached.answer != null && (reached.rows.isNotEmpty || chosen == 0))
                          reached.rows.isNotEmpty
                              ? _others(reached, chosen - apart.length)
                              : reached.rowsFor.isNotEmpty
                              ? 'Nothing ${refused.isEmpty ? 'here' : 'in the forges that answered'} matches.'
                              : refused.isEmpty && reached.complete
                              ? 'Your forges serve no repository to the credentials kept on ${widget.machine}.'
                              : 'No repository could be listed.',
                      ].where((each) => each.isNotEmpty).join(' · '),
                      key: const Key('start-forges-count'),
                      style: text.bodySmall,
                    ),
                  ),
                _inTheCard(MoreOrAgain(list: reached, id: 'start-forges')),
              ],
            ),
          ),
        ],
      );
    },
  );

  /// How many the search finds beside the [chosen] ones among them, with what keeps that from being all.
  String _others(SearchedRows<ForgeListing, ReachedRepository> reached, int chosen) {
    final others = (reached.found ?? reached.rows.length) - chosen;
    return othersWords(
      others,
      beside: widget.starting.sources.isNotEmpty,
      matching: reached.rowsFor,
      // A repository looked for and not found is not missing while the rest is still to be read.
      partly: <String>[
        if (reached.partly) ' in the forges that answered',
        if (reached.more) ', the rest not read yet',
      ].join(),
    );
  }

  ChosenSource? _chosen(String address) => widget.starting.sources.where((each) => each.address == address).firstOrNull;

  Widget _apartRow(ChosenSource source) => _SourceRow(
    key: ValueKey<String>('start-source ${source.address}'),
    id: 'start-source-chosen ${source.address}',
    title: sourceShown(source),
    comesFrom: null,
    address: source.address,
    source: source,
    starting: widget.starting,
    sources: widget.sources,
    machine: widget.machine,
    onStoreTheMissing: widget.onStoreTheMissing,
    onChosen: (_) => widget.starting.takeOut(source.address),
  );

  Widget _reachedRow(ReachedRepository each) {
    final source = _chosen(each.https);
    final empty = each.defaultBranch == null;
    return _SourceRow(
      key: ValueKey<String>('start-source ${each.https}'),
      id: 'start-forge-repository ${each.fullName}',
      title: nameShown(each.fullName.split('/').last),
      comesFrom: <String>[
        forgeShown(each.instance),
        nameShown(each.fullName),
        if (empty) 'empty, so nothing can start from it',
        if (each.push == false) 'you may not push there',
      ].join(' · '),
      address: each.https,
      source: source,
      starting: widget.starting,
      sources: widget.sources,
      machine: widget.machine,
      onStoreTheMissing: widget.onStoreTheMissing,
      onChosen: empty && source == null
          ? null
          : (wanted) {
              if (!wanted) return widget.starting.takeOut(each.https);
              widget.sources.defaults[each.https] = each.defaultBranch!;
              widget.starting.putIn(ChosenSource(each.https));
            },
    );
  }
}

Widget _inTheCard(Widget child) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: Space.normal),
  child: child,
);

/// The project's repositories this machine has, searched, each to be put into the new checkout.
class _TheProjects extends StatefulWidget {
  const _TheProjects({
    required this.starting,
    required this.sources,
    required this.machine,
    required this.onStoreTheMissing,
  });

  final StartWork starting;
  final StartSources sources;
  final String machine;
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  @override
  State<_TheProjects> createState() => _TheProjectsState();
}

class _TheProjectsState extends State<_TheProjects> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final starting = widget.starting;
    final text = Theme.of(context).textTheme;
    final all = starting.offeredRepositories;
    ChosenSource? source(String name) => starting.sources.where((each) => each.address == name).firstOrNull;
    final chosen = starting.chosenOfTheProject;
    final names = <String>[
      for (final name in all)
        if (chosen.contains(name) || name.toLowerCase().contains(_search)) name,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: <Widget>[
        TextField(
          key: const Key('start-project-search'),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: all.length == 1
                ? 'Search the project’s repositories'
                : 'Search the project’s ${all.length} repositories',
            border: const OutlineInputBorder(),
          ),
          onChanged: (typed) => setState(() => _search = typed.trim().toLowerCase()),
        ),
        StartCard(
          padding: const EdgeInsets.symmetric(vertical: Space.small),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _Rows(
                count: names.length,
                row: (at) => _SourceRow(
                  key: ValueKey<String>('start-source ${names[at]}'),
                  id: 'start-project-repository ${names[at]}',
                  title: nameShown(names[at]),
                  comesFrom: null,
                  address: names[at],
                  source: source(names[at]),
                  alone: !starting.inANewCheckout && chosen.contains(names[at]),
                  starting: starting,
                  sources: widget.sources,
                  machine: widget.machine,
                  onStoreTheMissing: widget.onStoreTheMissing,
                  onChosen: (wanted) => starting.chooseOfTheProject(names[at], wanted: wanted),
                ),
              ),
              _inTheCard(
                Text(
                  <String>[
                    if (chosen.isNotEmpty) '${chosen.length} chosen',
                    othersWords(names.length - chosen.length, beside: chosen.isNotEmpty, matching: _search),
                  ].where((each) => each.isNotEmpty).join(' · '),
                  key: const Key('start-project-count'),
                  style: text.bodySmall,
                ),
              ),
            ],
          ),
        ),
        if (starting.notOfferedWords case final words?) Text(words, style: text.bodySmall),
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
        padding: EdgeInsets.zero,
        itemCount: widget.count,
        itemBuilder: (_, at) => widget.row(at),
      ),
    ),
  );
}

/// One repository to choose; once chosen with its branch, its directory, and what the machine found of it.
class _SourceRow extends StatefulWidget {
  const _SourceRow({
    required this.id,
    required this.title,
    required this.comesFrom,
    required this.address,
    required this.source,
    required this.starting,
    required this.sources,
    required this.machine,
    required this.onStoreTheMissing,
    required this.onChosen,
    this.alone = false,
    super.key,
  });

  final String id;
  final String title;
  final String? comesFrom;
  final String address;
  final ChosenSource? source;
  final StartWork starting;
  final StartSources sources;
  final String machine;
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;
  final ValueChanged<bool>? onChosen;

  /// Whether it is the only one chosen, which is worked on in the machine's copy and has no branch or directory here.
  final bool alone;

  @override
  State<_SourceRow> createState() => _SourceRowState();
}

class _SourceRowState extends State<_SourceRow> {
  late final TextEditingController _directory = TextEditingController(text: widget.source?.takes);
  bool _naming = false;

  @override
  void initState() {
    super.initState();
    _readItsBranch();
  }

  @override
  void didUpdateWidget(_SourceRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source?.address != widget.source?.address) _readItsBranch();
  }

  /// Reads the branches of a chosen repository whose default one nobody named yet, so that its field names it.
  void _readItsBranch() {
    final source = widget.source;
    if (source == null || source.branch != null || widget.sources.defaults[source.address] != null) return;
    final branches = widget.sources.branchesOf(branchesOfSource(widget.starting, source));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && branches.answer == null && branches.problem == null) unawaited(branches.read());
    });
  }

  @override
  void dispose() {
    _directory.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final at = source == null ? -1 : widget.starting.sources.indexOf(source);
    final check = at < 0 ? null : widget.starting.checkOf(at);
    final words = check == null ? null : sourceCheckWords(check);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final choose = widget.onChosen;
    final says = <String>[?widget.comesFrom, if (source != null) '→ ${saidShown(source.takes)}/'].join(' ');
    // A directory another repository has is put right here, so its field opens by itself.
    final naming = source != null && (_naming || check?.outcome == SourceOutcome.directoryTaken);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.tight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            spacing: Space.small,
            children: <Widget>[
              Expanded(
                child: InkWell(
                  key: ValueKey<String>(widget.id),
                  onTap: choose == null ? null : () => choose(source == null && !widget.alone),
                  child: Row(
                    spacing: Space.small,
                    children: <Widget>[
                      Checkbox(
                        value: source != null || widget.alone,
                        onChanged: choose == null ? null : (wanted) => choose(wanted ?? false),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(widget.title, style: text.bodyLarge),
                            if (says.isNotEmpty) Text(says, style: text.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (source != null) ...<Widget>[
                IconButton(
                  key: ValueKey<String>('start-source-name ${source.address}'),
                  tooltip: 'Name its directory in the checkout',
                  icon: const Icon(Icons.edit_outlined, size: Sizes.rowIcon),
                  onPressed: () => setState(() => _naming = !_naming),
                ),
                BranchField(
                  address: source.address,
                  branches: widget.sources.branchesOf(branchesOfSource(widget.starting, source)),
                  chosen: source.branch,
                  defaultBranch: widget.sources.defaults[source.address],
                  onChosen: (branch) =>
                      widget.starting.putIn(ChosenSource(source.address, branch: branch, directory: source.directory)),
                ),
              ],
            ],
          ),
          if (naming)
            TextField(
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
          if (source != null && source.branch == null)
            ListenableBuilder(
              listenable: widget.sources.branchesOf(branchesOfSource(widget.starting, source)),
              builder: (context, _) => switch (whyNoDefaultBranch(
                widget.sources.branchesOf(branchesOfSource(widget.starting, source)),
                widget.sources.defaults[source.address],
              )) {
                final why? => Text(
                  'Its default branch could not be read: $why. The work starts from it all the same.',
                  key: ValueKey<String>('start-source-branch-said ${source.address}'),
                  style: text.bodySmall,
                ),
                _ => const SizedBox.shrink(),
              },
            ),
          if (words != null)
            Text(
              words,
              key: ValueKey<String>('start-source-said ${widget.address}'),
              style: TextStyle(color: check!.ready ? scheme.tertiary : scheme.error),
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

  @override
  void initState() {
    super.initState();
    unawaited(widget.sources.readThePlace());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _chooseAFolder() async {
    final folder = await widget.pickAFolder(initialDirectory: widget.starting.checkoutFolder, title: 'Make it in here');
    if (folder != null && mounted) widget.starting.makeItIn(folder);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.sources.place,
    builder: (context, _) => _fields(context, widget.sources.place.value),
  );

  Widget _fields(BuildContext context, String? place) {
    final starting = widget.starting;
    // A suggestion that came in since is shown, but never put over what is being typed.
    if (_name.text.trim() != starting.checkoutName) _name.text = starting.checkoutName;
    final folder = starting.checkoutFolder;
    final name = LabelledField(
      label: 'Its name',
      child: TextField(
        key: const Key('start-checkout-name'),
        controller: _name,
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          errorText: starting.checkoutNameProblem,
          errorMaxLines: 3,
        ),
        onChanged: starting.callTheCheckout,
      ),
    );
    final where = LabelledField(
      label: 'Make the checkout in',
      child: InputDecorator(
        decoration: const InputDecoration(border: OutlineInputBorder()),
        child: Text(
          saidShown(folder ?? place ?? '${widget.machine}’s own place'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
    final choose = OutlinedButton(
      key: const Key('start-checkout-folder'),
      onPressed: () => unawaited(_chooseAFolder()),
      child: const Text('Choose folder'),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: <Widget>[
        if (!widget.thisComputer)
          name
        else
          LayoutBuilder(
            builder: (context, room) => room.maxWidth < Sizes.sideBySide
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Space.small,
                    children: <Widget>[where, choose, name],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Space.small,
                    children: <Widget>[
                      Expanded(flex: 3, child: where),
                      Padding(
                        padding: const EdgeInsets.only(top: Space.wide + Space.small),
                        child: choose,
                      ),
                      Expanded(flex: 2, child: name),
                    ],
                  ),
          ),
        if (!widget.thisComputer || starting.way != StartWay.theProjects)
          Text(
            placeWords(place: place, machine: widget.machine, thisComputer: widget.thisComputer),
            key: const Key('start-checkout-place'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        _WhatPoreloMakes(starting: starting),
      ],
    );
  }
}

/// What becomes of the repositories chosen, before and after the work.
class _WhatPoreloMakes extends StatelessWidget {
  const _WhatPoreloMakes({required this.starting});

  final StartWork starting;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final many = starting.sources.length;
    const strong = TextStyle(fontWeight: FontWeight.w500);
    final all = countInWords(many);
    final words = starting.way == StartWay.theProjects
        ? <InlineSpan>[
            TextSpan(
              text:
                  'Porelo makes the checkout holding ${many == 1 ? 'it as' : 'the $all side by side, each'} a squashed '
                  'copy (git subtree add --squash) from the address project.yml names; the agent sees no address, no '
                  'history. The task pushes once; each repository gets only its own changes as the branch '
                  'porelo/<task>, as this project passes work on: at once when online, after your review when guarded.',
            ),
          ]
        : <InlineSpan>[
            const TextSpan(text: 'Porelo makes the checkout', style: strong),
            TextSpan(
              text:
                  ' holding ${many == 1 ? 'it as' : 'the $all side by side, each'} one squashed copy (git subtree add '
                  '--squash). It is yours from then on and never pushed as a whole. The agent sees plain directories: '
                  'no address, no history.\n',
            ),
            const TextSpan(text: 'When you approve,', style: strong),
            const TextSpan(
              text:
                  ' each repository gets only its own changes, as the branch porelo/<task>; one the task did not '
                  'change gets nothing. Their builds show beside the task.',
            ),
          ];
    return Container(
      padding: const EdgeInsets.all(Space.normal),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.normal,
        children: <Widget>[
          Icon(Icons.info_outline, size: Sizes.rowIcon, color: scheme.primary),
          Expanded(
            child: Text.rich(TextSpan(style: Theme.of(context).textTheme.bodySmall, children: words)),
          ),
        ],
      ),
    );
  }
}

/// What is said of where the new checkout is made: [place] is [machine]'s own one, null where not known.
String placeWords({required String? place, required String machine, required bool thisComputer}) => thisComputer
    ? "On another machine Porelo keeps the checkout in that machine's place for checkouts; no folder is asked."
    : place == null
    ? 'Made in $machine’s own place for checkouts.'
    : 'Made in ${saidShown(place)} on $machine, its place for checkouts.';

/// [count] as a sentence says it.
String countInWords(int count) => switch (count) {
  2 => 'two',
  3 => 'three',
  4 => 'four',
  5 => 'five',
  6 => 'six',
  7 => 'seven',
  8 => 'eight',
  9 => 'nine',
  10 => 'ten',
  _ => '$count',
};

/// How many repositories a list holds, [beside] the chosen ones where some are: those [matching] what is looked for.
String othersWords(int others, {required bool beside, required String matching, String partly = ''}) {
  final looked = oneLineShown(matching, most: 60);
  if (others <= 0) return partly.isEmpty ? '' : 'no other$partly';
  if (looked.isNotEmpty) return '$others ${beside ? 'more ' : ''}${others == 1 ? 'matches' : 'match'} “$looked”$partly';
  return beside ? '$others more$partly' : '$others ${others == 1 ? 'repository' : 'repositories'}$partly';
}

/// The forge at [instance] by the name people know it by, else by its address.
String forgeShown(String instance) => switch (instance.toLowerCase()) {
  'github.com' => 'GitHub',
  'gitlab.com' => 'GitLab',
  'bitbucket.org' => 'Bitbucket',
  'codeberg.org' => 'Codeberg',
  _ => saidShown(instance),
};

/// [source] as it is shown: its address without user information, or the repository's name in the project.
String sourceShown(ChosenSource source) => source.address.contains(RegExp('[:/]'))
    ? addressShown(source.address) ?? addressNotShown
    : oneLineShown(source.address, most: mostSaidCharacters);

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
