// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import './step/a_backend_with_planning.dart';
import './step/the_planning_story_was_closed_in.dart';
import './step/the_app_is_running.dart';
import './step/i_open_the_planning_board.dart';
import './step/i_search_planning_for.dart';
import './step/i_unfold_closed_planning_states.dart';
import './step/i_drag_planning_story_to.dart';
import './step/the_planning_save_sent_the_digest_its_preview_answered.dart';
import './step/no_planning_move_warning_is_shown.dart';
import './step/planning_story_is_not_being_saved.dart';
import './step/the_planning_story_is_in.dart';
import './step/planning_warns_that_carries_issues_along.dart';
import './step/no_planning_move_was_saved.dart';
import './step/i_confirm_the_planning_move.dart';
import './step/i_expand_planning_story_issues.dart';
import './step/planning_issues_of_are_in.dart';
import './step/i_cancel_the_planning_move.dart';
import './step/the_planning_move_reply_is_held.dart';
import './step/planning_story_is_being_saved.dart';
import './step/the_planning_move_reply_arrives.dart';
import './step/no_planning_move_error_is_shown.dart';
import './step/the_planning_save_is_partly_saved_with_story_saved_in.dart';
import './step/the_planning_move_error_says.dart';
import './step/planning_story_changes_on_the_machine.dart';
import './step/the_planning_save_meets_a_changed_planning_showing_story_in.dart';
import './step/the_planning_move_notice_says.dart';
import './step/the_planning_machine_refuses_moves_with.dart';
import './step/i_reload_planning_moves.dart';
import './step/the_planning_save_refuses_for_story_with.dart';
import './step/the_planning_machine_refuses_story_with.dart';
import './step/the_planning_move_error_no_longer_says.dart';
import './step/i_fold_the_planning_phase.dart';
import './step/the_planning_save_waits_for_the_tracker_for_an_hour.dart';
import './step/the_planning_move_notice_names_the_local_time_the_tracker_waits_until.dart';
import './step/the_planning_move_was_sent_once.dart';
import './step/ten_minutes_pass_while_the_planner_waits_for_the_tracker.dart';
import './step/the_planning_save_is_busy_with.dart';
import './step/planning_start_was_requested_for_in.dart';
import './step/planning_warns_that_carries_issues_along_whose_files_are_deleted.dart';
import './step/i_hold_planning_story_over.dart';
import './step/the_planning_drop_hint_names.dart';
import './step/i_drop_the_planning_story.dart';
import './step/the_planning_box_of_takes_the_held_story.dart';
import './step/i_hold_planning_story_over_the_heading_of.dart';
import './step/no_planning_drop_hint_names.dart';
import './step/no_planning_start_is_requested.dart';
import './step/i_try_to_leave_planning_moves.dart';
import './step/planning_asks_to_wait_for_the_save.dart';
import './step/i_keep_editing_planning_moves.dart';
import './step/the_planning_page_is_shown.dart';
import './step/the_work_page_is_shown.dart';
import './step/i_ask_to_close_it.dart';
import './step/the_planning_window_close_is_canceled.dart';
import './step/the_window_asks_whether_to_close_anyway.dart';
import './step/i_stay_in_the_window.dart';
import './step/the_planning_save_times_out.dart';
import './step/planning_asks_before_leaving.dart';
import './step/i_leave_planning_anyway.dart';
import './step/i_open_story_work_for.dart';
import './step/i_choose_story_work.dart';
import './step/planning_warns_that_moving_stops_its_running_work.dart';
import './step/nothing_was_stopped_on_this_machine.dart';
import './step/story_work_is_prepared_with.dart';
import './step/planning_does_not_warn_that_moving_stops_work.dart';
import './step/the_tasks_the_planning_save_stopped_were_stopped_on_this_machine.dart';

void main() {
  group('''Planning moves are saved at once''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithPlanning(tester);
      await thePlanningStoryWasClosedIn(tester, 'ST293', 'Finished');
      await theAppIsRunning(tester);
      await iOpenThePlanningBoard(tester);
      await iSearchPlanningFor(tester, 'ST29');
      await iUnfoldClosedPlanningStates(tester);
    }

    testWidgets('''A drop is previewed and saved at once''', (tester) async {
      await bddSetUp(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningSaveSentTheDigestItsPreviewAnswered(tester);
      await noPlanningMoveWarningIsShown(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
    });
    testWidgets('''A move that carries issues along asks first and takes the daemon confirmation''', (tester) async {
      await bddSetUp(tester);
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await planningWarnsThatCarriesIssuesAlong(tester, 'ST291');
      await noPlanningMoveWasSaved(tester);
      await iConfirmThePlanningMove(tester);
      await noPlanningMoveWarningIsShown(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST291');
      await thePlanningStoryIsIn(tester, 'ST291', 'Rejected');
      await iExpandPlanningStoryIssues(tester, 'ST291');
      await planningIssuesOfAreIn(
        tester,
        'B540 B541 B542 B543 B544 B545 B546 B547 B548 B549 B550 B551 B552 HO156 HO157 B540.1',
        'ST291',
        'Rejected',
      );
    });
    testWidgets('''A canceled warning sends nothing''', (tester) async {
      await bddSetUp(tester);
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await iCancelThePlanningMove(tester);
      await noPlanningMoveWarningIsShown(tester);
      await noPlanningMoveWasSaved(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST291');
      await thePlanningStoryIsIn(tester, 'ST291', 'Backlog');
    });
    testWidgets('''A move shows as saving until the planner answers''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMoveReplyIsHeld(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await planningStoryIsBeingSaved(tester, 'ST293');
      await thePlanningMoveReplyArrives(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
    });
    testWidgets('''A saved move takes the planner's new revision for the next move''', (tester) async {
      await bddSetUp(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iDragPlanningStoryTo(tester, 'ST293', 'Accepted');
      await noPlanningMoveErrorIsShown(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'Accepted');
    });
    testWidgets('''A partly saved move says so in the planner's words and reads the board again''', (tester) async {
      await bddSetUp(tester);
      await thePlanningSaveIsPartlySavedWithStorySavedIn(tester, 'ST293', 'New');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveErrorSays(
        tester,
        'The repository refused the push. Pushed: porelo. Not pushed: porelo-host. Moved: B540 to New, B541.',
      );
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
    });
    testWidgets('''A story changed elsewhere moves nothing and the next move clears its feedback''', (tester) async {
      await bddSetUp(tester);
      await planningStoryChangesOnTheMachine(tester, 'ST293');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveErrorSays(
        tester,
        'Planning changed while ST293 was moved; nothing was moved. Move it again.',
      );
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await noPlanningMoveErrorIsShown(tester);
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
    });
    testWidgets('''A save that meets planning already showing the target state counts as done''', (tester) async {
      await bddSetUp(tester);
      await thePlanningSaveMeetsAChangedPlanningShowingStoryIn(tester, 'ST293', 'New');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveNoticeSays(tester, 'Planning already shows ST293 in New.');
      await noPlanningMoveErrorIsShown(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
    });
    testWidgets('''An unnamed refusal leaves the card where it stands with the daemon words''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMachineRefusesMovesWith(tester, 'The board cannot be written');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveErrorSays(tester, 'The board cannot be written');
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
      await iReloadPlanningMoves(tester);
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
    });
    testWidgets('''A refusal naming the story shows its words''', (tester) async {
      await bddSetUp(tester);
      await thePlanningSaveRefusesForStoryWith(tester, 'NoSuchStory', 'ST293', 'The story is unknown');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveErrorSays(tester, 'The story is unknown');
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
    });
    testWidgets('''A refusal of one story leaves the next move free''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMachineRefusesStoryWith(tester, 'ST291', 'Work is still running');
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await iConfirmThePlanningMove(tester);
      await thePlanningMoveErrorSays(tester, 'Work is still running');
      await thePlanningStoryIsIn(tester, 'ST291', 'Backlog');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await noPlanningMoveErrorIsShown(tester);
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
      await thePlanningStoryIsIn(tester, 'ST291', 'Backlog');
    });
    testWidgets('''A new move clears the previous problem before showing its new refusal''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMachineRefusesStoryWith(tester, 'ST293', 'Work is still running');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveErrorSays(tester, 'Work is still running');
      await thePlanningSaveRefusesForStoryWith(tester, 'AnotherRefusal', 'ST293', 'This story cannot move');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveErrorSays(tester, 'This story cannot move');
      await thePlanningMoveErrorNoLongerSays(tester, 'Work is still running');
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
    });
    testWidgets('''A refusal stays readable when its card is folded''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMachineRefusesMovesWith(tester, 'Work is still running');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iFoldThePlanningPhase(tester, 'Done');
      await thePlanningMoveErrorSays(tester, 'Work is still running');
    });
    testWidgets('''A save that waits for the tracker says until when and is sent once''', (tester) async {
      await bddSetUp(tester);
      await thePlanningSaveWaitsForTheTrackerForAnHour(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveNoticeSays(tester, 'the planner moves ST293 itself after');
      await thePlanningMoveNoticeNamesTheLocalTimeTheTrackerWaitsUntil(tester);
      await noPlanningMoveErrorIsShown(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
      await thePlanningMoveWasSentOnce(tester);
      await tenMinutesPassWhileThePlannerWaitsForTheTracker(tester);
      await thePlanningMoveWasSentOnce(tester);
      await noPlanningMoveErrorIsShown(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
      await thePlanningMoveNoticeSays(tester, 'the planner moves ST293 itself after');
    });
    testWidgets('''A busy planner without a time keeps its words''', (tester) async {
      await bddSetUp(tester);
      await thePlanningSaveIsBusyWith(tester, 'Another save holds the project');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveErrorSays(tester, 'Another save holds the project');
      await thePlanningMoveErrorNoLongerSays(tester, 'tracker');
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
    });
    testWidgets('''A working state requests a start and moves nothing''', (tester) async {
      await bddSetUp(tester);
      await iDragPlanningStoryTo(tester, 'ST291', 'Implementing');
      await planningStartWasRequestedForIn(tester, 'ST291', 'Implementing');
      await noPlanningMoveErrorIsShown(tester);
      await noPlanningMoveWasSaved(tester);
      await thePlanningStoryIsIn(tester, 'ST291', 'Backlog');
    });
    testWidgets('''A closed destination accepts a drop''', (tester) async {
      await bddSetUp(tester);
      await iSearchPlanningFor(tester, 'ST6');
      await iFoldThePlanningPhase(tester, 'Build');
      await iDragPlanningStoryTo(tester, 'ST6', 'Finished');
      await iConfirmThePlanningMove(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST6');
      await thePlanningStoryIsIn(tester, 'ST6', 'Finished');
    });
    testWidgets('''A story finished takes its issues in Review along, said with their files deleted''', (tester) async {
      await bddSetUp(tester);
      await iSearchPlanningFor(tester, 'ST10');
      await iDragPlanningStoryTo(tester, 'ST10', 'Finished');
      await planningWarnsThatCarriesIssuesAlongWhoseFilesAreDeleted(tester, 'ST10');
      await iConfirmThePlanningMove(tester);
      await noPlanningMoveWarningIsShown(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST10');
      await thePlanningStoryIsIn(tester, 'ST10', 'Finished');
      await iExpandPlanningStoryIssues(tester, 'ST10');
      await planningIssuesOfAreIn(tester, 'HO12 BT24 BT25', 'ST10', 'Finished');
    });
    testWidgets('''Hover names the destination''', (tester) async {
      await bddSetUp(tester);
      await iHoldPlanningStoryOver(tester, 'ST291', 'Implementing');
      await thePlanningDropHintNames(tester, 'Implementing');
      await iDropThePlanningStory(tester);
      await planningStartWasRequestedForIn(tester, 'ST291', 'Implementing');
    });
    testWidgets('''A waiting state takes an open story on its box''', (tester) async {
      await bddSetUp(tester);
      await iSearchPlanningFor(tester, 'ST15');
      await iHoldPlanningStoryOver(tester, 'ST15', 'Backlog');
      await thePlanningBoxOfTakesTheHeldStory(tester, 'Backlog');
      await iDropThePlanningStory(tester);
      await planningWarnsThatCarriesIssuesAlong(tester, 'ST15');
      await iConfirmThePlanningMove(tester);
      await noPlanningMoveErrorIsShown(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST15');
      await thePlanningStoryIsIn(tester, 'ST15', 'Backlog');
    });
    testWidgets('''A waiting state's heading takes no drop''', (tester) async {
      await bddSetUp(tester);
      await iSearchPlanningFor(tester, 'ST15');
      await iHoldPlanningStoryOverTheHeadingOf(tester, 'ST15', 'Backlog');
      await noPlanningDropHintNames(tester, 'Backlog');
      await iDropThePlanningStory(tester);
      await noPlanningMoveWasSaved(tester);
      await noPlanningStartIsRequested(tester);
      await thePlanningStoryIsIn(tester, 'ST15', 'Estimated');
    });
    testWidgets('''A working card does not offer its own state as a destination''', (tester) async {
      await bddSetUp(tester);
      await iSearchPlanningFor(tester, 'ST27');
      await iHoldPlanningStoryOver(tester, 'ST27', 'Implementing');
      await noPlanningDropHintNames(tester, 'Implementing');
      await iDropThePlanningStory(tester);
      await noPlanningStartIsRequested(tester);
      await noPlanningMoveWasSaved(tester);
      await thePlanningStoryIsIn(tester, 'ST27', 'Implementing');
    });
    testWidgets('''Leaving Planning while a move is saved waits for the planner''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMoveReplyIsHeld(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iTryToLeavePlanningMoves(tester);
      await planningAsksToWaitForTheSave(tester);
      await iKeepEditingPlanningMoves(tester);
      await thePlanningPageIsShown(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
      await thePlanningMoveReplyArrives(tester);
      await iTryToLeavePlanningMoves(tester);
      await theWorkPageIsShown(tester);
    });
    testWidgets('''Closing the window while a move is saved asks first and can be canceled''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMoveReplyIsHeld(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iAskToCloseIt(tester);
      await planningAsksToWaitForTheSave(tester);
      await iKeepEditingPlanningMoves(tester);
      await thePlanningWindowCloseIsCanceled(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
    });
    testWidgets('''Window close over a planning question asks whether to close anyway''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMoveReplyIsHeld(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iTryToLeavePlanningMoves(tester);
      await iAskToCloseIt(tester);
      await theWindowAsksWhetherToCloseAnyway(tester);
      await iStayInTheWindow(tester);
      await planningAsksToWaitForTheSave(tester);
      await iKeepEditingPlanningMoves(tester);
      await thePlanningPageIsShown(tester);
    });
    testWidgets('''A move the planner answers late can be left and is still awaited on the return''', (tester) async {
      await bddSetUp(tester);
      await thePlanningSaveTimesOut(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveNoticeSays(tester, 'Still saving.');
      await iTryToLeavePlanningMoves(tester);
      await planningAsksBeforeLeaving(tester);
      await iLeavePlanningAnyway(tester);
      await theWorkPageIsShown(tester);
      await iOpenThePlanningBoard(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
    });
    testWidgets('''A move over running work warns first and Cancel stops nothing''', (tester) async {
      await bddSetUp(tester);
      await iOpenStoryWorkFor(tester, 'ST291');
      await iChooseStoryWork(tester, 'start');
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await planningWarnsThatMovingStopsItsRunningWork(tester, 'ST291');
      await planningWarnsThatCarriesIssuesAlong(tester, 'ST291');
      await iCancelThePlanningMove(tester);
      await noPlanningMoveWarningIsShown(tester);
      await noPlanningMoveWasSaved(tester);
      await nothingWasStoppedOnThisMachine(tester);
      await thePlanningStoryIsIn(tester, 'ST291', 'Backlog');
    });
    testWidgets('''A move after the started tasks ended warns of no start still handed on''', (tester) async {
      await bddSetUp(tester);
      await iOpenStoryWorkFor(tester, 'ST291');
      await iChooseStoryWork(tester, 'start');
      await storyWorkIsPreparedWith(tester, 'every started task ended');
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await planningDoesNotWarnThatMovingStopsWork(tester, 'ST291');
      await planningWarnsThatCarriesIssuesAlong(tester, 'ST291');
    });
    testWidgets('''A confirmed move over running work ends exactly the tasks the planner stopped''', (tester) async {
      await bddSetUp(tester);
      await iOpenStoryWorkFor(tester, 'ST291');
      await iChooseStoryWork(tester, 'start');
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await planningWarnsThatMovingStopsItsRunningWork(tester, 'ST291');
      await iConfirmThePlanningMove(tester);
      await noPlanningMoveErrorIsShown(tester);
      await theTasksThePlanningSaveStoppedWereStoppedOnThisMachine(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST291');
    });
  });
}
