// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_that_offers_only_the_core.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/the_work_is_listed.dart';
import './step/i_go_to_what_needs_a_person.dart';
import './step/nothing_needs_me.dart';
import './step/it_does_not_say.dart';
import './step/nothing_beyond_the_core_was_asked.dart';
import './step/the_project_has_the_repositories.dart';
import './step/i_select_the_project.dart';
import './step/i_start_work_in_this_project.dart';
import './step/the_start_has_the_steps.dart';
import './step/i_go_on_to_the_review.dart';
import './step/the_review_answers.dart';
import './step/it_says.dart';
import './step/i_start_it.dart';
import './step/the_launch_named_the_project.dart';
import './step/the_launch_had_no_gate.dart';
import './step/the_work_also_has_the_log.dart';
import './step/i_select_the_work.dart';
import './step/i_open_the_selection.dart';
import './step/i_read_the_log.dart';
import './step/the_log_prints.dart';
import './step/the_log_shows.dart';
import './step/i_stop_the_selected_work.dart';
import './step/the_stop_asked_for.dart';
import './step/i_open_the_details_of.dart';

void main() {
  group('''Working with a machine that offers only the core''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendThatOffersOnlyTheCore(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''its work is listed and nothing beyond the core is asked''', (tester) async {
      await bddSetUp(tester);
      await theWorkIsListed(tester, 'porelo-checkout-shell');
      await iGoToWhatNeedsAPerson(tester);
      await nothingNeedsMe(tester);
      await itDoesNotSay(tester, 'cannot list the messages');
      await nothingBeyondTheCoreWasAsked(tester);
    });
    testWidgets('''a task is started in an empty folder, which is said before''', (tester) async {
      await bddSetUp(tester);
      await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
      await iSelectTheProject(tester, 'checkout');
      await iStartWorkInThisProject(tester);
      await theStartHasTheSteps(tester, 'Machine & project, The task, Check and start');
      await iGoOnToTheReview(tester);
      await theReviewAnswers(tester, 'Machine, Project, Name, Agent, How you are involved');
      await itSays(
        tester,
        'The agent works in an empty folder. Nothing it makes is committed, and it is gone when the task is removed.',
      );
      await iStartIt(tester);
      await theLaunchNamedTheProject(tester, 'checkout');
      await theLaunchHadNoGate(tester);
      await nothingBeyondTheCoreWasAsked(tester);
    });
    testWidgets('''a task is watched and stopped''', (tester) async {
      await bddSetUp(tester);
      await theWorkAlsoHasTheLog(tester, 'task.log');
      await iSelectTheProject(tester, 'checkout');
      await iSelectTheWork(tester, 'porelo-checkout-shell');
      await iOpenTheSelection(tester);
      await iReadTheLog(tester, 'task.log');
      await theLogPrints(tester, 'building the image');
      await theLogShows(tester, 'building the image');
      await iGoToTheWork(tester);
      await iStopTheSelectedWork(tester);
      await theStopAskedFor(tester, 'porelo-checkout-shell');
      await nothingBeyondTheCoreWasAsked(tester);
    });
    testWidgets('''its page says it is connected and offers to start work''', (tester) async {
      await bddSetUp(tester);
      await iOpenTheDetailsOf(tester, 'this machine');
      await itSays(tester, 'Ready to work');
      await itDoesNotSay(tester, 'the vault is open');
      await nothingBeyondTheCoreWasAsked(tester);
    });
  });
}
