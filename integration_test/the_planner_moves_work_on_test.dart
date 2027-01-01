// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:integration_test/integration_test.dart';

import './step/the_interface_is_running.dart';
import './step/i_open_the_planning_of_the_walk_project.dart';
import './step/the_planner_of_the_run_answers_for_the_project.dart';
import './step/i_have_the_assistant_of_the_board_make_a_story_without_issues.dart';
import './step/the_planner_holds_the_story_without_issues_in_idea.dart';
import './step/i_drop_the_story_on_accept_and_start_its_assistant_in_the_dialog.dart';
import './step/the_story_stands_in_preanalysis_and_its_card_leads_into_the_terminal.dart';
import './step/i_agree_to_the_first_issues_of_the_story_in_that_terminal.dart';
import './step/the_story_stands_in_accepted_with_its_issues.dart';
import './step/i_move_each_accepted_issue_of_the_story_to_backlog_one_state_at_a_time.dart';
import './step/each_issue_stands_in_backlog_on_the_board.dart';
import './step/i_ask_for_the_work_of_the_story_to_implementing_with_the_walk_agent.dart';
import './step/the_proposal_moved_nothing.dart';
import './step/i_order_the_work_and_start_its_builder_task.dart';
import './step/the_builder_task_runs_and_the_story_stands_in_implementing.dart';
import './step/the_builder_agent_works_until_its_task_ends.dart';
import './step/i_forward_the_work_of_each_builder_upstream_at_the_gate.dart';
import './step/the_forge_holds_the_work_of_the_builder_agent.dart';
import './step/the_window_posts_the_end_of_the_builder_task.dart';
import './step/reading_is_set_and_its_reader_runs_with_no_dialog_shown.dart';
import './step/the_readers_end.dart';
import './step/the_first_issue_stands_in_review.dart';
import './step/the_seconds_reading_stops_on_its_blocking_findings_and_needs_you_lists_it.dart';
import './step/i_choose_rework_on_its_needsyou_entry.dart';
import './step/the_window_runs_the_rework_and_it_ends.dart';
import './step/a_task_fails_on_a_key_its_provider_refuses.dart';
import './step/the_failed_tasks_card_stays_with_a_warning_and_a_needsyou_entry_to_its_result.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('''The planner moves work on from state to state by itself''', () {
    testWidgets('''work ends, is read and moves on by itself, and a stopped reading is reworked on a choice''', (
      tester,
    ) async {
      await theInterfaceIsRunning(tester);
      await iOpenThePlanningOfTheWalkProject(tester);
      await thePlannerOfTheRunAnswersForTheProject(tester);
      await iHaveTheAssistantOfTheBoardMakeAStoryWithoutIssues(tester);
      await thePlannerHoldsTheStoryWithoutIssuesInIdea(tester);
      await iDropTheStoryOnAcceptAndStartItsAssistantInTheDialog(tester);
      await theStoryStandsInPreanalysisAndItsCardLeadsIntoTheTerminal(tester);
      await iAgreeToTheFirstIssuesOfTheStoryInThatTerminal(tester);
      await theStoryStandsInAcceptedWithItsIssues(tester);
      await iMoveEachAcceptedIssueOfTheStoryToBacklogOneStateAtATime(tester);
      await eachIssueStandsInBacklogOnTheBoard(tester);
      await iAskForTheWorkOfTheStoryToImplementingWithTheWalkAgent(tester);
      await theProposalMovedNothing(tester);
      await iOrderTheWorkAndStartItsBuilderTask(tester);
      await theBuilderTaskRunsAndTheStoryStandsInImplementing(tester);
      await theBuilderAgentWorksUntilItsTaskEnds(tester);
      await iForwardTheWorkOfEachBuilderUpstreamAtTheGate(tester);
      await theForgeHoldsTheWorkOfTheBuilderAgent(tester);
      await theWindowPostsTheEndOfTheBuilderTask(tester);
      await readingIsSetAndItsReaderRunsWithNoDialogShown(tester);
      await theReadersEnd(tester);
      await theFirstIssueStandsInReview(tester);
      await theSecondsReadingStopsOnItsBlockingFindingsAndNeedsYouListsIt(tester);
      await iChooseReworkOnItsNeedsyouEntry(tester);
      await theWindowRunsTheReworkAndItEnds(tester);
      await aTaskFailsOnAKeyItsProviderRefuses(tester);
      await theFailedTasksCardStaysWithAWarningAndANeedsyouEntryToItsResult(tester);
    });
  });
}
