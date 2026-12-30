import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:porelo_frontend/client.dart';

import '../app/attention.dart';
import '../app/commands.dart';
import '../app/fleet_model.dart';
import '../app/machine_page.dart' show sentence;
import '../app/machines.dart';
import '../app/task_starts.dart';
import 'attention_view.dart';
import 'filtered_list_section.dart';
import 'page_explanation.dart';
import 'tokens.dart';
import 'window_size.dart';
import '../wire/limit_factors.dart';

/// How the work page was left: its search, its opened rows, which view and which tab. Kept by the
/// window rather than the page, so they stay when something takes the page's place for a while - a
/// refusal, a detail, another page - and the page comes back (walk 9).
class WorkView extends ChangeNotifier {
  /// Keeps the head and rows in step when another page sets the search.
  WorkView() {
    search.addListener(notifyListeners);
  }

  /// What the list is searched for: a name, a project or a machine.
  final TextEditingController search = TextEditingController();

  /// The list's chosen order, kept while a terminal or another page is open.
  String sort = 'Sorted by state';

  /// Whether the chosen order runs backwards.
  bool descending = false;

  /// Chooses an order, reversing it when chosen again.
  void sortBy(String value) {
    descending = value == sort ? !descending : false;
    sort = value;
    notifyListeners();
  }

  /// Whether *Running* is shown rather than the list.
  bool get running => _running;
  bool _running = false;
  set running(bool value) {
    if (_running == value) return;
    _running = value;
    notifyListeners();
  }

  /// Tasks confirmed by a start answer, retained until the task watch catches up.
  final Map<(String, String), Task> startedTasks = {};

  /// Opens returned tasks without waiting for an independently delayed task list.
  final Map<(String, String), Task?> _startBaselines = {};

  /// Keeps returned tasks ahead of the task list that preceded their start.
  void rememberStarted(String machine, List<Task> tasks, {List<Task> observed = const []}) {
    for (final task in tasks) {
      if (task.name.isEmpty) continue;
      final key = (machine, task.name);
      if (!task.running) {
        startedTasks.remove(key);
        _startBaselines.remove(key);
        continue;
      }
      startedTasks[key] = task;
      _startBaselines[key] = observed.where((old) => old.name == task.name).firstOrNull;
    }
    notifyListeners();
  }

  /// Accepts a later task-watch record as authoritative, including a task that already ended.
  void reconcileStarted(String machine, Iterable<Task> reported) {
    for (final task in reported) {
      final key = (machine, task.name);
      if (startedTasks.containsKey(key) && !identical(_startBaselines[key], task)) {
        startedTasks.remove(key);
        _startBaselines.remove(key);
      }
    }
  }

  /// The tab chosen under *Running*, by machine and work.
  String? get tab => _tab;
  String? _tab;

  /// Whether [tab]'s unattended agent is being worked with by hand, in a terminal in place of its log.
  /// That stays while somebody looks at other tabs, until they follow its log again.
  bool isByHand(String tab) => _byHand.contains(tab);
  final Set<String> _byHand = <String>{};

  /// Where a tab is kept, by machine and work.
  static String placeOf(String machine, String task) => '$machine/$task';

  /// Shows *Running* on one tab. With [byHand], an unattended agent's terminal in place of its log.
  void showTab(String tab, {bool byHand = false}) {
    if (byHand) {
      _byHand.add(tab);
    } else {
      _byHand.remove(tab);
    }
    moveToTab(tab);
  }

  /// Shows *Running* on one tab, as it was left.
  void moveToTab(String tab) {
    _running = true;
    _tab = _pressed = tab;
    notifyListeners();
  }

  /// The tab a person went to and whose terminal is not open yet.
  String? _pressed;

  /// Whether a person went to [tab] itself, not to *Running* alone.
  bool wasPressed(String tab) => _pressed == tab;

  /// Takes that the terminal of the tab gone to is open: another start under its name is not gone to yet.
  void pressAnswered() => _pressed = null;

  /// Keeps which tab is on screen when it was not chosen, so coming back finds the same one, while the
  /// page is being drawn and so telling nobody.
  void keepTab(String? tab) => _tab = tab;

  String? _newTerminal;

  /// How many new terminals were asked for, so a look begun before one does not speak for it.
  int get newTerminalsAsked => _newTerminalsAsked;
  int _newTerminalsAsked = 0;

  /// Shows [task]'s tab with a terminal opened anew: a person asked, so nobody looks first.
  void showNewTerminal(String machine, Task task) {
    _newTerminal = placeOf(machine, task.name);
    _newTerminalsAsked++;
    _endedTerminals.remove(_terminalOf(machine, task));
    _freshTerminals.add(_terminalOf(machine, task));
    moveToTab(_newTerminal!);
  }

  /// Whether a new terminal was asked for on [tab] and not opened yet.
  bool asksNewTerminal(String tab) => _newTerminal == tab;

  /// Whether a new terminal was asked for on [tab], which asks once.
  bool takeNewTerminal(String tab) {
    final asked = _newTerminal == tab;
    if (asked) _newTerminal = null;
    return asked;
  }

  /// Shows the list, with one row unfolded where [unfold] names it, searched for what it holds where
  /// [searchFor] says so.
  void showList({String? unfold, String? searchFor}) {
    _running = false;
    if (unfold != null) open = <String>{...open, unfold};
    if (searchFor != null) search.text = searchFor;
    notifyListeners();
  }

  /// Shows the list with [row] open, while the page is being drawn and so telling nobody.
  void showRevealed(String row) {
    _running = false;
    if (!open.contains(row)) open = <String>{...open, row};
    if (search.text.isNotEmpty) {
      search.removeListener(notifyListeners);
      search.value = TextEditingValue.empty;
      search.addListener(notifyListeners);
    }
  }

  /// Selects the matching rows; the page and navigation totals always count the whole scope.
  List<Tile> shownTiles(Iterable<Tile> tiles) => tiles.where((tile) => finds(wordsOf(tile))).toList();

  /// Whether the search finds a row of these [words].
  bool finds(String words) => words.toLowerCase().contains(search.text.trim().toLowerCase());

  /// What the search goes through for a start: what the task is called, its project and its machine.
  static String wordsOfStart(StartRow row) => [row.title, row.project, row.machine.name].join(' ');

  /// What the search goes through: name, project and machine.
  static String wordsOf(Tile tile) {
    final task = tile.task;
    return <String>[
      task?.name ?? tile.questions.firstOrNull?.task ?? '',
      task?.label ?? '',
      WorkRow.projectOf(task),
      tile.machine.name,
    ].join(' ');
  }

  /// The rows folded open, by machine and work.
  Set<String> open = <String>{};

  /// Whether the person chose to work in the Default project on their first start.
  bool withoutAProject = false;

  /// Whose terminal session the machine last said has ended, by machine, work and start: a start
  /// has a session of its own, so what was said of the last one says nothing about it.
  final Set<String> _endedTerminals = <String>{};

  static String _terminalOf(String machine, Task task) => '$machine/${task.name}/${task.since}';

  /// Whether [task]'s terminal session on [machine] is known to have ended while its work runs on.
  bool terminalEnded(String machine, Task task) =>
      task.running && task.mode != Mode.unattended && _endedTerminals.contains(_terminalOf(machine, task));

  /// Keeps what was learned of [task]'s terminal session.
  void terminalSaid(String machine, Task task, {required bool live}) {
    final key = _terminalOf(machine, task);
    // A terminal asked for anew is not ended by a look that may have begun before it was up: only its being live
    // ends that, and then the machine's word counts again.
    if (live) {
      _freshTerminals.remove(key);
    } else if (_freshTerminals.contains(key)) {
      return;
    }
    if (live ? _endedTerminals.remove(key) : _endedTerminals.add(key)) notifyListeners();
  }

  /// The terminals asked for anew and not yet seen live.
  final Set<String> _freshTerminals = <String>{};

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }
}

/// Every piece of work on every machine, the daily view: one list, sorted by state to begin with, and
/// a tab per running agent. Where it runs and in which project are said on each row and searched for
/// above, never a place to go to first. **Nothing is decided here**: that is what *Needs you* is for.
class WorkPage extends StatefulWidget {
  /// Constructor taking the machines, the tiles and how one is drawn.
  const WorkPage({
    this.head,
    this.explanation,
    required this.machines,
    required this.attention,
    required this.tile,
    required this.onNewWork,
    required this.view,
    required this.running,
    this.startsOn,
    this.startRow,
    this.startsChanged,
    this.listFocus,
    this.reveal,
    this.onAddAMachine,
    this.onSetUpThisComputer,
    this.startVm,
    this.stoppedVm,
    this.onlyMachine,
    this.newWorkUnavailable = 'no machine answers.',
    super.key,
  });

  /// The page's title and its `i`, above *List* and *Running*.
  final Widget? head;

  /// What the page is for, above *List* and *Running*.
  final Widget? explanation;

  /// How the page was left, kept by the window.
  final WorkView view;

  /// Draws *Running*.
  final WidgetBuilder running;

  /// The starts of a machine that have a row of their own; null where the page shows none.
  final List<StartRow> Function(Machine machine)? startsOn;

  /// Draws the row of a start.
  final Widget Function(StartRow row)? startRow;

  /// Told when [startsOn] answers another thing though no machine changed.
  final Listenable? startsChanged;

  /// The frame's keyboard for what is open, around the list alone: under *Running* a terminal holds it.
  final FocusNode? listFocus;

  /// The tile to show open, by machine and work, where the finder went to one of its commands: its
  /// group is opened and the tile unfolded, so what is marked can be seen.
  final String? reveal;

  /// Adds a machine: this computer, or one reached over ssh.
  final VoidCallback? onAddAMachine;

  /// Opens the page of this computer, where Porelo can be set up on it; null where it has one or this window cannot.
  final VoidCallback? onSetUpThisComputer;

  /// Starts this computer's stopped guest when it is the only machine in scope.
  final Command? startVm;

  /// This computer's stopped guest where no other machine could run work, which the page says in place of a count.
  final Machine? stoppedVm;

  /// Every machine watched.
  final Machines machines;

  /// The machine of a Tasks leaf; absent on the global Work page.
  final Machine? onlyMachine;

  /// Why the main action cannot start work in this scope.
  final String newWorkUnavailable;

  /// Where the tiles come from.
  final Attention attention;

  /// Draws one tile, with everything it can be told to do.
  final Widget Function(Tile tile) tile;

  /// Starts new work, asking where; null where no machine answers.
  final VoidCallback? onNewWork;

  @override
  State<WorkPage> createState() => _WorkPageState();
}

class _WorkPageState extends State<WorkPage> {
  WorkView get _view => widget.view;

  /// Where each tile is drawn, by machine and work, to scroll a revealed one into view. Every tile
  /// keeps its own key, so the tree under a tile never changes when one is revealed or no longer is:
  /// a menu open on it would lose its tile.
  final Map<String, GlobalKey> _where = <String, GlobalKey>{};
  String? _scrolledTo;

  Set<String> get _open => _view.open;
  set _open(Set<String> value) => _view.open = value;
  bool get _withoutAProject => _view.withoutAProject;
  set _withoutAProject(bool value) => _view.withoutAProject = value;

  /// How often the terminal of a row is looked at: one call a row, one at a time, on the connection
  /// the person's own actions go through.
  static const Duration _terminalsEvery = Duration(seconds: 30);

  Timer? _lookingAtTerminals;
  bool _looking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_lookAtTerminals());
    _lookingAtTerminals = Timer.periodic(pollEvery(_terminalsEvery), (_) => unawaited(_lookAtTerminals()));
  }

  @override
  void dispose() {
    _lookingAtTerminals?.cancel();
    super.dispose();
  }

  /// Asks of every running terminal whether it still has its session, so its row and its tab can say
  /// so folded as well: a session that ended is otherwise found only by opening it.
  Future<void> _lookAtTerminals() async {
    if (_looking) return;
    _looking = true;
    try {
      for (final machine in widget.attention.machinesOnce) {
        if (widget.onlyMachine != null && machine != widget.onlyMachine) continue;
        // A machine not answering has nothing to say, and each call would wait for that.
        if (widget.machines.watching(machine)?.reachability != Reachability.connected) continue;
        for (final tile in widget.attention.tilesOn(machine)) {
          final task = tile.task;
          if (task == null || !task.running || task.mode == Mode.unattended) continue;
          if (!mounted) return;
          try {
            final asked = _view.newTerminalsAsked;
            final screen = await tile.fleet.backend.screen(task.name, last: 1);
            if (!mounted) return;
            if (asked == _view.newTerminalsAsked) _view.terminalSaid(machine.name, task, live: screen.live);
          } on Object {
            // A Porelo without Screen, or one not answering now: nothing is known, so nothing is said.
          }
        }
      }
    } finally {
      _looking = false;
    }
  }

  /// The list's first order: work that asks for a person, then the starts by where they stand with what came up new,
  /// then the rest, the work active last first within each.
  static String _stateKey(_Row row) {
    final (group, at) = switch (row) {
      _TileRow(:final tile) => switch (tile.demand) {
        Demand.question || Demand.ended || Demand.gate || Demand.held => ('0${tile.demand.index}', _began(tile)),
        _ when row.isReady => ('11', _began(tile)),
        _ => ('2${tile.demand.index}', _began(tile)),
      },
      _StartedRow(:final start) => (
        switch (start.phase) {
          StartPhase.starting => '10',
          StartPhase.waiting => '12',
          StartPhase.needsYou => '13',
        },
        DateTime.tryParse(start.start?.startedAt ?? '')?.millisecondsSinceEpoch ?? 0,
      ),
    };
    return '$group${(_latest - at).toString().padLeft(16, '0')}';
  }

  static int _began(Tile tile) => tile.task?.startedAt?.millisecondsSinceEpoch ?? 0;

  static const int _latest = 9999999999999;

  /// The machine a person already has while none is connected, one that is away first: it answered before, why it is not
  /// called into is known, or it is this computer with Porelo installed. Null where there is none of these.
  ({Machine machine, FleetModel fleet})? _silentMachine() {
    final known = [
      for (final machine in widget.machines.all)
        if (widget.machines.watching(machine) case final fleet?
            when !widget.machines.lacksPorelo(machine) &&
                fleet.reachability != Reachability.incompatible &&
                (fleet.answered ||
                    fleet.notNow != null ||
                    machine.isThisComputer && widget.machines.poreloIsInstalledHere))
          (machine: machine, fleet: fleet),
    ];
    return known.where((each) => each.fleet.away).firstOrNull ?? known.firstOrNull;
  }

  /// The first start, while there is no work anywhere: a machine, a
  /// project or none, then the first work. Each step says when it is done, and the window opens
  /// on the work once there is some.
  Widget _firstSteps(BuildContext context) {
    final machineReady = widget.machines.all.any(
      (each) => widget.machines.watching(each)?.reachability == Reachability.connected,
    );
    final silent = machineReady ? null : _silentMachine();
    final projectReady =
        _withoutAProject ||
        widget.machines.all.any(
          (each) =>
              (widget.machines.watching(each)?.projects ?? const []).any((project) => project.name != defaultProject),
        );
    Widget step(int number, String key, String title, String says, bool done, bool open, List<Widget> actions) => Card(
      key: ValueKey<String>('first-step $key'),
      child: ListTile(
        leading: CircleAvatar(child: done ? const Icon(Icons.check) : Text('$number')),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(says),
            if (open && !done) ...<Widget>[
              const SizedBox(height: Space.small),
              Wrap(spacing: Space.small, runSpacing: Space.tight, children: actions),
            ],
          ],
        ),
      ),
    );
    return Column(
      key: const Key('work-none'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          'No work yet. Three steps, and the first work runs; machines and projects are '
          'then under Set up, out of the way.',
        ),
        const SizedBox(height: Space.small),
        step(
          1,
          'machine',
          'A machine',
          switch (silent) {
            (:final machine, :final fleet) when machine.isLima && fleet.notNow != null => fleet.notNow!.message,
            (:final machine, :final fleet) when fleet.notNow?.stopped ?? false =>
              '${machine.name} is stopped. Start it from its machine page.',
            (:final machine, :final fleet) when fleet.away => '${machine.name} does not answer.',
            _ when widget.onSetUpThisComputer != null =>
              'Where work runs: this computer, a server of your organization, or a machine you reach over ssh.',
            _ when widget.machines.all.any(widget.machines.lacksPorelo) =>
              'Where work runs: a server of your organization, or a machine you reach over ssh.',
            _ => 'Where work runs: this computer, or one you reach over ssh.',
          },
          machineReady,
          true,
          <Widget>[
            if (silent == null) ...<Widget>[
              FilledButton(
                key: const Key('first-add-machine'),
                onPressed: widget.onAddAMachine,
                child: const Text('Set up a machine'),
              ),
              if (widget.onSetUpThisComputer case final setUpHere?)
                OutlinedButton(
                  key: const Key('first-set-up-here'),
                  onPressed: setUpHere,
                  child: const Text('Set up this computer'),
                ),
            ] else if (silent.fleet.away)
              FilledButton(
                key: const Key('first-try-again'),
                // Never gray at the window's own tries, at which it would flicker; a try under way is not begun twice.
                onPressed: () {
                  if (silent.fleet.reachability != Reachability.connecting) unawaited(silent.fleet.connect());
                },
                child: const Text('Try again'),
              ),
          ],
        ),
        step(
          2,
          'project',
          'A project, or Default',
          'How work runs: its repositories, who reviews what it pushes. A project comes from your Porelo organization; '
              'work can also run in Default, the project every machine has.',
          projectReady,
          machineReady,
          <Widget>[
            OutlinedButton(
              key: const Key('first-no-project'),
              onPressed: () => setState(() => _withoutAProject = true),
              child: const Text('Skip: work in the Default project'),
            ),
          ],
        ),
        step(
          3,
          'work',
          'The first work',
          'An agent, in a repository, on the machine.',
          false,
          machineReady && projectReady,
          <Widget>[
            FilledButton(
              key: const Key('first-new-work'),
              onPressed: widget.onNewWork,
              child: const Text('Start the first work'),
            ),
          ],
        ),
      ],
    );
  }

  static String _stoppedWords(Machine vm) => 'The ${vm.isLima ? 'VM' : 'distribution'} is stopped';

  /// In place of the first steps while the one machine is stopped: it may well have work, and has a machine already.
  Widget _stopped(Machine vm) => Card(
    key: const Key('work-vm-stopped'),
    child: ListTile(
      leading: const Icon(Icons.pause_circle_outline),
      title: Text(_stoppedWords(vm), style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('Its files and settings stay. Start it when you want to run work here.'),
          if (widget.startVm case final command?) ...<Widget>[
            const SizedBox(height: Space.small),
            FilledButton(
              key: Key(command.id),
              onPressed: command.available ? command.run : null,
              child: Text(command.label),
            ),
            if (command.unavailable case final why?) Text(sentence(why)),
          ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[
      widget.attention,
      _view,
      ?widget.startsChanged,
      for (final machine in widget.machines.all) ?widget.machines.watching(machine),
    ]),
    builder: (context, _) => _build(context),
  );

  Widget _head(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Space.normal),
    child: Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: WindowSize.fromContext(context) == WindowSize.compact ? double.infinity : null,
        child: SegmentedButton<bool>(
          key: const Key('work-view'),
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: Theme.of(context).colorScheme.primaryContainer,
            selectedForegroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
          segments: const <ButtonSegment<bool>>[
            ButtonSegment<bool>(value: false, label: Text('List', key: Key('work-view-list'))),
            ButtonSegment<bool>(value: true, label: Text('Running', key: Key('work-view-running'))),
          ],
          selected: <bool>{_view.running},
          onSelectionChanged: (chosen) => _view.running = chosen.single,
        ),
      ),
    ),
  );

  Widget _leafHead(BuildContext context, List<_Row> rows) {
    final supplied = widget.head;
    final head = supplied is PageHead ? supplied : null;
    final scope = PageExplanationScope.listOf(context);
    final work = rows.length == 1 ? 'piece of work' : 'pieces of work';
    final machines = rows.map((row) => row.machine).toSet().length;
    final countKnown = widget.attention.workRead(onlyMachine: widget.onlyMachine);
    final target = WindowSize.fromContext(context).showsTwoPanes ? Sizes.leafSort : Sizes.touchTarget;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (supplied != null && head == null) supplied,
          PageHead(
            title: head?.title ?? 'Work',
            id: _view.running ? null : head?.id ?? scope?.id,
            settings: head?.settings ?? scope?.settings,
            path: head?.path ?? const [],
            pathKeys: head?.pathKeys ?? const {},
            pathKey: head?.pathKey ?? const Key('leaf-path'),
            titleKey: head?.titleKey,
            status: head?.status,
            subtitle: widget.stoppedVm != null
                ? _stoppedWords(widget.stoppedVm!)
                : !countKnown
                ? 'Not read: a machine is not answering or its list is still being read'
                : widget.onlyMachine != null
                ? '${counted(rows.length, 'task', 'tasks')} · ${_states(rows)}'
                : '${rows.length} $work on $machines ${machines == 1 ? 'machine' : 'machines'} · ${_states(rows)}',
            subtitleKey: const Key('work-list-subtitle'),
            controls: _view.running
                ? null
                : Row(
                    children: [
                      Expanded(
                        child: FilterWidth(
                          hint: 'Name, project or machine',
                          child: Focus(
                            onKeyEvent: (_, event) {
                              if (event is KeyDownEvent &&
                                  event.logicalKey == LogicalKeyboardKey.escape &&
                                  _view.search.text.isNotEmpty) {
                                _view.search.clear();
                                return KeyEventResult.handled;
                              }
                              return KeyEventResult.ignored;
                            },
                            child: TextField(
                              key: const Key('work-list-filter'),
                              controller: _view.search,
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Name, project or machine',
                                prefixIcon: const Icon(Icons.search, size: Sizes.rowIcon),
                                suffixIcon: IconButton(
                                  key: const Key('work-list-filter-close'),
                                  tooltip: 'Clear the filter',
                                  onPressed: _view.search.clear,
                                  icon: const Icon(Icons.close, size: Sizes.rowIcon),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        key: const Key('work-list-sort'),
                        tooltip: _view.sort,
                        onSelected: _view.sortBy,
                        itemBuilder: (_) => [
                          for (final sort in _sorts(rows))
                            CheckedPopupMenuItem<String>(
                              key: ValueKey<String>('work-list-sort ${sort.label}'),
                              value: sort.label,
                              checked: sort.label == _view.sort,
                              child: Text(sort.label),
                            ),
                        ],
                        child: SizedBox(
                          width: target,
                          height: target,
                          child: const Icon(Icons.sort, size: Sizes.rowIcon),
                        ),
                      ),
                    ],
                  ),
            action: FilledButton.icon(
              key: const Key('new-work'),
              onPressed: widget.onNewWork,
              icon: const Icon(Icons.add, size: Sizes.rowIcon),
              label: const Text('New work'),
            ),
          ),
          if (widget.onNewWork == null)
            Text('New work: ${widget.newWorkUnavailable}', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  /// How many of [rows] run, start and are ready, a kind there is none of left out; with none of them, that none runs.
  static String _states(List<_Row> rows) {
    final ready = rows.where((row) => row.isReady).length;
    // Work its agent said is done is not running work, though its container may be up.
    final running = rows.where((row) => row is _TileRow && (row.tile.task?.runningWork ?? false)).length - ready;
    final starting = rows.where((row) => row is _StartedRow && row.start.phase == StartPhase.starting).length;
    return [
      if (running > 0 || starting + ready == 0) '$running running',
      if (starting > 0) '$starting starting',
      if (ready > 0) '$ready ready',
    ].join(' · ');
  }

  List<SectionSort> _sorts(List<_Row> rows) => [
    SectionSort('Sorted by state', (row) => _stateKey(rows[row])),
    SectionSort('Sorted by name', (row) => rows[row].name),
    SectionSort('Sorted by project', (row) => rows[row].project),
    SectionSort('Sorted by machine', (row) => rows[row].machine.name),
  ];

  Widget _build(BuildContext context) {
    final reveal = widget.reveal;
    final rows = <_Row>[
      for (final machine in widget.attention.machinesOnce)
        if (widget.onlyMachine == null || machine == widget.onlyMachine) ...[
          for (final start in widget.startsOn?.call(machine) ?? const <StartRow>[]) _StartedRow(start),
          // One that comes up has its start's row until it stands, so nothing opens a terminal in it before.
          for (final tile in widget.attention.tilesOn(machine))
            if (widget.startsOn == null || tile.task == null || !tile.fleet.isStarting(tile.task!)) _TileRow(tile),
        ],
    ];
    if (reveal != null && rows.any((row) => row.place == reveal)) {
      // Where the finder went to one of a row's commands: the list, with that row open. Said on the way
      // through this frame, so nobody is told of it twice.
      _view.showRevealed(reveal);
      if (_scrolledTo != reveal) {
        _scrolledTo = reveal;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final there = _where[reveal]?.currentContext;
          // Moved only where it is out of view: a row on screen stays where it is.
          if (there != null && there.mounted) {
            unawaited(Scrollable.ensureVisible(there, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
          }
        });
      }
    } else if (reveal == null) {
      _scrolledTo = null;
    }
    final sorts = _sorts(rows);
    final sorting = sorts.firstWhere((sort) => sort.label == _view.sort, orElse: () => sorts.first);
    final places = [for (var place = 0; place < rows.length; place++) place];
    places.sort((a, b) {
      final order = sorting.keyOf(a).toLowerCase().compareTo(sorting.keyOf(b).toLowerCase());
      return order == 0 ? a.compareTo(b) : (_view.descending ? -order : order);
    });
    final shown = [
      for (final place in places)
        if (_view.finds(rows[place].words)) rows[place],
    ];
    final theme = Theme.of(context);
    final list = ListView(
      key: const Key('work-page'),
      padding: const EdgeInsets.symmetric(horizontal: Space.normal),
      children: <Widget>[
        if (rows.isEmpty && widget.onlyMachine == null)
          switch (widget.stoppedVm) {
            final vm? => _stopped(vm),
            null => _firstSteps(context),
          }
        else
          TileFolding(
            open: _open,
            toggle: (tile) => setState(() {
              _open = <String>{..._open};
              if (!_open.remove(tile)) _open.add(tile);
            }),
            child: Material(
              color: listCardColour(theme.colorScheme),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: theme.colorScheme.outlineVariant, width: Space.hairline),
                borderRadius: BorderRadius.circular(Radii.medium),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.normal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (place, row) in shown.indexed) ...[
                      if (place > 0) const Divider(height: Space.hairline),
                      KeyedSubtree(
                        key: _where.putIfAbsent(row.place, GlobalKey.new),
                        child: switch (row) {
                          _TileRow(:final tile) => widget.tile(tile),
                          _StartedRow(:final start) => widget.startRow?.call(start) ?? const SizedBox.shrink(),
                        },
                      ),
                    ],
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.normal),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Nothing matches the filter.'),
                            TextButton(onPressed: _view.search.clear, child: const Text('Clear the filter')),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
    final focus = widget.listFocus;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight * Sizes.leafHeadHeightFraction),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _leafHead(context, rows),
                  if (widget.explanation case final explanation?) Offstage(offstage: _view.running, child: explanation),
                  _head(context),
                ],
              ),
            ),
          ),
          Expanded(
            child: _view.running
                ? widget.running(context)
                : (focus == null ? list : Focus(focusNode: focus, child: list)),
          ),
        ],
      ),
    );
  }
}

/// One row of the list: a piece of work, or a start that is none yet.
sealed class _Row {
  /// Where it is kept among the rows, by machine and work, and never another row's.
  String get place;

  Machine get machine;

  String get name;

  String get project;

  /// What the search goes through.
  String get words;

  /// Whether it came up and nobody opened its terminal since.
  bool get isReady => false;
}

class _TileRow extends _Row {
  _TileRow(this.tile);

  final Tile tile;

  // A question whose work the machine does not list yet is kept by the work the question names.
  @override
  String get place => '${tile.machine.name}/${tile.task?.name ?? tile.questions.firstOrNull?.task ?? ''}';

  @override
  Machine get machine => tile.machine;

  @override
  String get name => tile.task?.name ?? '';

  @override
  String get project => WorkRow.projectOf(tile.task);

  @override
  String get words => WorkView.wordsOf(tile);

  @override
  bool get isReady => WorkRow.isNew(tile);
}

class _StartedRow extends _Row {
  _StartedRow(this.start);

  final StartRow start;

  // A space, which no container's name has, keeps it apart from a piece of work's.
  @override
  String get place => '${start.machine.name}/${start.id}';

  @override
  Machine get machine => start.machine;

  @override
  String get name => start.title;

  @override
  String get project => start.project;

  @override
  String get words => WorkView.wordsOfStart(start);
}
