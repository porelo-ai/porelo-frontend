import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_planning/porelo_planning.dart' show PlanningView;

import '../app/fleet_model.dart' show Reachability, noProjectYet;
import '../app/machines.dart';
import '../app/organization_source.dart';
import '../app/shell_model.dart';
import '../app/ssh_console.dart';
import 'machine_tree.dart';
import 'tokens.dart';
import 'window_size.dart';

/// Counts exactly the projects the corresponding page lists: with an organization, the person's projects of it and
/// [onMachines], the machines' rows *My projects* lists beside them; without one, every machine's projects.
int projectsInRail(OrganizationView? view, {required int onMachines, bool fromOrganization = false}) =>
    !fromOrganization ? onMachines : (view == null ? 0 : view.projects.where(view.isMine).length + onMachines);

/// A machine entry with its last observed connection or preparation state.
typedef RailMachine = ({Machine machine, String? state});

/// The first line of a machine's state while it waits for something that comes by itself.
const _waiting = 'Waiting';

/// What a listed machine's entry in the side bar says: its reach, and on a second line what its connection said.
///
/// A machine prepared moments ago that has not yet made the person's account [admitting] waits, and says so in no
/// colour of a fault: it makes the account on its first follow.
String? railMachineState({required Reachability reach, String? problem, bool admitting = false}) {
  if (admitting && problem != null) return '$_waiting\n$problem';
  if (problem != null && problem.isNotEmpty) {
    final words = reach == Reachability.connected
        ? 'Connected'
        : reach == Reachability.connecting
        ? 'Connecting'
        : 'Not answering';
    return '$words\n$problem';
  }
  if (reach == Reachability.connected) return null;
  if (reach == Reachability.connecting) return 'Connecting';
  return 'Not answering';
}

/// A building block's rows at the rail's top, or under one machine.
typedef RailBlock = ({String block, String? machine, List<BlockEntry> entries});

/// The folding navigation tree, with refresh and the global stop kept at its foot.
class ShellRail extends StatefulWidget {
  /// Takes the places, observations and navigation actions of the frame.
  const ShellRail({
    required this.section,
    required this.running,
    this.work,
    this.planningCounted = true,
    required this.needing,
    this.reviewing,
    this.onReviewing,
    this.openWork,
    this.blocks = const [],
    this.badges = const [],
    this.onBadge,
    required this.machines,
    required this.projects,
    this.forges,
    this.machineForges,
    this.machinesNotRead = const <String>[],
    this.machineEntries = const [],
    this.machinesWithSections,
    this.machinesWithAdmins = const {},
    this.organizations = const [],
    this.organizationsKnown = true,
    this.place,
    this.foldedOpen = const {},
    this.onPlace,
    this.onFold,
    required this.width,
    required this.onGo,
    required this.onRefresh,
    required this.onStopEverywhere,
    super.key,
  });

  /// The current page kind, also used by callers without an exact place.
  final Section section;

  /// The exact selected place.
  final ShellPlace? place;

  /// Open branches, keyed by place identity.
  final Set<String> foldedOpen;

  /// Machines in the same order as the frame lists them.
  final List<RailMachine> machineEntries;

  /// Names with a watched daemon whose tools can be safely selected.
  final Set<String>? machinesWithSections;

  /// Names of the machines an organization's card names, whose managing leaf is their Machine Admins.
  final Set<String> machinesWithAdmins;

  /// Organizations read; the shape also accepts several.
  final List<OrganizationView> organizations;

  /// Whether an empty organization list is a read absence rather than a pending read.
  final bool organizationsKnown;

  /// Observed totals; null means they cannot currently be read.
  final int? running, work, needing, machines, projects, forges;

  /// The forges machines keep that this window did not set up, counted apart from [forges]; null while unknown.
  final int? machineForges;

  /// The watched machines whose own forges are not known, so the machines' count is not the whole of it.
  final List<String> machinesNotRead;

  /// The issues waiting for the person's review over every project the planner serves, shown as a count of its own
  /// beside Needs you; null while no board has said, or where no planner is reached, and then not shown.
  final int? reviewing;

  /// Opens the planning board, from the review count beside Needs you.
  final VoidCallback? onReviewing;

  /// The issues left to build over every project the planner serves, on *Open work*; null while no board has said.
  final int? openWork;

  /// Whether Planning shows a count at all: not where the window reaches no planner, as no count is ever coming.
  final bool planningCounted;

  /// The rows of the building blocks, drawn as they stand and never read.
  final List<RailBlock> blocks;

  /// The building blocks' counts beside Needs you.
  final List<(String block, BlockBadge badge)> badges;

  /// Opens the place of a block's count.
  final void Function(String block, BlockBadge badge)? onBadge;

  /// The width reserved for the tree.
  final double width;

  /// Navigates to a top-level page for callers without an exact place.
  final ValueChanged<Section> onGo;

  /// Chooses a place, keeping parents open in a phone drawer.
  final void Function(ShellPlace place, bool branch)? onPlace;

  /// Folds a branch without choosing it.
  final ValueChanged<String>? onFold;

  /// Asks every machine again.
  final VoidCallback onRefresh;

  /// Opens the global stop confirmation, absent when no machine answers.
  final VoidCallback? onStopEverywhere;

  @override
  State<ShellRail> createState() => _ShellRailState();
}

class _TreeRow {
  const _TreeRow(
    this.place,
    this.label, {
    this.depth = 0,
    this.branch = false,
    this.icon,
    this.selectedIcon,
    this.count,
    this.countKey,
    this.alsoCount,
    this.alsoUnknown = const <String>[],
    this.badge = false,
    this.words,
    this.state,
    this.rowId,
    this.parentId,
  });
  final ShellPlace place;

  /// The row Left moves to, where it is not the last of the place's ancestors.
  final String? parentId;

  /// The row's own identity, where two rows lead to places of one key.
  final String? rowId;

  /// The row's identity in the tree: its place's, unless [rowId] names it.
  String get id => rowId ?? place.key;
  final String label;
  final int depth;
  final bool branch, badge;
  final IconData? icon, selectedIcon;
  final int? count;

  /// A second count of another kind, shown beside [count] as `+n` and only above zero.
  final int? alsoCount;

  /// Machines whose part of the second count is not known, shown as `+?`.
  final List<String> alsoUnknown;

  /// A short word at the row's end.
  final String? words;
  final String? countKey, state;
}

class _ShellRailState extends State<ShellRail> {
  final _focus = FocusNode(debugLabel: 'Navigation tree');
  final _rows = <String, GlobalKey>{};
  int _cursor = 0;
  bool _focused = false;
  String? _revealed;
  Set<String> _lastFolds = {};

  List<_TreeRow> get rows => [
    _TreeRow(
      const ShellPlace(Section.work),
      'Work',
      icon: Icons.play_circle_outline,
      selectedIcon: Icons.play_circle,
      count: widget.work,
      countKey: 'rail-work-count',
    ),
    _TreeRow(
      const ShellPlace(Section.attention),
      'Needs you',
      icon: Icons.notifications_active_outlined,
      selectedIcon: Icons.notifications_active,
      count: widget.needing,
      badge: true,
    ),
    _TreeRow(
      const ShellPlace(Section.planning),
      'Planning',
      branch: true,
      icon: Icons.view_kanban_outlined,
      selectedIcon: Icons.view_kanban,
    ),
    if (widget.foldedOpen.contains('planning'))
      for (final view in PlanningView.values) ...[
        _TreeRow(
          ShellPlace(
            Section.planning,
            project: _planning?.project,
            planningSource: _planning?.planningSource,
            planningView: view,
          ),
          switch (view) {
            PlanningView.board => 'Board',
            PlanningView.openWork => 'Open work',
          },
          rowId: _planningViewId(view),
          parentId: 'planning',
          depth: 1,
          count: view == PlanningView.openWork ? widget.openWork : null,
          countKey: view == PlanningView.openWork && widget.planningCounted ? 'rail-open-work-count' : null,
        ),
        if (_planning case final place? when place.story != null && place.planningView == view)
          _TreeRow(_storyOf(place), '› ${place.story}', depth: 2),
      ],
    for (final each in widget.blocks)
      if (each.machine == null) ..._blockRows(each, 0),
    _TreeRow(
      const ShellPlace(Section.machines),
      'My machines',
      branch: true,
      icon: Icons.dns_outlined,
      selectedIcon: Icons.dns,
      count: widget.machines,
      countKey: 'rail-machines-count',
    ),
    if (widget.foldedOpen.contains('machines'))
      for (final entry in widget.machineEntries) ...[
        _TreeRow(
          ShellPlace(Section.machine, machine: entry.machine),
          entry.machine.name,
          depth: 1,
          branch: widget.machinesWithSections?.contains(entry.machine.name) ?? true,
          state: entry.state,
        ),
        if ((widget.machinesWithSections?.contains(entry.machine.name) ?? true) &&
            widget.foldedOpen.contains(ShellPlace.machineKey(entry.machine.name)))
          for (final section in MachineSection.values)
            if (section != MachineSection.console || sshConsoleOffered(entry.machine))
              _TreeRow(
                ShellPlace(Section.machine, machine: entry.machine, machineSection: section),
                section.labelOn(organizationCard: widget.machinesWithAdmins.contains(entry.machine.name)),
                depth: 2,
              ),
        if (widget.foldedOpen.contains(ShellPlace.machineKey(entry.machine.name)))
          for (final each in widget.blocks)
            if (each.machine == entry.machine.name) ..._blockRows(each, 2),
      ],
    _TreeRow(
      const ShellPlace(Section.forges),
      'My forges',
      icon: Icons.hub_outlined,
      selectedIcon: Icons.hub,
      count: widget.forges,
      countKey: 'rail-forges-count',
      alsoCount: widget.machineForges,
      alsoUnknown: widget.machinesNotRead,
    ),
    _TreeRow(
      const ShellPlace(Section.projects),
      'My projects',
      icon: Icons.folder_outlined,
      selectedIcon: Icons.folder,
      count: widget.projects,
      countKey: 'rail-projects-count',
    ),
    const _TreeRow(ShellPlace(Section.cards), 'My cards & keys', icon: Icons.key_outlined, selectedIcon: Icons.key),
    _TreeRow(
      const ShellPlace(Section.organizations),
      'Organizations',
      branch: widget.organizations.isNotEmpty,
      icon: Icons.apartment_outlined,
      selectedIcon: Icons.apartment,
      count: widget.organizationsKnown ? widget.organizations.length : null,
      countKey: 'rail-organizations-count',
    ),
    if (widget.foldedOpen.contains('organizations'))
      for (final organization in widget.organizations) ...[
        _TreeRow(
          ShellPlace(Section.organization, organization: organization.name),
          organization.name,
          depth: 1,
          branch: true,
        ),
        if (widget.foldedOpen.contains(ShellPlace.organizationKey(organization.name)))
          for (final section in OrganizationSection.values)
            _TreeRow(
              ShellPlace(Section.organization, organization: organization.name, organizationSection: section),
              section.label,
              depth: 2,
            ),
      ],
  ];

  /// The rows of [of] from [depth] on, parents before what stands under them. A row whose parent is not among them is
  /// left out, as is one standing under itself.
  Iterable<_TreeRow> _blockRows(RailBlock of, int depth, [String? parent, _TreeRow? above]) sync* {
    for (final entry in of.entries.where((each) => each.parent == parent)) {
      final place = ShellPlace(
        Section.block,
        block: of.block,
        blockPlace: BlockPlace(machine: of.machine, place: entry.place),
      );
      final row = _TreeRow(
        place,
        entry.label,
        depth: depth,
        branch: of.entries.any((each) => each.parent == entry.id),
        icon: depth == 0 ? entry.icon : null,
        selectedIcon: depth == 0 ? entry.icon : null,
        count: entry.count,
        // An unknown count is none, never 0 and never a mark that one is coming.
        countKey: entry.count == null ? null : 'rail-count ${place.key}',
        words: entry.badge,
        parentId: above?.id,
      );
      yield row;
      if (row.branch && widget.foldedOpen.contains(place.key)) yield* _blockRows(of, depth + 1, entry.id, row);
    }
  }

  String get selected => switch (_planning) {
    // Folded, the view and story rows are not there, and Planning stands for them.
    _? when !widget.foldedOpen.contains('planning') => 'planning',
    final place? when place.story != null => _storyOf(place).key,
    final place? => _planningViewId(place.planningView),
    null => widget.place?.key ?? widget.section.name,
  };

  /// The chosen place where it is one of planning's.
  ShellPlace? get _planning => widget.place?.section == Section.planning ? widget.place : null;

  /// The story a planning place shows, without the issue opened under it: the row that leads back to the story.
  static ShellPlace _storyOf(ShellPlace place) => ShellPlace(
    Section.planning,
    project: place.project,
    planningSource: place.planningSource,
    story: place.story,
    planningView: place.planningView,
    planningFilter: place.planningFilter,
  );

  static String _planningViewId(PlanningView view) => 'planning-${view.name}';

  void _scrollTo(String key) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final context = _rows[key]?.currentContext;
    if (context != null) Scrollable.ensureVisible(context, alignment: Sizes.treeScrollAlignment);
  });

  void _choose(_TreeRow row) {
    if (widget.onPlace case final choose?) {
      choose(row.place, row.branch);
    } else {
      widget.onGo(row.place.section);
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isAltPressed || keyboard.isMetaPressed) return KeyEventResult.ignored;
    final entries = rows;
    _cursor = _cursor.clamp(0, entries.length - 1).toInt();
    final row = entries[_cursor];
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _cursor = (_cursor + (key == LogicalKeyboardKey.arrowDown ? 1 : -1)).clamp(0, entries.length - 1).toInt(),
      );
      _scrollTo(entries[_cursor].id);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      if (row.branch && !widget.foldedOpen.contains(row.place.key)) widget.onFold?.call(row.place.key);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      if (row.branch && widget.foldedOpen.contains(row.place.key)) {
        widget.onFold?.call(row.place.key);
      } else if ((row.parentId ?? row.place.ancestors.lastOrNull) case final up?) {
        final parent = entries.indexWhere((entry) => entry.id == up);
        if (parent >= 0) setState(() => _cursor = parent);
      }
    } else if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      _choose(row);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final entries = rows;
    if (_revealed != selected || !_sameFolds(widget.foldedOpen)) {
      final chosen = entries.indexWhere((row) => row.id == selected);
      if (_revealed != selected && chosen >= 0) _cursor = chosen;
      _revealed = selected;
      _lastFolds = Set.of(widget.foldedOpen);
      _scrollTo(selected);
    }
    final phone = WindowSize.fromContext(context) == WindowSize.compact;
    return SizedBox(
      width: widget.width,
      child: Column(
        children: [
          if (phone)
            Padding(
              padding: const EdgeInsets.all(Space.normal),
              child: Text('Porelo', style: Theme.of(context).textTheme.titleLarge),
            ),
          Expanded(
            child: Focus(
              key: const Key('navigation-tree-focus'),
              focusNode: _focus,
              onKeyEvent: _key,
              autofocus: phone,
              onFocusChange: (value) => setState(() => _focused = value),
              child: SingleChildScrollView(
                key: const Key('shell-rail'),
                child: Column(
                  children: [
                    for (var index = 0; index < entries.length; index++) ...[
                      if (entries[index].place.section == Section.machines && entries[index].depth == 0) ...[
                        const Divider(height: Sizes.divider),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(Space.normal, Space.small, Space.normal, Space.tight),
                          child: Text('Set up', style: Theme.of(context).textTheme.labelMedium),
                        ),
                      ],
                      _row(context, entries[index], index),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Space.small),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Tooltip(
                  message: 'Ask every machine again, now (Shift+F5)',
                  child: TextButton.icon(
                    key: const Key('refresh-all'),
                    onPressed: widget.onRefresh,
                    style: TextButton.styleFrom(
                      minimumSize: Size(Sizes.touchTarget, WindowSize.fromContext(context).treeRowHeight),
                    ),
                    icon: const Icon(Icons.refresh, size: Sizes.rowIcon),
                    label: const Text('Refresh'),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: WindowSize.fromContext(context).treeRowHeight),
                  child: StopEverywhere(onPressed: widget.onStopEverywhere),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, _TreeRow row, int index) {
    final theme = Theme.of(context);
    final chosen = selected == row.id;
    final ancestor = row.id == row.place.key && (widget.place?.ancestors.contains(row.place.key) ?? false);
    final open = widget.foldedOpen.contains(row.place.key);
    final treeKey = row.id;
    final globalKey = _rows.putIfAbsent(treeKey, GlobalKey.new);
    final height = WindowSize.fromContext(context).treeRowHeight;
    Widget? count;
    if (row.countKey != null || row.badge) {
      final value = row.count;
      final known = row.alsoCount ?? 0;
      // A machine whose forges are not known is never counted as keeping none: its part is `?`.
      final alsoWords = [if (known > 0) '+$known', if (row.alsoUnknown.isNotEmpty) '+?'].join(' ');
      count = Tooltip(
        message: value == null
            ? 'Not read: a machine is not answering or its list has not been read'
            : row.badge
            ? '$value need you'
            : row.place.section == Section.work
            ? '${widget.running ?? '?'} running'
            : alsoWords.isNotEmpty
            ? [
                '$value set up here',
                if (known > 0) '$known more kept by machines',
                if (row.alsoUnknown.isNotEmpty) 'forges of ${row.alsoUnknown.join(', ')} not read',
              ].join(', ')
            : '$value',
        child: alsoWords.isNotEmpty
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(value == null ? '?' : '$value', key: row.countKey == null ? null : Key(row.countKey!)),
                  Text(' $alsoWords', key: Key('${row.countKey}-machines')),
                ],
              )
            : row.badge && value != null
            ? Badge(
                key: const Key('needing-count-badge'),
                isLabelVisible: value > 0,
                label: Text(value > 99 ? '99+' : '$value'),
              )
            : Text(value == null ? '?' : '$value', key: row.countKey == null ? null : Key(row.countKey!)),
      );
    }
    return KeyedSubtree(
      key: globalKey,
      child: Semantics(
        button: true,
        focusable: true,
        selected: chosen,
        focused: _focused && _cursor == index,
        expanded: row.branch ? open : null,
        label: row.state == null
            ? row.depth == 1 && row.place.machine != null
                  ? '${row.label}, Connected'
                  : row.label
            : '${row.label}, ${row.state}',
        child: Material(
          color: chosen ? theme.colorScheme.secondaryContainer : Colors.transparent,
          child: InkWell(
            key: ValueKey('rail $treeKey'),
            canRequestFocus: false,
            onTap: () {
              _cursor = index;
              _focus.requestFocus();
              _choose(row);
            },
            child: Container(
              constraints: BoxConstraints(minHeight: height),
              // Drawn over the row, so the outline takes none of the row's height from what it holds.
              foregroundDecoration: BoxDecoration(
                border: Border.all(
                  color: _focused && _cursor == index ? theme.colorScheme.primary : Colors.transparent,
                  width: Sizes.focusStroke,
                ),
              ),
              // A child's label starts one step right of its parent's, which stands after the parent's icon.
              padding: EdgeInsets.only(
                left: row.depth == 0
                    ? Space.small
                    : Space.small + Sizes.rowIcon + Space.small + row.depth * Space.normal,
                right: Space.small,
              ),
              child: Row(
                children: [
                  if (row.icon != null) ...[
                    Icon(chosen ? row.selectedIcon : row.icon, size: Sizes.rowIcon),
                    const SizedBox(width: Space.small),
                  ],
                  Expanded(
                    child: Tooltip(
                      message: row.label,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: chosen || ancestor ? FontWeight.bold : null,
                            ),
                          ),
                          if (row.state?.contains('\n') ?? false)
                            Text(
                              row.state!.substring(row.state!.indexOf('\n') + 1),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: row.state!.startsWith('$_waiting\n')
                                    ? theme.colorScheme.onSurfaceVariant
                                    : theme.colorScheme.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (row.state case final state?) Tooltip(message: state, child: _stateMark(theme, state)),
                  if (count != null)
                    Padding(
                      padding: const EdgeInsets.only(left: Space.tight),
                      child: count,
                    ),
                  if (row.words case final words?)
                    Padding(
                      padding: const EdgeInsets.only(left: Space.tight),
                      child: Text(words, style: theme.textTheme.labelSmall),
                    ),
                  if (row.place.section == Section.attention) ...[
                    for (final (block, badge) in widget.badges)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.tight),
                        child: _BlockCount(
                          badge,
                          key: Key('rail-badge $block ${badge.place.place}'),
                          onPressed: () => widget.onBadge?.call(block, badge),
                        ),
                      ),
                    if (widget.reviewing case final reviewing?)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.tight),
                        child: _ReviewCount(reviewing, onPressed: widget.onReviewing),
                      ),
                  ],
                  if (row.branch)
                    ExcludeFocus(
                      child: IconButton(
                        key: ValueKey('fold $treeKey'),
                        tooltip: '${open ? 'Fold' : 'Unfold'} ${row.label}',
                        // Inside the row's height, so a row with entries under it is as high as any other.
                        constraints: BoxConstraints(minWidth: height, minHeight: height),
                        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        icon: Icon(open ? Icons.expand_more : Icons.chevron_right, size: Sizes.rowIcon),
                        onPressed: () => widget.onFold?.call(treeKey),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _sameFolds(Set<String> other) => other.length == _lastFolds.length && other.containsAll(_lastFolds);

  Widget _stateMark(ThemeData theme, String state) {
    final colours = StateColours.of(theme.colorScheme);
    final failed = state.startsWith('Not answering') || state == 'Interrupted';
    final stopped = state == 'Stopped' || state == 'Not connected yet';
    // A server prepared with no project has no daemon by design: neither a fault nor something on its way.
    final noProject = state == noProjectYet;
    return Icon(
      failed
          ? Icons.cloud_off_outlined
          : noProject
          ? Icons.cloud_outlined
          : stopped
          ? Icons.pause_circle_outline
          : state.startsWith('$_waiting\n')
          ? Icons.schedule
          : Icons.pending_outlined,
      size: Sizes.mark,
      color: failed
          ? theme.colorScheme.error
          : stopped || noProject
          ? colours.stopped
          : colours.waiting,
    );
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }
}

/// The issues waiting for the person's review, beside Needs you's badge and apart from it, so neither hides the other;
/// pressing it opens the planning board.
class _ReviewCount extends StatelessWidget {
  const _ReviewCount(this.count, {this.onPressed});

  final int count;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final words = count == 1 ? '1 story waits for your review' : '$count stories wait for your review';
    return Tooltip(
      message: words,
      child: Semantics(
        button: true,
        label: words,
        excludeSemantics: true,
        child: InkWell(
          key: const Key('rail-review-count'),
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(minWidth: Sizes.touchTarget, minHeight: Sizes.touchTarget),
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.small, vertical: Space.tight),
              decoration: ShapeDecoration(shape: const StadiumBorder(), color: theme.colorScheme.tertiaryContainer),
              // The board's mark for review, so the count reads as reviews and not as what Needs you counts.
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.visibility_outlined, size: Sizes.mark, color: theme.colorScheme.onTertiaryContainer),
                  const SizedBox(width: Space.tight),
                  Text(
                    count > 999 ? '999+' : '$count',
                    style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onTertiaryContainer),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A building block's count beside Needs you's badge; pressing it opens the block's place.
class _BlockCount extends StatelessWidget {
  const _BlockCount(this.badge, {required this.onPressed, super.key});

  final BlockBadge badge;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return Tooltip(
      message: badge.words,
      child: Semantics(
        button: true,
        label: badge.words,
        excludeSemantics: true,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(minWidth: Sizes.touchTarget, minHeight: Sizes.touchTarget),
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.small, vertical: Space.tight),
              decoration: ShapeDecoration(shape: const StadiumBorder(), color: colours.tertiaryContainer),
              child: Text(
                badge.count > 999 ? '999+' : '${badge.count}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colours.onTertiaryContainer),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
