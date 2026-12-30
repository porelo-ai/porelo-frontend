// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@Tags(['linux'])
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_planning.dart';
import './step/the_app_is_running.dart';
import './step/i_open_the_planning_board.dart';
import './step/i_offer_the_idea_for_discussion.dart';
import './step/the_discussions_start_says.dart';
import './step/i_start_the_discussion_with_the_agent.dart';
import './step/the_planner_was_asked_to_discuss_the_idea_with_the_agent.dart';
import './step/the_window_asked_its_machine_to_start_no_ordered_task.dart';
import './step/i_turn_the_discussions_start_away.dart';
import './step/no_discussion_is_started.dart';
import './step/the_windows_log_is_kept.dart';
import './step/the_windows_log_says_nothing_of.dart';
import './step/no_notice_says_a_start_was_refused.dart';
import './step/the_planners_discussion_start_is_refused_as_saying.dart';
import './step/the_planning_board_says_once.dart';
import './step/the_session_is_not_on_screen.dart';
import './step/the_planner_holds_the_discussions_start_because.dart';

void main() {
  group('''Discuss an idea with an agent from the planning board''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithPlanning(tester);
      await theAppIsRunning(tester);
      await iOpenThePlanningBoard(tester);
    }

    testWidgets('''The person picks the agent and the discussion reads every repository, read only''', (tester) async {
      await bddSetUp(tester);
      await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
      await theDiscussionsStartSays(tester, 'every repository of the project, read only');
      await iStartTheDiscussionWithTheAgent(tester, 'other-agent');
      await thePlannerWasAskedToDiscussTheIdeaWithTheAgent(tester, 'other-agent');
      await theWindowAskedItsMachineToStartNoOrderedTask(tester);
    });
    testWidgets('''Turning the discussion's Start away starts nothing''', (tester) async {
      await bddSetUp(tester);
      await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
      await iTurnTheDiscussionsStartAway(tester);
      await noDiscussionIsStarted(tester);
    });
    testWidgets('''A discussion Start turned away is neither logged as refused nor noticed''', (tester) async {
      await bddSetUp(tester);
      await theWindowsLogIsKept(tester);
      await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
      await iTurnTheDiscussionsStartAway(tester);
      await theWindowsLogSaysNothingOf(tester, 'was refused');
      await noNoticeSaysAStartWasRefused(tester);
    });
    testWidgets(
      '''A discussion Porelo refuses to start is said on the board in the planner's words and opens no session''',
      (tester) async {
        await bddSetUp(tester);
        await thePlannersDiscussionStartIsRefusedAsSaying(
          tester,
          'NoCertifiedKey',
          'Porelo has no certified key left for this start.',
        );
        await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
        await iStartTheDiscussionWithTheAgent(tester, 'other-agent');
        await thePlanningBoardSaysOnce(tester, 'Porelo has no certified key left for this start.');
        await theSessionIsNotOnScreen(tester);
      },
    );
    testWidgets(
      '''A discussion held for a locked vault is said on the board with what lifts the hold, and opens no session''',
      (tester) async {
        await bddSetUp(tester);
        await thePlannerHoldsTheDiscussionsStartBecause(tester, 'the Porelo-Vault is locked');
        await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
        await iStartTheDiscussionWithTheAgent(tester, 'other-agent');
        await thePlanningBoardSaysOnce(tester, 'the Porelo-Vault is locked. Unlock it in Porelo.');
        await theSessionIsNotOnScreen(tester);
      },
    );
    testWidgets('''A discussion held while Porelo holds the starts is said on the board, and opens no session''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await thePlannerHoldsTheDiscussionsStartBecause(tester, 'Porelo holds the starts');
      await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
      await iStartTheDiscussionWithTheAgent(tester, 'other-agent');
      await thePlanningBoardSaysOnce(tester, 'Porelo holds the starts on this machine. Lift the hold in Porelo.');
      await theSessionIsNotOnScreen(tester);
    });
    testWidgets(
      '''A discussion that waits for a function this machine lacks is said on the board, and opens no session''',
      (tester) async {
        await bddSetUp(tester);
        await thePlannerHoldsTheDiscussionsStartBecause(tester, 'this machine offers no gate');
        await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
        await iStartTheDiscussionWithTheAgent(tester, 'other-agent');
        await thePlanningBoardSaysOnce(tester, "this machine's Porelo does not offer Gate.");
        await theSessionIsNotOnScreen(tester);
      },
    );
  });
}
