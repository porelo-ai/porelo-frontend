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
import './step/the_forge_holds_the_work_of_the_builder_agent.dart';
import './step/the_window_posts_the_end_of_the_builder_task.dart';
import './step/each_issue_is_in_reading_for_a_reader.dart';
import './step/the_window_starts_the_offered_reader_task_and_it_ends.dart';
import './step/the_planner_shows_the_readings_blocking_findings_and_needs_you_lists_the_issue.dart';
import './step/i_choose_rework_for_the_stopped_reading.dart';
import './step/the_window_starts_the_offered_rework_task_and_it_ends.dart';
import './step/the_planner_shows_the_findings_worked_off.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('''A reading's findings land where the next step finds them''', () {
    testWidgets('''a reading's findings stop it and are worked off by a rework''', (tester) async {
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
      await theForgeHoldsTheWorkOfTheBuilderAgent(tester);
      await theWindowPostsTheEndOfTheBuilderTask(tester);
      await eachIssueIsInReadingForAReader(tester);
      await theWindowStartsTheOfferedReaderTaskAndItEnds(tester);
      await thePlannerShowsTheReadingsBlockingFindingsAndNeedsYouListsTheIssue(tester);
      await iChooseReworkForTheStoppedReading(tester);
      await theWindowStartsTheOfferedReworkTaskAndItEnds(tester);
      await thePlannerShowsTheFindingsWorkedOff(tester);
    });
  });
}
