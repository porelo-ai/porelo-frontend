import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/step/a_backend_with_planning.dart';
import '../features/step/i_drag_planning_story_to.dart';
import '../features/step/i_open_the_assistants_terminal_from_the_board.dart';
import '../features/step/i_open_the_planning_board.dart';
import '../features/step/i_start_the_assistant_with_the_agent.dart';
import '../features/step/the_app_is_running.dart';
import '../features/step/the_session_of_the_assistant_is_on_screen.dart';
import '../features/step/the_terminal_session_of_has_ended.dart';
import '../features/step/the_work_rules_offer_the_agents_and.dart';
import '../features/support/planning.dart';
import '../features/support/world.dart';

const _story = 'ST21'; // not-a-citation

/// The board with the one story, new and without issues, and a state for its pre-analysis.
Future<void> _boardOfOneBareStory(WidgetTester tester) async {
  final board = World.planning.board('checkout');
  planningMaps(
    board,
    'states',
  ).insert(1, {'name': 'In Pre-Analysis', 'kind': 'WORKING', 'measured': false, 'preAnalysis': true});
  planningMaps(board, 'phases').first['states'] = ['New', 'In Pre-Analysis', 'Accepted'];
  board['stories'] = [
    for (final story in planningMaps(board, 'stories'))
      if (story['id'] == _story) {...story, 'state': 'New', 'issues': <Object>[]},
  ];
  await pushPlanning(tester, board);
}

void main() {
  // Harm: the person cannot come back to a story's pre-analysis, or starts a new session by looking at an ended one.
  testWidgets('the card of a story in pre-analysis leads back into the terminal of its assistant and starts none', (
    tester,
  ) async {
    await aBackendWithPlanning(tester);
    await theAppIsRunning(tester);
    await iOpenThePlanningBoard(tester);
    await theWorkRulesOfferTheAgentsAnd(tester, 'an-agent', 'other-agent');
    await _boardOfOneBareStory(tester);

    await iDragPlanningStoryTo(tester, _story, 'Accepted');
    // Its words stand there already.
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);
    await iStartTheAssistantWithTheAgent(tester, 'other-agent');
    final story = planningMaps(World.planning.board('checkout'), 'stories').single;
    expect(story['state'], 'In Pre-Analysis');
    await iOpenTheAssistantsTerminalFromTheBoard(tester);
    await theSessionOfTheAssistantIsOnScreen(tester);

    Future<void> back() async {
      await iOpenThePlanningBoard(tester);
      final line = find.byKey(const Key('planning-pre-analysis-terminal $_story'));
      await tester.ensureVisible(line);
      await tester.tap(line);
      await World.settle(tester);
    }

    await back();
    await theSessionOfTheAssistantIsOnScreen(tester);
    expect(World.terminals.where((each) => !each.closed), hasLength(1), reason: 'the one before was left');

    final opened = World.terminals.length;
    await theTerminalSessionOfHasEnded(tester, World.planning.assistantContainer!);
    await back();
    expect(World.terminals, hasLength(opened), reason: 'nobody asked for a new session');
  });
}
