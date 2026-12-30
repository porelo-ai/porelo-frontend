// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@Tags(['linux'])
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
import './step/planning_story_changes_on_the_machine.dart';
import './step/the_planning_move_error_says.dart';
import './step/the_window_opened_the_planner_stream_of_times.dart';
import './step/the_planner_queues_planning_moves.dart';
import './step/the_planner_writes_the_planning_save_of.dart';
import './step/i_go_to_what_needs_a_person.dart';
import './step/needs_you_shows_the_held_save_of_with.dart';
import './step/the_planning_machine_refuses_moves_with.dart';
import './step/i_reload_planning_moves.dart';
import './step/the_planning_save_refuses_for_story_with.dart';
import './step/the_planning_machine_refuses_story_with.dart';
import './step/the_planning_move_error_no_longer_says.dart';
import './step/i_fold_the_planning_phase.dart';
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
import './step/the_work_page_is_shown.dart';
import './step/the_planning_save_of_is_still_queued.dart';
import './step/i_close_the_interface.dart';
import './step/the_window_closed.dart';
import './step/the_planner_starts_the_planning_save_of.dart';
import './step/i_ask_to_close_it.dart';
import './step/planning_asks_to_wait_for_the_save.dart';
import './step/i_keep_editing_planning_moves.dart';
import './step/the_planning_window_close_is_canceled.dart';
import './step/the_window_asks_whether_to_close_anyway.dart';
import './step/i_close_the_window_anyway.dart';
import './step/the_planning_page_is_shown.dart';
import './step/i_try_to_open_the_plans.dart';
import './step/the_planning_block_shown_is.dart';
import './step/planning_moves_were_sent.dart';
import './step/no_planning_save_is_queued_yet.dart';
import './step/the_planner_holds_the_planning_save_of_with.dart';
import './step/the_held_save_of_offers.dart';
import './step/i_resend_the_held_save_of.dart';
import './step/the_planner_was_asked_to_the_held_save_of.dart';
import './step/needs_you_shows_no_held_save_of.dart';
import './step/i_drop_the_held_save_of.dart';
import './step/i_open_story_work_for.dart';
import './step/i_choose_story_work.dart';
import './step/planning_warns_that_moving_stops_its_running_work.dart';
import './step/nothing_was_stopped_on_this_machine.dart';
import './step/story_work_is_prepared_with.dart';
import './step/planning_does_not_warn_that_moving_stops_work.dart';
import './step/the_tasks_planning_showed_were_stopped_on_this_machine_before_the_move_was_saved.dart';
import './step/another_run_of_started_on_the_machine_unseen.dart';
import './step/planning_asks_again_about_the_work_moving_stops.dart';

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
    testWidgets('''A story changed elsewhere moves nothing and the next move clears its feedback''', (tester) async {
      await bddSetUp(tester);
      await planningStoryChangesOnTheMachine(tester, 'ST293');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlanningMoveErrorSays(
        tester,
        'Planning changed while ST293 was moved; nothing was moved. Move it again.',
      );
      await noPlanningMoveWasSaved(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
      await theWindowOpenedThePlannerStreamOfTimes(tester, 'checkout', 2);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await noPlanningMoveErrorIsShown(tester);
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
    });
    testWidgets('''A story changed elsewhere while its move waits in the planner is held with the planner reason''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await planningStoryChangesOnTheMachine(tester, 'ST293');
      await thePlannerWritesThePlanningSaveOf(tester, 'ST293');
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
      await iGoToWhatNeedsAPerson(tester);
      await needsYouShowsTheHeldSaveOfWith(tester, 'ST293', 'ST293 was changed elsewhere since it was read.');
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
    testWidgets('''Leaving Planning while a move is queued asks nothing and the return shows it being saved''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iTryToLeavePlanningMoves(tester);
      await theWorkPageIsShown(tester);
      await thePlanningSaveOfIsStillQueued(tester, 'ST293');
      await iOpenThePlanningBoard(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
      await thePlannerWritesThePlanningSaveOf(tester, 'ST293');
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
    });
    testWidgets('''Closing the window while a move is queued asks no planning question''', (tester) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iCloseTheInterface(tester);
      await theWindowClosed(tester);
      await thePlanningSaveOfIsStillQueued(tester, 'ST293');
    });
    testWidgets('''Closing the window while the planner writes a move asks no planning question''', (tester) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await thePlannerStartsThePlanningSaveOf(tester, 'ST293');
      await planningStoryIsBeingSaved(tester, 'ST293');
      await iCloseTheInterface(tester);
      await theWindowClosed(tester);
    });
    testWidgets(
      '''Closing the window while a move is on its way to the planner asks first and can be closed anyway''',
      (tester) async {
        await bddSetUp(tester);
        await thePlanningMoveReplyIsHeld(tester);
        await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
        await iAskToCloseIt(tester);
        await planningAsksToWaitForTheSave(tester);
        await iKeepEditingPlanningMoves(tester);
        await thePlanningWindowCloseIsCanceled(tester);
        await planningStoryIsBeingSaved(tester, 'ST293');
        await iTryToLeavePlanningMoves(tester);
        await iAskToCloseIt(tester);
        await theWindowAsksWhetherToCloseAnyway(tester);
        await iCloseTheWindowAnyway(tester);
        await theWindowClosed(tester);
      },
    );
    testWidgets('''A move still on its way to the planner holds leaving until the planner takes it''', (tester) async {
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
    testWidgets('''Leaving the board for the plans while a move is unsent asks first''', (tester) async {
      await bddSetUp(tester);
      await thePlanningMoveReplyIsHeld(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iTryToOpenThePlans(tester);
      await planningAsksToWaitForTheSave(tester);
      await iKeepEditingPlanningMoves(tester);
      await thePlanningBlockShownIs(tester, 'board');
      await planningStoryIsBeingSaved(tester, 'ST293');
      await thePlanningMoveReplyArrives(tester);
      await iTryToOpenThePlans(tester);
      await thePlanningBlockShownIs(tester, 'plans');
    });
    testWidgets('''Two moves are sent before the first is answered''', (tester) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await thePlanningMoveReplyIsHeld(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await iConfirmThePlanningMove(tester);
      await planningMovesWereSent(tester, 2);
      await noPlanningSaveIsQueuedYet(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
      await thePlanningMoveReplyArrives(tester);
      await planningMovesWereSent(tester, 2);
      await thePlanningSaveOfIsStillQueued(tester, 'ST293');
      await noPlanningMoveErrorIsShown(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
      await planningStoryIsBeingSaved(tester, 'ST291');
      await thePlannerWritesThePlanningSaveOf(tester, 'ST293');
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
      await planningStoryIsBeingSaved(tester, 'ST291');
    });
    testWidgets('''A move of the same story behind its own first move is not refused by it''', (tester) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iDragPlanningStoryTo(tester, 'ST293', 'Accepted');
      await planningMovesWereSent(tester, 2);
      await noPlanningMoveErrorIsShown(tester);
      await thePlannerWritesThePlanningSaveOf(tester, 'ST293');
      await planningStoryIsBeingSaved(tester, 'ST293');
      await noPlanningMoveErrorIsShown(tester);
      await thePlannerWritesThePlanningSaveOf(tester, 'ST293');
      await noPlanningMoveErrorIsShown(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'Accepted');
    });
    testWidgets('''A move refused after leaving shows its reason on the next open''', (tester) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iTryToLeavePlanningMoves(tester);
      await thePlannerHoldsThePlanningSaveOfWith(tester, 'ST293', 'The forge did not answer the save.');
      await iGoToWhatNeedsAPerson(tester);
      await needsYouShowsTheHeldSaveOfWith(tester, 'ST293', 'The forge did not answer the save.');
      await theHeldSaveOfOffers(tester, 'ST293', 'Resend and Drop');
      await iOpenThePlanningBoard(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
      await iTryToLeavePlanningMoves(tester);
      await iGoToWhatNeedsAPerson(tester);
      await needsYouShowsTheHeldSaveOfWith(tester, 'ST293', 'The forge did not answer the save.');
      await iResendTheHeldSaveOf(tester, 'ST293');
      await thePlannerWasAskedToTheHeldSaveOf(tester, 'resend', 'ST293');
      await needsYouShowsNoHeldSaveOf(tester, 'ST293');
      await thePlanningSaveOfIsStillQueued(tester, 'ST293');
      await iOpenThePlanningBoard(tester);
      await planningStoryIsBeingSaved(tester, 'ST293');
      await thePlannerWritesThePlanningSaveOf(tester, 'ST293');
      await planningStoryIsNotBeingSaved(tester, 'ST293');
      await thePlanningStoryIsIn(tester, 'ST293', 'New');
    });
    testWidgets('''A move refused after leaving can be dropped on the next open''', (tester) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iTryToLeavePlanningMoves(tester);
      await thePlannerHoldsThePlanningSaveOfWith(tester, 'ST293', 'The forge did not answer the save.');
      await iGoToWhatNeedsAPerson(tester);
      await iDropTheHeldSaveOf(tester, 'ST293');
      await thePlannerWasAskedToTheHeldSaveOf(tester, 'drop', 'ST293');
      await needsYouShowsNoHeldSaveOf(tester, 'ST293');
      await iOpenThePlanningBoard(tester);
      await thePlanningStoryIsIn(tester, 'ST293', 'Finished');
    });
    testWidgets('''A move refused at once shows its refusal while another move waits in the planner''', (tester) async {
      await bddSetUp(tester);
      await thePlannerQueuesPlanningMoves(tester);
      await thePlanningMachineRefusesStoryWith(tester, 'ST291', 'Work is still running');
      await iDragPlanningStoryTo(tester, 'ST293', 'Reopen');
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await iConfirmThePlanningMove(tester);
      await thePlanningMoveErrorSays(tester, 'Work is still running');
      await planningStoryIsNotBeingSaved(tester, 'ST291');
      await thePlanningStoryIsIn(tester, 'ST291', 'Backlog');
      await planningStoryIsBeingSaved(tester, 'ST293');
    });
    testWidgets('''A move over running work asks once and Cancel stops nothing''', (tester) async {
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
    testWidgets('''A confirmed move over running work stops exactly the tasks shown and is then saved''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await iOpenStoryWorkFor(tester, 'ST291');
      await iChooseStoryWork(tester, 'start');
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await planningWarnsThatMovingStopsItsRunningWork(tester, 'ST291');
      await iConfirmThePlanningMove(tester);
      await noPlanningMoveErrorIsShown(tester);
      await theTasksPlanningShowedWereStoppedOnThisMachineBeforeTheMoveWasSaved(tester);
      await planningStoryIsNotBeingSaved(tester, 'ST291');
      await thePlanningStoryIsIn(tester, 'ST291', 'Rejected');
    });
    testWidgets('''A move whose running work changed since it was asked about is asked about again''', (tester) async {
      await bddSetUp(tester);
      await iOpenStoryWorkFor(tester, 'ST291');
      await iChooseStoryWork(tester, 'start');
      await iDragPlanningStoryTo(tester, 'ST291', 'Rejected');
      await planningWarnsThatMovingStopsItsRunningWork(tester, 'ST291');
      await anotherRunOfStartedOnTheMachineUnseen(tester, 'ST291');
      await iConfirmThePlanningMove(tester);
      await planningAsksAgainAboutTheWorkMovingStops(tester, 'ST291');
      await nothingWasStoppedOnThisMachine(tester);
      await noPlanningMoveWasSaved(tester);
      await iConfirmThePlanningMove(tester);
      await theTasksPlanningShowedWereStoppedOnThisMachineBeforeTheMoveWasSaved(tester);
      await thePlanningStoryIsIn(tester, 'ST291', 'Rejected');
    });
  });
}
