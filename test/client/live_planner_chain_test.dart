@Tags(<String>['live'])
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/planning_fake.dart' show MockPlanningClient;
import 'package:porelo_planning/src/block/planner_project_list.dart';
import 'package:porelo_planning/src/board.dart';
import 'package:porelo_planning/src/plans.dart';
import 'package:porelo_planning/src/shared/planning_machines.dart' show PlanningProjectEntry;

import 'planner_proxy.dart';

/// What the window pays, end to end, for the planning chain (window, planner, GitHub adapter) as its board grows. The
/// chain fixture named by `PORELO_CHAIN_FIXTURE` (a folder with `start.sh <issues>` and `stop.sh`) is started once
/// per board size of `PORELO_CHAIN_SIZES` (`1000,2000,4000` by default, smallest first); `start.sh` returns once the
/// first board is served and prints the planner's `address=`, `project=` and `firstBoardMs=` lines, and `stop.sh` writes
/// the planner's JFR table, whose path the printed table names. The planning screen's own source, list of projects and
/// boards run as the window runs them, in this process, so the memory measured is the window's code's own.
///
/// For each size: the first board a window shows right after the planner started (once), then, after
/// `PORELO_CHAIN_WARMUPS` unmeasured runs (5), the median of `PORELO_CHAIN_RUNS` (5) of: a new window's board shown
/// (opening the project), a move of a story to another waiting state until its card shows saved there (and back,
/// unmeasured), and a person's refresh until the board is live again; with the process's resident memory the board
/// holds. Each step to a larger board may cost at most a factor per doubling (time 3, memory 2.5, as the porelo
/// acceptance kit's linear limits state them; a step of another ratio the factor raised to its ratio's binary
/// logarithm). A time below [_timeFloor] at the larger size, or memory below [_memoryFloor], is too small to say
/// anything and is not judged. The table of every figure is printed whether the limits hold or not. The loads are
/// counted as the counting test counts them: no board is paged, and every change stream ends with its window.
void main() {
  final env = Platform.environment;
  final fixture = env['PORELO_CHAIN_FIXTURE'] ?? '';
  final warmups = int.tryParse(env['PORELO_CHAIN_WARMUPS'] ?? '') ?? 5;
  final runs = int.tryParse(env['PORELO_CHAIN_RUNS'] ?? '') ?? 5;
  final sizes = [
    for (final each in (env['PORELO_CHAIN_SIZES'] ?? '1000,2000,4000').split(','))
      if (each.trim().isNotEmpty) int.parse(each.trim()),
  ];

  test(
    'the window pays for the planning chain in proportion to the board, and loads only the project it shows',
    () async {
      expect(sizes.length, greaterThanOrEqualTo(2), reason: 'PORELO_CHAIN_SIZES names fewer than two board sizes');
      final points = <_Point>[];
      final reports = <String>[];
      final loads = <String>[];
      final overLoads = <String>[];
      for (final size in sizes) {
        final chain = await _Chain.start(fixture, size);
        try {
          final proxy = await CountingProxy.start(chain.address);
          try {
            final open = <Duration>[], move = <Duration>[], taken = <Duration>[], refresh = <Duration>[];
            final moveItems = <int>[];
            final memory = <int>[];
            final refusedBefore = <String>{};
            // The project's work reads, by the step of each window that asked them.
            int works() => proxy.asked('GET', RegExp(r'^/projects/([^/]+)/work$')).values.fold(0, (a, b) => a + b);
            var workShow = 0, workMove = 0, workRefresh = 0;
            Duration? first;
            for (var run = 0; run < 1 + warmups + runs; run++) {
              final measured = run > warmups;
              final window = await _Window.start(proxy);
              try {
                final before = ProcessInfo.currentRss;
                var worksBefore = works();
                final shown = await window.show(chain.project);
                workShow += works() - worksBefore;
                worksBefore = works();
                final held = ProcessInfo.currentRss - before;
                first ??= shown;
                // Each run moves another story forward, as a waiting state's box takes a story only from a state
                // before it: the move is never taken back.
                // A move the planner refuses (the fixture's board holds one its closed-parent rule refuses) is
                // passed over, and the next story moved.
                Duration? moved;
                var items = 1;
                // Within one window a refused story is not tried again.
                final refusedHere = <String>{};
                while (moved == null) {
                  final (story, to) = window.aMove({...refusedBefore, ...refusedHere});
                  items = window.itemsOf(story);
                  moved = await window.move(story, to);
                  // A story the screen refused as changed meanwhile may move in the next window; one the planner's
                  // rules refuse is passed over for good.
                  if (moved == null) (window.lastRefusalStale ? refusedHere : refusedBefore).add(story);
                }
                workMove += works() - worksBefore;
                worksBefore = works();
                final refreshed = await window.refresh();
                workRefresh += works() - worksBefore;
                if (measured) {
                  open.add(shown);
                  move.add(moved);
                  taken.add(window.lastTaken!);
                  moveItems.add(items);
                  refresh.add(refreshed);
                  memory.add(held);
                }
              } finally {
                await window.close();
              }
            }
            points.add(
              _Point(
                size,
                first: first!,
                open: _median(open),
                move: _median(move),
                taken: _median(taken),
                moveItems: _medianInt(moveItems),
                refresh: _median(refresh),
                memory: _medianInt(memory),
              ),
            );
            loads.add(
              '$size: planner start to first board ${chain.plannerFirstBoard ?? '?'} ms; ${_loads(proxy)}; '
              'moves refused as changed meanwhile ${_Window.staleMoves}, refreshes without a new revision '
              '${_Window.refreshesUnchanged}; work read while showing $workShow, moving $workMove, refreshing '
              '$workRefresh',
            );
            _Window.staleMoves = 0;
            _Window.refreshesUnchanged = 0;
            expect(
              proxy.asked('GET', RegExp(r'^/projects/([^/]+)/stories(\?|$)')),
              isEmpty,
              reason: 'no board is paged',
            );
            expect(proxy.openStreams, isEmpty, reason: 'every change stream ends when its window closes');
            // The project's work is read once when its board is first live; no move, save or refresh reads it again.
            final windows = 1 + warmups + runs;
            // Judged after the table is printed, so a run that breaks it still shows what it measured.
            if (!proxy.asked('GET', RegExp(r'^/projects/([^/]+)/work$')).values.every((times) => times <= windows)) {
              overLoads.add('$size: the work was read more than once per window: ${_loads(proxy)}');
            }
          } finally {
            await proxy.close();
          }
        } finally {
          reports.add(await chain.stop());
        }
      }

      // ignore: avoid_print
      print(_table(points, loads, reports));
      expect(overLoads, isEmpty, reason: overLoads.join('\n'));
      final broken = _broken(points);
      expect(broken, isEmpty, reason: broken.join('\n'));
    },
    skip: fixture.isEmpty ? 'PORELO_CHAIN_FIXTURE names no planning chain to measure' : false,
    timeout: const Timeout(Duration(minutes: 60)),
  );
}

/// One run of the chain fixture at one board size.
class _Chain {
  _Chain._(this._fixture, this._run, this.address, this.project, this.plannerFirstBoard);

  /// Starts the fixture with a board of [issues] and reads where its planner listens and which project it serves.
  static Future<_Chain> start(String fixture, int issues) async {
    // A run folder of its own per start, short enough for the planner's socket paths and private, since start.sh
    // refuses one that is not empty and stop.sh leaves its recording and report there.
    final runs = Directory('$fixture/r')..createSync(recursive: true);
    final run = Directory('${runs.path}/$issues-${DateTime.now().millisecondsSinceEpoch % 100000}')..createSync();
    await Process.run('chmod', ['700', runs.path, run.path]);
    final started = await Process.run(
      'bash',
      ['$fixture/start.sh', '$issues'],
      workingDirectory: fixture,
      environment: {'CHAIN_RUN': run.path},
    );
    final out = '${started.stdout}';
    if (started.exitCode != 0) fail('the chain fixture did not start at $issues issues:\n$out${started.stderr}');
    String? value(String key) => RegExp('^\\s*$key\\s*[=:]\\s*(\\S+)\\s*\$', multiLine: true).firstMatch(out)?.group(1);
    // `socket=` names the planner's planner.json, not a socket: the window here reaches the planner at its address.
    // A unix socket is named `unix:<path>`; the proxy takes the path itself.
    final address = value('address')?.replaceFirst(RegExp('^unix:'), '');
    final project = value('project');
    if (address == null || project == null) fail('start.sh printed no address or no project:\n$out');
    return _Chain._(fixture, run.path, address, project, value('firstBoardMs'));
  }

  final String _fixture;
  final String _run;
  final String address;
  final String project;

  /// The planner's own time from its start to its first board, as start.sh printed it, in ms; null when not printed.
  final String? plannerFirstBoard;

  /// Stops the fixture and gives its JFR table, read at once since the next size's run writes the same file, or what
  /// stop.sh said when it wrote none.
  Future<String> stop() async {
    final stopped = await Process.run(
      'bash',
      ['$_fixture/stop.sh'],
      workingDirectory: _fixture,
      environment: {'CHAIN_RUN': _run},
    );
    final report = File('$_run/report.md');
    return stopped.exitCode == 0 && report.existsSync()
        ? report.readAsStringSync()
        : 'no JFR table (stop.sh ${stopped.exitCode}: ${stopped.stdout}${stopped.stderr})';
  }
}

/// A time below this at the larger size is too short to judge its growth.
const _timeFloor = Duration(milliseconds: 50);

/// Memory below this at the larger size is too small to judge its growth.
const _memoryFloor = 32 * 1024 * 1024;

/// The factors per doubling, as the acceptance kit's linear limits state them.
const _timeFactor = 3.0;
const _memoryFactor = 2.5;

/// One window as the planning screen runs it: its source, its list of projects and its boards.
class _Window {
  _Window._(this._proxy, this._list, this._boards);

  static Future<_Window> start(CountingProxy proxy) async {
    final connection = PlannerConnection(proxy.open, label: 'chain');
    final tracker = HttpTrackerSource(connection);
    final planner = HttpPlannerSource(connection);
    final list = PlannerProjectList(period: () => const Duration(seconds: 20), polls: true);
    list.use(connection.listProjects);
    await _until(() => list.value != null, 'the planner listed no projects');
    final client = MockPlanningClient(
      () => [
        PlanningProvider(
          name: 'chain',
          connected: true,
          projects: [for (final entry in list.value ?? const <PlanningProjectEntry>[]) entry.name],
          projectEntries: list.value ?? const [],
          tracker: tracker,
          planner: planner,
        ),
      ],
      changes: list,
      currentProvider: () => 'chain',
    );
    return _Window._(proxy, list, MachineBoards(client));
  }

  final PlannerProjectList _list;
  final MachineBoards _boards;
  final CountingProxy _proxy;

  /// Moves the screen refused as changed meanwhile, passed over; refreshes after which no new revision came.
  static int staleMoves = 0, refreshesUnchanged = 0;

  /// From the last move saved's gesture until the planner took its write.
  Duration? lastTaken;

  /// Whether the last move refused was refused as changed meanwhile.
  bool lastRefusalStale = false;

  /// Shows [project] and waits until its whole board is live.
  Future<Duration> show(String project) => _timed(() async {
    _boards.select(project);
    await _until(() {
      final board = _boards.selected;
      return board?.project == project && board!.live && board.snapshot?.complete == true;
    }, 'the board of $project never came whole');
  });

  /// The items of [story]: the story and the issues its row lists.
  int itemsOf(String story) => 1 + (_boards.selected!.stories.firstWhere((each) => each.id == story).issues.length);

  /// A move the board shown offers: a story not in [refusedBefore], in a waiting state, forward to a later waiting
  /// state it may enter; a story moved before moves on further.
  (String, String) aMove(Set<String> refusedBefore) {
    final board = _boards.selected!;
    final waiting = board.states.where((state) => state.kind == 'WAITING').toList();
    for (final story in board.stories.where((each) => !refusedBefore.contains(each.id))) {
      final from = board.states.indexWhere((state) => state.name == story.state);
      if (from < 0 || board.states[from].kind != 'WAITING') continue;
      for (final to in waiting) {
        if (board.states.indexOf(to) > from && board.storyMayEnter(story, to)) return (story.id, to.name);
      }
    }
    fail('the board of ${board.project} offers no further story a move forward between waiting states');
  }

  /// Moves [story] of the board shown to [to] and waits until its card shows it saved there; null when the screen
  /// or the planner refused it, as its card or a move problem new since the move began says.
  Future<Duration?> move(String story, String to) async {
    final board = _boards.selected!;
    final problemBefore = board.moveProblem;
    String? said() => board.refusalOf(story) ?? (board.moveProblem != problemBefore ? board.moveProblem : null);
    final began = DateTime.now();
    final sent = _proxy.requests.length;
    final time = await _timed(() async {
      await _moveSaved(board, story, to, () => said() != null);
    });
    final refusal = said();
    if (refusal == null) {
      // The planner took the move when its answer to the move's write began to come back.
      final write = _proxy.requests
          .skip(sent)
          .where((each) => each.method == 'POST' && RegExp(r'^/projects/[^/]+/moves$').hasMatch(each.path))
          .firstOrNull;
      expect(
        write?.answered,
        isNotNull,
        reason: 'the move of $story to $to was saved without a write the planner took',
      );
      lastTaken = write!.answered!.difference(began);
      return time;
    }
    lastRefusalStale = refusal.startsWith('Planning changed');
    if (lastRefusalStale) staleMoves++;
    // ignore: avoid_print
    print('passed over: the move of $story to $to was refused: $refusal');
    return null;
  }

  Future<void> _moveSaved(ProjectBoard board, String story, String to, bool Function() refused) async {
    final sent = _proxy.requests.length;
    await board.move(story, to, revision: board.snapshot!.revision);
    // A move whose preview warns waits for the person's Confirm, which they give as part of the move.
    if (board.question != null) await board.confirmMove();
    await _until(
      () => refused() || !board.holdsMoves && board.stories.any((each) => each.id == story && each.state == to),
      () =>
          'the move of $story to $to never showed saved: the story stands in '
          '${board.stories.where((each) => each.id == story).firstOrNull?.state}, holdsMoves ${board.holdsMoves}, '
          'saving ${board.saving}, question ${board.question != null}, problem ${board.moveProblem}, '
          'held saves ${board.heldSaves.length}, live ${board.live}; asked since: '
          '${[for (final each in _proxy.requests.skip(sent)) '${each.method} ${each.path}'].join(', ')}',
    );
  }

  /// A person's refresh of the board shown, until it is live again.
  /// A person's refresh of the board shown: until the planner took it and the board is live and whole again, as the
  /// person sees it. Whether its stream then brings a new revision is counted apart, outside the time: a tracker
  /// that changed nothing keeps the revision.
  Future<Duration> refresh() async {
    final board = _boards.selected!;
    final seen = board.snapshot?.revision;
    final time = await _timed(() async {
      await board.reloadPlanning();
      await _until(
        () => board.live && !board.saving && board.snapshot?.complete == true,
        'the board never came back live',
      );
    });
    if (!await _waitFor(() => board.snapshot?.revision != seen, const Duration(seconds: 3))) refreshesUnchanged++;
    return time;
  }

  Future<void> close() async {
    _boards.dispose();
    _list.dispose();
    // The change stream's socket ends a moment after its board lets go.
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

/// What one board size cost, each a median.
class _Point {
  _Point(
    this.size, {
    required this.first,
    required this.open,
    required this.move,
    required this.taken,
    required this.moveItems,
    required this.refresh,
    required this.memory,
  });

  final int size;
  final Duration first, open, move, taken, refresh;
  final int memory, moveItems;

  /// The times the limits judge. From the planner's taking of a move to its save, the time follows the tracker's
  /// write pace over the items the story's move writes, and the fixture's stories grow with the board; so the move is
  /// judged until the planner took it (the window's and the planner's own work), and its time until saved is shown
  /// beside the items it wrote, not judged.
  Map<String, Duration> get times => {
    'first board after start': first,
    'board opened': open,
    'move taken': taken,
    'refresh': refresh,
  };
}

/// One line per broken limit, saying what was allowed and what was measured.
List<String> _broken(List<_Point> points) {
  final broken = <String>[];
  for (var i = 1; i < points.length; i++) {
    final small = points[i - 1], large = points[i];
    final steps = math.log(large.size / small.size) / math.ln2;
    final timeAllowed = math.pow(_timeFactor, steps).toDouble();
    final memoryAllowed = math.pow(_memoryFactor, steps).toDouble();
    for (final name in small.times.keys) {
      final was = small.times[name]!, now = large.times[name]!;
      if (now < _timeFloor) continue;
      final factor = now.inMicroseconds / math.max(was.inMicroseconds, _timeFloor.inMicroseconds);
      if (factor > timeAllowed) {
        broken.add(
          '$name from ${small.size} to ${large.size}: ${_ms(was)} to ${_ms(now)}, '
          'x${factor.toStringAsFixed(2)} where x${timeAllowed.toStringAsFixed(2)} is allowed',
        );
      }
    }
    if (large.memory >= _memoryFloor) {
      final factor = large.memory / math.max(small.memory, _memoryFloor);
      if (factor > memoryAllowed) {
        broken.add(
          'memory held from ${small.size} to ${large.size}: ${_mib(small.memory)} to ${_mib(large.memory)}, '
          'x${factor.toStringAsFixed(2)} where x${memoryAllowed.toStringAsFixed(2)} is allowed',
        );
      }
    }
  }
  return broken;
}

String _table(List<_Point> points, List<String> loads, List<String> reports) {
  final out = StringBuffer('planning chain, as the window measures it (first board once, the rest medians)\n');
  out.writeln(
    'issues\tfirst board after start\tboard opened\tmove taken\tmove saved\tstory items\trefresh\tmemory held',
  );
  for (final point in points) {
    out.writeln(
      '${point.size}\t${_ms(point.first)}\t${_ms(point.open)}\t${_ms(point.taken)}\t${_ms(point.move)}\t'
      '${point.moveItems}\t${_ms(point.refresh)}\t'
      '${_mib(point.memory)}',
    );
  }
  out.writeln('loads per board size:');
  for (final line in loads) {
    out.writeln('  $line');
  }
  out.writeln("the planner's JFR tables:");
  for (var i = 0; i < reports.length; i++) {
    out.writeln('--- ${points.length > i ? points[i].size : '?'} issues');
    out.writeln(reports[i]);
  }
  return out.toString();
}

/// The requests one board size's windows made, by kind.
String _loads(CountingProxy proxy) {
  String of(String method, String kind) => '${proxy.asked(method, RegExp('^/projects/([^/]+)/$kind\$'))}';
  final lists = proxy.requests.where((each) => each.method == 'GET' && each.path == '/projects').length;
  return 'requests ${proxy.requests.length}, /projects $lists, events ${of('GET', 'events')}, '
      'saves ${of('GET', 'saves')}, work ${of('GET', 'work')}, refresh ${of('POST', 'refresh')}';
}

Future<Duration> _timed(Future<void> Function() step) async {
  final clock = Stopwatch()..start();
  await step();
  return clock.elapsed;
}

Duration _median(List<Duration> all) => (all.toList()..sort())[all.length ~/ 2];

int _medianInt(List<int> all) => (all.toList()..sort())[all.length ~/ 2];

String _ms(Duration time) => '${(time.inMicroseconds / 1000).toStringAsFixed(1)} ms';

String _mib(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';

/// Waits until [done] holds, at most [most]; whether it came.
Future<bool> _waitFor(bool Function() done, Duration most) async {
  final end = DateTime.now().add(most);
  while (!done()) {
    if (DateTime.now().isAfter(end)) return false;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  return true;
}

/// Waits until [done] holds, at most 60 seconds, and fails with [why], a text or a function giving it, past them.
Future<void> _until(bool Function() done, Object why) async {
  final end = DateTime.now().add(const Duration(seconds: 60));
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail(why is String Function() ? why() : '$why');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}
