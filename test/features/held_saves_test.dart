// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_planning.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_what_needs_a_person.dart';
import './step/the_planner_holds_a_save_of_made_on_the_board.dart';
import './step/needs_you_holds_the_held_saves_of.dart';
import './step/the_held_save_of_offers.dart';
import './step/needs_you_counts.dart';
import './step/i_resend_the_held_save_of.dart';
import './step/needs_you_holds_no_held_saves_of.dart';
import './step/the_planner_was_asked_to_the_held_save_of.dart';
import './step/i_open_the_held_save_of.dart';
import './step/the_held_save_of_shows_its_change_the_forges_answer_and_its_tries.dart';
import './step/i_copy_the_request_id_of_the_held_save_of.dart';
import './step/the_clipboard_holds_the_request_id_alone.dart';
import './step/the_board_of_gives_the_page.dart';
import './step/i_open_the_issue_of_the_held_save_of.dart';
import './step/the_browser_was_given.dart';
import './step/the_planner_holds_a_save_of_made_by_a_halted_run.dart';
import './step/i_drop_the_held_save_of.dart';
import './step/the_planner_refuses_to_resend_a_save_as_no_longer_held.dart';
import './step/the_held_saves_of_say.dart';
import './step/the_planner_holds_a_save_of_that_would_move_it_back.dart';
import './step/the_held_save_of_says_it_would_move_back.dart';
import './step/resend_all_of_counts.dart';
import './step/the_planner_finds_the_held_save_of_settled_by_the_tracker.dart';
import './step/the_planner_holds_a_create_of_the_issue_in.dart';
import './step/the_held_create_of_names_the_issue_it_creates_in_and_that_its_outcome_is_not_known.dart';
import './step/the_resend_question_warns_that_a_second_item_may_be_made.dart';
import './step/i_cancel_the_resend_question_of.dart';
import './step/the_planner_was_asked_nothing_about_the_held_saves.dart';
import './step/i_send_the_held_save_of_again.dart';
import './step/the_planner_holds_a_create_of_the_issue_in_standing_as.dart';
import './step/the_resend_question_names_standing_under_the_title.dart';
import './step/the_planner_holds_a_create_of_the_story_with_the_issues_in.dart';
import './step/the_held_create_of_names_the_story_it_creates_in_with_the_issues.dart';

void main() {
  group('''Saves the planner holds wait in Needs you until resent or dropped''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithPlanning(tester);
      await theAppIsRunning(tester);
      await iGoToWhatNeedsAPerson(tester);
    }

    testWidgets('''A save made on the board is held with Resend and Drop, and Resend clears it''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsASaveOfMadeOnTheBoard(tester, 'cart-move');
      await needsYouHoldsTheHeldSavesOf(tester, 'checkout');
      await theHeldSaveOfOffers(tester, 'cart-move', 'Resend and Drop');
      await needsYouCounts(tester, 2);
      await iResendTheHeldSaveOf(tester, 'cart-move');
      await needsYouHoldsNoHeldSavesOf(tester, 'checkout');
      await needsYouCounts(tester, 1);
      await thePlannerWasAskedToTheHeldSaveOf(tester, 'resend', 'cart-move');
    });
    testWidgets(
      '''A held save opens to its change, the forge's answer and its tries, and its request id copies whole''',
      (tester) async {
        await bddSetUp(tester);
        await thePlannerHoldsASaveOfMadeOnTheBoard(tester, 'cart-move');
        await iOpenTheHeldSaveOf(tester, 'cart-move');
        await theHeldSaveOfShowsItsChangeTheForgesAnswerAndItsTries(tester, 'cart-move');
        await iCopyTheRequestIdOfTheHeldSaveOf(tester, 'cart-move');
        await theClipboardHoldsTheRequestIdAlone(tester);
      },
    );
    testWidgets('''The issue of a held save opens its page in the browser''', (tester) async {
      await bddSetUp(tester);
      await theBoardOfGivesThePage(tester, 'checkout', 'cart-move', 'https://example.org/stories/cart-move');
      await thePlannerHoldsASaveOfMadeOnTheBoard(tester, 'cart-move');
      await iOpenTheIssueOfTheHeldSaveOf(tester, 'cart-move');
      await theBrowserWasGiven(tester, 'https://example.org/stories/cart-move');
    });
    testWidgets('''A halted run's held save can only be dropped''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsASaveOfMadeByAHaltedRun(tester, 'cart-move');
      await needsYouHoldsTheHeldSavesOf(tester, 'checkout');
      await theHeldSaveOfOffers(tester, 'cart-move', 'Drop only');
    });
    testWidgets('''Drop removes a held save and writes nothing''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsASaveOfMadeByAHaltedRun(tester, 'cart-move');
      await iDropTheHeldSaveOf(tester, 'cart-move');
      await needsYouHoldsNoHeldSavesOf(tester, 'checkout');
      await thePlannerWasAskedToTheHeldSaveOf(tester, 'drop', 'cart-move');
    });
    testWidgets('''A refused resend says the planner's reason and keeps the save''', (tester) async {
      await bddSetUp(tester);
      await thePlannerRefusesToResendASaveAsNoLongerHeld(tester);
      await thePlannerHoldsASaveOfMadeOnTheBoard(tester, 'cart-move');
      await iResendTheHeldSaveOf(tester, 'cart-move');
      await theHeldSavesOfSay(tester, 'checkout', 'The save is not held: it runs, or was sent again.');
      await needsYouHoldsTheHeldSavesOf(tester, 'checkout');
    });
    testWidgets('''A held save that would move an item back says so and offers Drop first''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsASaveOfThatWouldMoveItBack(tester, 'cart-move');
      await thePlannerHoldsASaveOfMadeOnTheBoard(tester, 'cart-label');
      await theHeldSaveOfSaysItWouldMoveBack(tester, 'cart-move', 'cart-move');
      await theHeldSaveOfOffers(tester, 'cart-move', 'Drop first and Resend anyway');
      await theHeldSaveOfOffers(tester, 'cart-label', 'Resend and Drop');
      await resendAllOfCounts(tester, 'checkout', 1);
    });
    testWidgets('''A held save the tracker has passed leaves Needs you by itself''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsASaveOfMadeOnTheBoard(tester, 'cart-move');
      await needsYouHoldsTheHeldSavesOf(tester, 'checkout');
      await needsYouCounts(tester, 2);
      await thePlannerFindsTheHeldSaveOfSettledByTheTracker(tester, 'cart-move');
      await needsYouHoldsNoHeldSavesOf(tester, 'checkout');
      await needsYouCounts(tester, 1);
    });
    testWidgets('''A held create names what it creates and that its outcome is not known''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsACreateOfTheIssueIn(tester, 'Round the cart total', 'payments-api');
      await needsYouHoldsTheHeldSavesOf(tester, 'checkout');
      await theHeldSaveOfOffers(tester, 'Round the cart total', 'Resend and Drop');
      await iOpenTheHeldSaveOf(tester, 'Round the cart total');
      await theHeldCreateOfNamesTheIssueItCreatesInAndThatItsOutcomeIsNotKnown(
        tester,
        'Round the cart total',
        'payments-api',
      );
    });
    testWidgets('''Resend of a held create asks first, and Cancel sends nothing''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsACreateOfTheIssueIn(tester, 'Round the cart total', 'payments-api');
      await iResendTheHeldSaveOf(tester, 'Round the cart total');
      await theResendQuestionWarnsThatASecondItemMayBeMade(tester);
      await iCancelTheResendQuestionOf(tester, 'Round the cart total');
      await needsYouHoldsTheHeldSavesOf(tester, 'checkout');
      await thePlannerWasAskedNothingAboutTheHeldSaves(tester);
      await iResendTheHeldSaveOf(tester, 'Round the cart total');
      await iSendTheHeldSaveOfAgain(tester, 'Round the cart total');
      await thePlannerWasAskedToTheHeldSaveOf(tester, 'resend', 'Round the cart total');
    });
    testWidgets('''The resend question of a held create names the item already standing under its title''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await thePlannerHoldsACreateOfTheIssueInStandingAs(
        tester,
        'Round the cart total',
        'payments-api',
        'payments-api#12',
      );
      await iResendTheHeldSaveOf(tester, 'Round the cart total');
      await theResendQuestionNamesStandingUnderTheTitle(tester, 'payments-api#12', 'Round the cart total');
    });
    testWidgets('''A held create can be dropped, and nothing is written''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsACreateOfTheIssueIn(tester, 'Round the cart total', 'payments-api');
      await iDropTheHeldSaveOf(tester, 'Round the cart total');
      await needsYouHoldsNoHeldSavesOf(tester, 'checkout');
      await thePlannerWasAskedToTheHeldSaveOf(tester, 'drop', 'Round the cart total');
    });
    testWidgets('''A held new story names the issues it creates with it''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsACreateOfTheStoryWithTheIssuesIn(
        tester,
        'A faster board',
        'Read in parallel; Cache the pages',
        'checkout',
      );
      await iOpenTheHeldSaveOf(tester, 'A faster board');
      await theHeldCreateOfNamesTheStoryItCreatesInWithTheIssues(
        tester,
        'A faster board',
        'checkout',
        'Read in parallel; Cache the pages',
      );
    });
    testWidgets('''Resend all leaves out a held create that may already stand''', (tester) async {
      await bddSetUp(tester);
      await thePlannerHoldsACreateOfTheIssueIn(tester, 'Round the cart total', 'payments-api');
      await thePlannerHoldsASaveOfMadeOnTheBoard(tester, 'cart-label');
      await resendAllOfCounts(tester, 'checkout', 1);
    });
  });
}
