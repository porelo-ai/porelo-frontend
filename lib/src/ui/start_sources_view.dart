import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/default_sources.dart';
import '../app/folder_choice.dart' show folderShown;
import '../app/shown_address.dart';
import '../app/shown_text.dart';
import '../app/forge_names.dart' show forgeNameKey;
import '../app/source_problems.dart';
import '../app/start_sources.dart';
import '../app/start_work.dart';
import 'field_column.dart';
import 'default_start_view.dart';
import 'choose_folder_dialog.dart';
import 'reading.dart';
import 'source_problems_view.dart';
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
  /// in Default, and the subtrees of the checkout it starts in.
  const StartSourcesPanel({
    required this.starting,
    required this.sources,
    required this.machine,
    this.inDefault,
    this.subtrees,
    this.underTheReviewsClass,
    this.thisComputer = false,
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

  /// The subtrees of the checkout the work starts in; null where none are shown.
  final Widget? subtrees;

  /// Why a review cannot start in the class chosen, shown under the choice; null where nothing says so.
  final Widget? underTheReviewsClass;

  /// Whether the work runs on this computer.
  final bool thisComputer;

  /// Runs on the machine the command it named for a credential it lacks, then asks again; null where not offered.
  final Future<void> Function(MissingCredential missing)? onStoreTheMissing;

  ({String id, String words, bool shown, VoidCallback? choose}) _way(StartWay way) => (
    id: way.name,
    words: startWayWords(way),
    shown: starting.way == way,
    choose: (inDefault?.busy ?? false) ? null : () => unawaited(starting.chooseWay(way)),
  );

  ({String id, String words, bool shown, VoidCallback? choose}) _place(DefaultSources from, DefaultPlace place) => (
    id: place.name,
    words: defaultPlaceWords(place, machine: from.machineName, thisComputer: from.thisComputer),
    shown: !starting.inANewCheckout && from.place == place,
    choose: from.busy
        ? null
        : () {
            from.choosePlace(place);
            unawaited(starting.chooseWay(StartWay.oneRepository));
          },
  );

  Widget _tabs(DefaultSources from) => StartTabs(
    tabs: [
      if (starting.readsFolders) _place(from, DefaultPlace.checkout),
      _way(StartWay.myForges),
      _place(from, DefaultPlace.before),
      _place(from, DefaultPlace.address),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (inDefault case final from?) ...<Widget>[
          Text('Where the repositories come from', style: text.titleSmall),
          const SizedBox(height: Space.tight),
          ListenableBuilder(listenable: from, builder: (context, _) => _tabs(from)),
          const SizedBox(height: Space.normal),
        ] else ...<Widget>[
          Text('Repositories of the project', style: text.titleSmall),
          const SizedBox(height: Space.small),
        ],
        if (starting.way == StartWay.myForges) ...<Widget>[
          _FromMyForges(starting: starting, sources: sources, machine: machine, onStoreTheMissing: onStoreTheMissing),
          ..._made(),
        ] else if (inDefault case final named? when !starting.inANewCheckout)
          DefaultStartPanel(
            sources: named,
            subtrees: subtrees,
            underTheReviewsClass: underTheReviewsClass,
            branchesOf: (address) => sources.branchesOf(BranchesOf.address(address)),
          )
        else if (starting.offeredRepositories.isEmpty && starting.sources.isEmpty) ...<Widget>[
          Text(starting.notOfferedWords ?? 'This machine names no repository of the project to choose.'),
        ] else ...<Widget>[
          _TheProjects(starting: starting, sources: sources, machine: machine, onStoreTheMissing: onStoreTheMissing),
          if (!starting.inANewCheckout) ?subtrees else ..._made(),
        ],
      ],
    );
  }

  List<Widget> _made() => <Widget>[
    if (starting.sources.isNotEmpty) ...<Widget>[
      if (sourceProblems(starting.sources, starting.checkOf).isNotEmpty) ...<Widget>[
        const SizedBox(height: Space.normal),
        SourceProblemsView(starting: starting, sources: sources, missing: (machine: machine, store: onStoreTheMissing)),
      ],
      const SizedBox(height: Space.normal),
      _TheNewCheckout(starting: starting, sources: sources, machine: machine, thisComputer: thisComputer),
    ],
  ];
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
  final _owners = <(String, String)>{};

  Iterable<String> _searched(List<ReachedRepository> rows) {
    _owners.addAll(<(String, String)>[for (final each in rows) (each.instance, each.fullName.split('/').first)]);
    return <String>{
      for (final (instance, owner) in _owners)
        '${forgeShown(instance, widget.sources.forgeNames.value)} ${nameShown(owner)}',
    };
  }

  late final TextEditingController _search = TextEditingController(text: widget.sources.reached.search);

  @override
  void initState() {
    super.initState();
    if (widget.sources.reached.answer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.sources.reached.read());
      });
    }
    unawaited(widget.sources.readTheForgeNames());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[widget.sources.reached, widget.sources.forgeNames]),
    builder: (context, _) {
      final reached = widget.sources.reached;
      final text = Theme.of(context).textTheme;
      final refused = reached.answer?.refused ?? const <ForgeRefusal>[];
      final shown = <String>{
        for (final each in reached.rows) ...<String>[each.https, ?each.ssh],
      };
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
          LayoutBuilder(builder: (context, room) => _field(reached, beside: room.maxWidth >= Sizes.forgesBesideSearch)),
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

  /// The search, with the forges it goes over [beside] its hint, or below the field where both do not fit in it.
  Widget _field(SearchedRows<ForgeListing, ReachedRepository> reached, {required bool beside}) {
    final searched = Text(
      _searched(reached.rows).join(' · '),
      key: const Key('start-forges-searched'),
      maxLines: beside ? 1 : null,
      overflow: beside ? TextOverflow.ellipsis : null,
      style: Theme.of(context).textTheme.bodySmall,
    );
    return TextField(
      key: const Key('start-forges-search'),
      controller: _search,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: 'Search the repositories of my forges',
        hintMaxLines: beside ? 1 : 2,
        border: const OutlineInputBorder(),
        suffixIconConstraints: const BoxConstraints(maxWidth: Sizes.forgesSearched),
        suffixIcon: beside
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.normal),
                child: searched,
              )
            : null,
        helper: beside ? null : searched,
      ),
      onChanged: reached.searchFor,
    );
  }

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

  String _titleOf(ReachedRepository each) => nameShown(each.fullName.split('/').last);

  String _comesFrom(ReachedRepository each) => <String>[
    forgeShown(each.instance, widget.sources.forgeNames.value),
    nameShown(each.fullName),
    if (each.defaultBranch == null) 'empty, so nothing can start from it',
    if (each.push == false) 'you may not push there',
  ].join(' · ');

  Widget _apartRow(ChosenSource source) {
    final listed = widget.starting.listedAs[source.address];
    return _SourceRow(
      key: ValueKey<String>('start-source ${source.address}'),
      id: Key('start-source-chosen ${source.address}'),
      title: listed == null ? sourceShown(source) : _titleOf(listed),
      comesFrom: listed == null ? null : _comesFrom(listed),
      address: source.address,
      source: source,
      starting: widget.starting,
      sources: widget.sources,
      machine: widget.machine,
      onStoreTheMissing: widget.onStoreTheMissing,
      onChosen: (_) => widget.starting.takeOut(source.address),
    );
  }

  Widget _reachedRow(ReachedRepository each) {
    final source = _chosen(each.https) ?? (each.ssh == null ? null : _chosen(each.ssh!));
    final empty = each.defaultBranch == null;
    return _SourceRow(
      key: ValueKey<String>('start-source ${each.https}'),
      id: Key('start-forge-repository ${each.fullName}'),
      title: _titleOf(each),
      comesFrom: _comesFrom(each),
      address: source?.address ?? each.https,
      source: source,
      starting: widget.starting,
      sources: widget.sources,
      machine: widget.machine,
      onStoreTheMissing: widget.onStoreTheMissing,
      onChosen: empty && source == null
          ? null
          : (wanted) {
              if (!wanted) return widget.starting.takeOut(source?.address ?? each.https);
              widget.sources.defaults[each.https] = each.defaultBranch!;
              if (each.ssh case final ssh?) widget.starting.sshOf[each.https] = ssh;
              widget.starting.listedAs[each.https] = each;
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
                  id: Key('start-project-repository ${names[at]}'),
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

  final Key id;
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

  /// Keeps the row's own part, the keyboard's place in it included, while it moves between the row's two forms.
  final _named = GlobalKey();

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
    final text = Theme.of(context).textTheme;
    final choose = widget.onChosen;
    final says = <String>[?widget.comesFrom, if (source != null) '→ ${saidShown(source.takes)}/'].join(' ');
    // A directory another repository has is put right here, so its field opens by itself.
    final naming = source != null && (_naming || check?.outcome == SourceOutcome.directoryTaken);
    final named = KeyedSubtree(
      key: _named,
      child: InkWell(
        key: widget.id,
        onTap: choose == null ? null : () => choose(source == null && !widget.alone),
        child: Row(
          spacing: Space.small,
          children: <Widget>[
            Checkbox(
              semanticLabel: widget.title,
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
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.tight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          LayoutBuilder(
            builder: (context, room) {
              if (source == null) return named;
              final acts = _acts(source);
              if (room.maxWidth >= Sizes.repositoryBeside) {
                return Row(
                  spacing: Space.small,
                  children: <Widget>[
                    Expanded(child: named),
                    ...acts,
                  ],
                );
              }
              // Beside them the name keeps no room on a narrow window, so there they stand below it.
              return Column(
                children: <Widget>[
                  named,
                  Row(mainAxisAlignment: MainAxisAlignment.end, spacing: Space.small, children: acts),
                ],
              );
            },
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
        ],
      ),
    );
  }

  /// What can be done with a chosen repository: naming its directory and choosing its branch.
  List<Widget> _acts(ChosenSource source) => <Widget>[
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
  ];
}

/// Where the new checkout is made and what it is called.
class _TheNewCheckout extends StatefulWidget {
  const _TheNewCheckout({
    required this.starting,
    required this.sources,
    required this.machine,
    required this.thisComputer,
  });

  final StartWork starting;
  final StartSources sources;
  final String machine;
  final bool thisComputer;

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
    final folders = widget.starting.openedOn?.sources;
    if (folders == null) return;
    final folder = await chooseAFolder(
      context,
      sources: folders,
      machine: widget.machine,
      thisComputer: widget.thisComputer,
      making: widget.starting.checkoutName,
    );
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
          folderShown(folder ?? place ?? '${widget.machine}’s own place'),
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
        LayoutBuilder(
          builder: (context, room) => room.maxWidth < Sizes.sideBySide
              ? FieldColumn(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[where, if (starting.readsFolders) choose, name],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Space.small,
                  children: <Widget>[
                    Expanded(flex: 3, child: where),
                    if (starting.readsFolders)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.wide + Space.small),
                        child: choose,
                      ),
                    Expanded(flex: 2, child: name),
                  ],
                ),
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

/// The forge at [instance] by the name [names] has for it, else by its address.
String forgeShown(String instance, Map<String, String> names) => switch (names[forgeNameKey(instance)]) {
  final name? => oneLineShown(name, most: 64),
  // Its host alone, as every page names a forge that has no name.
  null => saidShown(instance.contains('://') ? forgeNameKey(instance) : instance),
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
