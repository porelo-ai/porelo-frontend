import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:porelo_block/porelo_block.dart';

import '../app/fleet_model.dart' show Reachability, noProjectYet;
import '../app/machines.dart';
import '../app/organization_source.dart';
import '../app/shell_model.dart';
import '../app/ssh_console.dart';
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

/// A machine whose restart holds its work; its row shows the first word.
const _heldByRestart = 'Held: restarted';

/// What a listed machine's entry in the side bar says: its reach, and on a second line what its connection said.
///
/// A machine prepared moments ago that has not yet made the person's account [admitting] waits, and says so in no
/// colour of a fault: it makes the account on its first follow.
String? railMachineState({
  required Reachability reach,
  String? problem,
  bool admitting = false,
  bool restarted = false,
  bool held = false,
}) {
  if (admitting && problem != null) return '$_waiting\n$problem';
  if (problem != null && problem.isNotEmpty) {
    final words = reach == Reachability.connected
        ? 'Connected'
        : reach == Reachability.connecting
        ? 'Connecting'
        : 'Not answering';
    return '$words\n$problem';
  }
  // An emergency stop's or the host's hold is named before a restart's: it is the one nothing but its own lift ends.
  if (reach == Reachability.connected) return held ? 'Held' : (restarted ? _heldByRestart : null);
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
    required this.needing,
    this.blocks = const [],
    required this.machines,
    required this.projects,
    this.forges,
    this.machineForges,
    this.machinesNotRead = const <String>[],
    this.machineEntries = const [],
    this.machinesWithSections,
    this.machinesWithAdmins = const {},
    this.hasSection,
    this.organizations = const [],
    this.organizationsKnown = true,
    this.place,
    this.foldedOpen = const {},
    this.onPlace,
    this.onFold,
    required this.width,
    required this.onGo,
    required this.onRefresh,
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

  /// Names of the machines an organization's card names, which alone have a leaf of their Machine Admins.
  final Set<String> machinesWithAdmins;

  /// Whether the machine named has a page of its own for a section; every one has them all where null.
  final bool Function(String machine, MachineSection section)? hasSection;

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

  /// The rows of the building blocks, drawn as they stand and never read.
  final List<RailBlock> blocks;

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
    this.countWords,
    this.alsoCount,
    this.alsoUnknown = const <String>[],
    this.badge = false,
    this.words,
    this.state,
    this.parentId,
  });
  final ShellPlace place;

  /// The row Left moves to, where it is not the last of the place's ancestors.
  final String? parentId;

  /// The row's identity in the tree: its place's.
  String get id => place.key;
  final String label;
  final int depth;
  final bool branch, badge;
  final IconData? icon, selectedIcon;
  final int? count;

  /// What [count] counts, on pointing and for a screen reader; null where the number speaks for itself.
  final String? countWords;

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
            if ((widget.hasSection?.call(entry.machine.name, section) ?? true) &&
                (section != MachineSection.console || sshConsoleOffered(entry.machine)) &&
                (section != MachineSection.managing || widget.machinesWithAdmins.contains(entry.machine.name)))
              _TreeRow(
                ShellPlace(Section.machine, machine: entry.machine, machineSection: section),
                section.label,
                depth: 2,
              ),
        if (widget.foldedOpen.contains(ShellPlace.machineKey(entry.machine.name)))
          for (final each in widget.blocks)
            if (each.machine == entry.machine.name) ..._blockRows(each, 2),
      ],
    _TreeRow(
      const ShellPlace(Section.forges),
      'Central forges',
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
        countWords: entry.count == null ? null : entry.countWords,
        words: entry.badge,
        parentId: above?.id,
      );
      yield row;
      if (row.branch && widget.foldedOpen.contains(place.key)) yield* _blockRows(of, depth + 1, entry.id, row);
    }
  }

  /// The key of the row [build] drew as selected.
  String get selected => _selected ?? _selectedIn(rows);
  String? _selected;

  String _selectedIn(List<_TreeRow> entries) {
    final place = widget.place;
    if (place == null) return widget.section.name;
    if (place.section == Section.machine && place.machineSection != null) {
      // A page the machine does not have shows the machine, whose row stands for it.
      final machine = place.machine!.name;
      return widget.hasSection?.call(machine, place.machineSection!) ?? true
          ? place.key
          : ShellPlace.machineKey(machine);
    }
    if (place.section != Section.block) return place.key;
    for (final of in widget.blocks) {
      if (of.block != place.block || of.machine != place.blockPlace?.machine) continue;
      // Folded away, its row is not there, and the innermost row it stands under that is shown stands for it.
      var at = of.entries.where((entry) => entry.place == place.blockPlace?.place).firstOrNull;
      final seen = <String>{};
      while (at != null && seen.add(at.id)) {
        final key = ShellPlace.blockKey(of.block, of.machine, at.place);
        if (entries.any((row) => row.id == key)) return key;
        final parent = at.parent;
        at = parent == null ? null : of.entries.where((entry) => entry.id == parent).firstOrNull;
      }
    }
    return place.key;
  }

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
    final selected = _selectedIn(entries);
    _selected = selected;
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
            : row.countWords != null
            ? row.countWords!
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
        label: [
          row.state == null
              ? row.depth == 1 && row.place.machine != null
                    ? '${row.label}, Connected'
                    : row.label
              : '${row.label}, ${row.state}',
          ?row.countWords,
        ].join(', '),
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
              child: LayoutBuilder(
                builder: (context, room) {
                  final labelStyle = theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: chosen || ancestor ? FontWeight.bold : null,
                  );
                  final wordStyle = theme.textTheme.labelSmall;
                  final state = row.state;
                  final inWords =
                      state != null &&
                      _fitsInWords(row.label, state, room.maxWidth, row.branch ? height : 0, labelStyle, wordStyle);
                  return Row(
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
                              Text(row.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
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
                      if (row.state case final state?)
                        Tooltip(
                          message: state,
                          child: inWords ? Text(_stateWord(state), style: wordStyle) : _stateMark(theme, state),
                        ),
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
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A state in the words its row has room for.
  static String _stateWord(String state) => state.split(':').first;

  /// Whether [state] fits beside the whole of [label] in [width], where the row also holds [others].
  bool _fitsInWords(String label, String state, double width, double others, TextStyle? labelStyle, TextStyle? style) {
    // Two lines say why, which the mark's tooltip and the line below carry.
    if (state.contains('\n')) return false;
    double wide(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final found = painter.width;
      painter.dispose();
      return found;
    }

    return wide(label, labelStyle) + Space.small + wide(_stateWord(state), style) + others <= width;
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
          : state == _heldByRestart
          ? Icons.restart_alt
          : state == 'Held'
          ? Icons.pan_tool_outlined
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
