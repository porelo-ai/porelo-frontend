@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/wsl.dart';
import 'package:porelo_frontend/src/app/wsl_service.dart';
import 'package:porelo_planning/planning_fake.dart' show MockPlanningClient;
import 'package:porelo_planning/src/block/planner_project_list.dart';
import 'package:porelo_planning/src/board.dart';
import 'package:porelo_planning/src/plans.dart';

/// On Windows, against a running porelo-planner in the WSL distribution `PORELO_WSL_PLANNER` names: the planning
/// screen's own source reads the board of `PORELO_WSL_PROJECT` through the window's way there, a relay for each request.
void main() {
  final distribution = Platform.environment['PORELO_WSL_PLANNER'] ?? '';
  final project = Platform.environment['PORELO_WSL_PROJECT'] ?? '';
  final skip = distribution.isEmpty || project.isEmpty
      ? 'needs Windows and a planner in WSL: set PORELO_WSL_PLANNER and PORELO_WSL_PROJECT'
      : false;

  // Harm: the Board stays empty on Windows, or every look at it leaves a program behind in the distribution.
  test(
    'the board comes through relays, and none is left once the way ends',
    () async {
      final clock = Stopwatch()..start();
      final way = WslServiceWay(distribution);
      final connection = way.connection('here', const BlockService(socket: 'porelo-planner/planner.sock'));
      addTearDown(connection.end);
      await connection.refuseAbsent();
      final proven = clock.elapsedMilliseconds;
      var opened = 0;
      final source = PlannerConnection(() {
        opened++;
        return connection.open();
      }, label: 'live');
      addTearDown(source.close);
      final list = PlannerProjectList(period: () => const Duration(seconds: 20), polls: true);
      addTearDown(list.dispose);
      list.use(source.listProjects);
      await _until(() => list.value != null, 'the planner listed no projects');
      final listed = clock.elapsedMilliseconds;
      expect(list.value!.map((each) => each.name), contains(project));
      final client = MockPlanningClient(
        () => [
          PlanningProvider(
            name: 'live',
            connected: true,
            projects: [project],
            projectEntries: list.value ?? const [],
            tracker: HttpTrackerSource(source),
            planner: HttpPlannerSource(source),
          ),
        ],
        changes: list,
        currentProvider: () => 'live',
      );
      final boards = MachineBoards(client);
      addTearDown(boards.dispose);
      final asked = clock.elapsedMilliseconds;
      boards.select(project);
      await _until(() => boards.selected?.live == true, 'the board of $project never came');
      final shown = clock.elapsedMilliseconds;
      final first = opened;
      await Future<void>.delayed(const Duration(seconds: 45));
      expect(boards.selected?.live, isTrue, reason: 'the board stays live');
      // ignore: avoid_print
      print(
        'WSL proven after $proven ms, projects after $listed ms, board ${shown - asked} ms after it was chosen, '
        '$first relays until then, ${opened - first} in the 45 s after',
      );

      connection.end();
      await _none(distribution);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

/// Waits until no relay to the planner runs in [distribution].
Future<void> _none(String distribution) async {
  var left = '';
  await _until(
    () => left == '0',
    'relays still run in the distribution',
    ask: () async {
      final said = await Wsl().inside(distribution, const ['pgrep', '-c', '-f', 'daemon connect --socke[t]']);
      left = said.printed.trim();
    },
  );
}

/// Waits until [done] holds, at most 30 seconds, and fails with [why] past them; [ask] runs before each look.
Future<void> _until(bool Function() done, String why, {Future<void> Function()? ask}) async {
  final end = DateTime.now().add(const Duration(seconds: 30));
  while (true) {
    await ask?.call();
    if (done()) return;
    if (DateTime.now().isAfter(end)) fail(why);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
