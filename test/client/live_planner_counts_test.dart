@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/planning_fake.dart' show MockPlanningClient;
import 'package:porelo_planning/src/block/planner_project_list.dart';
import 'package:porelo_planning/src/shared/planning_machines.dart' show PlanningProjectEntry, PlanningProjectState;
import 'package:porelo_planning/src/board.dart';
import 'package:porelo_planning/src/plans.dart';

import 'planner_proxy.dart';

/// The window's part of the end-to-end guard on what the planner loads and polls: a running porelo-planner, named by
/// `PORELO_PLANNER_ADDRESS` (`host:port`, or a unix socket's path; `PORELO_PLANNER_MORE_PROJECTS` adds projects by
/// name, comma-separated, to the open ones it lists), is reached through a proxy that counts every
/// request by its path, while the planning screen's own source, project list and boards run as the window runs them.
///
/// The counts the contract allows: one change stream, for the project shown; no read of a project not shown but the
/// list of projects and its no-board work; no paging of a board; the list of projects at most once per list period
/// and once at the start; a person's reload only of the project shown.
void main() {
  final address = Platform.environment['PORELO_PLANNER_ADDRESS'] ?? '';
  // The block's period between two reads of the list of projects (the screen's LocalPlanner.listPeriod).
  const listPeriod = Duration(seconds: 20);
  final watch = Duration(seconds: int.tryParse(Platform.environment['PORELO_PLANNER_WATCH_SECONDS'] ?? '') ?? 65);
  final more = [
    for (final name in (Platform.environment['PORELO_PLANNER_MORE_PROJECTS'] ?? '').split(','))
      if (name.trim().isNotEmpty) name.trim(),
  ];

  test(
    'the window follows and reads only the project it shows, within the counts the contract allows',
    () async {
      final proxy = await CountingProxy.start(address);
      addTearDown(proxy.close);
      final connection = PlannerConnection(proxy.open, label: 'live');
      final tracker = HttpTrackerSource(connection);
      final planner = HttpPlannerSource(connection);
      final list = PlannerProjectList(period: () => listPeriod, polls: true);
      addTearDown(list.dispose);
      final began = DateTime.now();
      list.use(connection.listProjects);
      await _until(() => list.value != null, 'the planner listed no projects');
      // The projects planned here and read, and any the environment adds for a planner that lists fewer than two.
      List<String> open() => [
        for (final entry in list.value ?? const <PlanningProjectEntry>[])
          if (entry.state == PlanningProjectState.open) entry.name,
        ...more,
      ];
      final names = open().toSet().toList();
      expect(names.length, greaterThanOrEqualTo(2), reason: 'the guard needs a project shown and one not shown');

      final client = MockPlanningClient(
        () => [
          PlanningProvider(
            name: 'live',
            connected: true,
            projects: open().toSet().toList(),
            // The list's counts, as the screen's LocalPlanner gives them: a project not shown is counted from them.
            projectEntries: list.value ?? const [],
            tracker: tracker,
            planner: planner,
          ),
        ],
        changes: list,
        currentProvider: () => 'live',
      );
      final boards = MachineBoards(client);
      addTearDown(boards.dispose);
      final first = names.first;
      boards.select(first);
      await _until(() => boards.selected?.live == true, 'the board of $first never came');
      await Future<void>.delayed(watch);
      _holds(proxy, shownOver: {first: 1}, names: names, since: began, period: listPeriod);

      // Another project shown: its stream opens and the first one's closes.
      final second = names[1];
      boards.select(second);
      await _until(() => boards.selected?.project == second && boards.selected?.live == true, 'no board of $second');
      await Future<void>.delayed(const Duration(seconds: 5));
      expect(proxy.openStreams, {second: 1}, reason: 'only the project shown has a change stream open');
      _holds(proxy, shownOver: {first: 1, second: 1}, names: names, since: began, period: listPeriod);

      // A person's reload reads the project shown anew, and no other.
      await boards.selected!.reloadPlanning();
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(proxy.asked('POST', RegExp(r'^/projects/([^/]+)/refresh$')), {second: 1});
    },
    skip: address.isEmpty ? 'PORELO_PLANNER_ADDRESS names no planner to count against' : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

/// Checks every count so far: [shownOver] gives, for each project shown at some time, how many change streams it may
/// have opened.
void _holds(
  CountingProxy proxy, {
  required Map<String, int> shownOver,
  required List<String> names,
  required DateTime since,
  required Duration period,
}) {
  final shown = shownOver.keys.toSet();
  expect(proxy.asked('GET', RegExp(r'^/projects/([^/]+)/events$')), shownOver, reason: 'change streams per project');
  for (final request in proxy.requests) {
    final project = RegExp(r'^/projects/([^/?]+)').firstMatch(request.path)?.group(1);
    if (project == null) continue;
    final path = request.path.split('?').first;
    final allowed = shown.contains(Uri.decodeComponent(project))
        // A project shown is read from its stream alone, with its held saves when the stream says they changed, and
        // read anew by a person's reload; nothing of it is read whole beside the stream but the work of one issue,
        // whose findings a reading to decide on shows. Its no-board work may have been read before it was shown,
        // counted below.
        ? request.method == 'GET' &&
                  RegExp(r'^/projects/[^/]+/(events|saves|work|issues/[^/]+/work)$').hasMatch(path) ||
              request.method == 'POST' && RegExp(r'^/projects/[^/]+/refresh$').hasMatch(path)
        // A project never shown is asked for its no-board work at most, and nothing else.
        : request.method == 'GET' && RegExp(r'^/projects/[^/]+/work$').hasMatch(path);
    expect(allowed, isTrue, reason: 'the window asked ${request.method} ${request.path}');
  }
  // The board stands still while the test watches, so a stopped reading's findings are read once each time it is shown.
  final findings = <(String, String), int>{};
  for (final request in proxy.requests) {
    final read = RegExp(r'^/projects/([^/]+)/issues/([^/]+)/work(\?|$)').firstMatch(request.path);
    if (read == null) continue;
    findings.update((Uri.decodeComponent(read[1]!), read[2]!), (times) => times + 1, ifAbsent: () => 1);
  }
  for (final MapEntry(key: (project, issue), value: times) in findings.entries) {
    expect(times, lessThanOrEqualTo(shownOver[project] ?? 0), reason: 'the work of $issue is read once per showing');
  }
  expect(proxy.asked('GET', RegExp(r'^/projects/([^/]+)/stories(\?|$)')), isEmpty, reason: 'the board is never paged');
  final lists = proxy.requests.where((each) => each.method == 'GET' && each.path == '/projects').length;
  final most = DateTime.now().difference(since).inMilliseconds ~/ period.inMilliseconds + 1;
  expect(lists, lessThanOrEqualTo(most), reason: 'the list of projects at most once per period');
  // No count changes while the test watches, so no project's no-board work is read more than once.
  for (final name in names) {
    expect(
      proxy.requests.where((each) => each.path.startsWith('/projects/${Uri.encodeComponent(name)}/work')).length,
      lessThanOrEqualTo(1),
      reason: 'the work of $name, whose count did not change, is read once at most',
    );
  }
}

/// Waits until [done] holds, at most 30 seconds, and fails with [why] past them.
Future<void> _until(bool Function() done, String why) async {
  final end = DateTime.now().add(const Duration(seconds: 30));
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail(why);
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}
