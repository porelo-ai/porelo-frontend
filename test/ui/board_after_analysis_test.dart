import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/src/board/ui/board_pages.dart';
import 'package:porelo_planning/src/plans/analysis_entry.dart';
import 'package:porelo_planning/src/plans/analysis_source.dart';
import 'package:porelo_planning/src/plans/open_analyses.dart';

import '../features/step/a_backend_with_planning.dart';
import '../features/step/i_open_the_planning_board.dart';
import '../features/step/the_app_is_running.dart';
import '../features/support/world.dart';

/// A planner's analyses, of which none is open yet.
class _Analyses implements AnalysisSource {
  @override
  final open = OpenAnalyses();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  BoardPages pages(WidgetTester tester) => tester.widget<BoardPages>(find.byType(BoardPages));

  // Harm: the board is gone once an analysis starts, and the person takes the running planner for lost.
  testWidgets('an analysis opens at its own board where the menu opened the board without a project', (tester) async {
    await aBackendWithPlanning(tester);
    await theAppIsRunning(tester);
    await iOpenThePlanningBoard(tester);
    final boards = pages(tester).boards;
    final board = boards.selected!;
    expect(pages(tester).place.project, isNull, reason: 'the menu names no project');
    final entry = AnalysisEntry(
      board,
      _Analyses(),
      host: pages(tester).host,
      keys: null,
      provider: boards.machineOf(board),
    );
    addTearDown(entry.dispose);

    entry.open('a-1');
    await World.settle(tester);

    final place = pages(tester).place;
    expect(place.analysis, 'a-1');
    expect(boards.at(place.source, place.project), same(board), reason: 'the page finds the board of the analysis');
    expect(find.textContaining('no longer available'), findsNothing);
  });
}
