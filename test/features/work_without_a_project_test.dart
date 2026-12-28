// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_machine_has_the_project_default.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/the_first_project_on_the_machine_is.dart';
import './step/i_select_the_project.dart';
import './step/i_open_the_command_finder.dart';
import './step/the_command_is_unavailable_because.dart';
import './step/i_press_the_start_tile.dart';
import './step/i_start_work_in_default_on.dart';
import './step/default_holds_at.dart';
import './step/the_repository_is_chosen.dart';
import './step/the_machine_has_the_checkout_on_of.dart';
import './step/i_watch_another_machine_called.dart';
import './step/i_start_new_work.dart';
import './step/i_choose_the_machine_for_it.dart';
import './step/i_choose_the_project_for_it.dart';
import './step/i_choose_the_checkout_there.dart';
import './step/i_call_it.dart';
import './step/i_start_it.dart';
import './step/the_work_starts_on_from_the_branch.dart';
import './step/it_says.dart';
import './step/i_choose_online_for_it.dart';
import './step/the_work_starts_online_on.dart';
import './step/the_pull_request_into_is_open_from_on.dart';
import './step/i_pick_the_pull_request_for_its_review.dart';
import './step/i_start_the_review_with_the_agent.dart';
import './step/the_review_of_the_pull_request_starts_on_from.dart';
import './step/the_start_on_fails.dart';
import './step/i_press.dart';
import './step/the_same_start_was_sent_to_twice.dart';
import './step/default_holds_at_already.dart';
import './step/i_start_work_in_this_project.dart';
import './step/i_start_work_in_default_on_the_one_called.dart';
import './step/nothing_was_put_into_default_again.dart';
import './step/the_repository_is_offered_to_start_in.dart';
import './step/the_machines_accounts_reach_and.dart';
import './step/i_pick_at_the_forge_for_default.dart';
import './step/the_address_for_default_reads.dart';
import './step/i_start_work_on_it_from_default.dart';
import './step/i_put_the_start_away.dart';
import './step/default_no_longer_holds.dart';
import './step/the_project_header_does_not_say.dart';
import './step/the_project_header_says.dart';
import './step/the_start_tile_says.dart';
import './step/the_projects_repositories_are.dart';
import './step/i_open_from_the_projects_of_this_machine.dart';
import './step/the_project_lists_no_repositories.dart';
import './step/default_holds_from_the_checkout_whose_remote_is.dart';
import './step/default_holds_from_the_remote.dart';
import './step/the_repository_says.dart';
import './step/the_machine_keeps_the_deploy_key_for_in_default.dart';
import './step/i_take_out_of_default_from_its_row.dart';
import './step/the_task_of_default_works_on.dart';
import './step/default_still_holds.dart';
import './step/the_machine_holds_back_its_answer_to_taking_a_repository_out_of_default.dart';
import './step/the_machine_answers_the_taking_out.dart';
import './step/the_machine_was_asked_to_take_out_of_default_once.dart';
import './step/it_does_not_say.dart';
import './step/the_machine_cannot_say_what_default_holds.dart';
import './step/i_choose_the_command.dart';
import './step/i_take_out_of_default.dart';
import './step/the_waiting_push_goes_to.dart';
import './step/i_review_what_is_waiting_at_the_gate.dart';
import './step/i_open_the_waiting_push.dart';
import './step/i_forward_it_onto_the_branch.dart';
import './step/the_status_line_mentions.dart';
import './step/the_waiting_push_goes_into_the_checkout_as.dart';
import './step/i_put_it_into_the_checkout.dart';
import './step/the_forward_named_no_branch.dart';
import './step/i_go_to_the_place.dart';
import './step/the_projects_page_lists_on.dart';
import './step/one_start_was_sent.dart';
import './step/the_machine_is_slow_to_answer.dart';
import './step/i_let_the_repositories_come_from.dart';
import './step/it_shows_that_it_is_reading.dart';
import './step/the_machine_has_answered.dart';
import './step/it_no_longer_shows_that_it_is_reading.dart';

void main() {
  group('''Work on a repository without writing a project first''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theMachineHasTheProjectDefault(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''default is the project shown first, and cannot be removed''', (tester) async {
      await bddSetUp(tester);
      await theFirstProjectOnTheMachineIs(tester, 'default');
      await iSelectTheProject(tester, 'default');
      await iOpenTheCommandFinder(tester);
      await theCommandIsUnavailableBecause(tester, 'Remove this project', 'the Default project is always there');
    });
    testWidgets('''work in default starts on a repository named by its address, which goes into default on the way''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await iSelectTheProject(tester, 'default');
      await iPressTheStartTile(tester);
      await iStartWorkInDefaultOn(tester, 'git@example.org:acme/tools.git');
      await defaultHoldsAt(tester, 'tools', 'git@example.org:acme/tools.git');
      await theRepositoryIsChosen(tester, 'tools');
    });
    testWidgets(
      '''a checkout on another machine is chosen there, and work starts from the branch that machine names''',
      (tester) async {
        await bddSetUp(tester);
        await theMachineHasTheCheckoutOnOf(
          tester,
          'elsewhere',
          '/home/me/src/tools',
          'feature/x',
          'git@example.org:acme/tools.git',
        );
        await iWatchAnotherMachineCalled(tester, 'elsewhere');
        await iStartNewWork(tester);
        await iChooseTheMachineForIt(tester, 'elsewhere');
        await iChooseTheProjectForIt(tester, 'default');
        await iChooseTheCheckoutThere(tester, '/home/me/src/tools');
        await iCallIt(tester, 'tools-work');
        await iStartIt(tester);
        await theWorkStartsOnFromTheBranch(tester, 'elsewhere', 'feature/x');
      },
    );
    testWidgets('''a start from a checkout goes online only when chosen, to the forge the machine names''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachineHasTheCheckoutOnOf(
        tester,
        'elsewhere',
        '/home/me/src/tools',
        'feature/x',
        'git@example.org:acme/tools.git',
      );
      await iWatchAnotherMachineCalled(tester, 'elsewhere');
      await iStartNewWork(tester);
      await iChooseTheMachineForIt(tester, 'elsewhere');
      await iChooseTheProjectForIt(tester, 'default');
      await iChooseTheCheckoutThere(tester, '/home/me/src/tools');
      await itSays(tester, 'Into the checkout as porelo/<task> after your review');
      await itSays(tester, 'at once to the central forge at example.org:acme/tools.git, without a review');
      await iChooseOnlineForIt(tester);
      await iCallIt(tester, 'tools-work');
      await iStartIt(tester);
      await theWorkStartsOnlineOn(tester, 'elsewhere');
    });
    testWidgets('''the pull request open from the checkout's branch is reviewed by an agent when picked''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachineHasTheCheckoutOnOf(
        tester,
        'elsewhere',
        '/home/me/src/tools',
        'feature/x',
        'git@example.org:acme/tools.git',
      );
      await thePullRequestIntoIsOpenFromOn(tester, 128, 'main', 'feature/x', 'elsewhere');
      await iWatchAnotherMachineCalled(tester, 'elsewhere');
      await iStartNewWork(tester);
      await iChooseTheMachineForIt(tester, 'elsewhere');
      await iChooseTheProjectForIt(tester, 'default');
      await iChooseTheCheckoutThere(tester, '/home/me/src/tools');
      await iPickThePullRequestForItsReview(tester, 128);
      await itSays(tester, 'An agent reviews #128 into main');
      await iStartTheReviewWithTheAgent(tester, 'an-agent');
      await theReviewOfThePullRequestStartsOnFrom(tester, 128, 'elsewhere', '/home/me/src/tools');
    });
    testWidgets(
      '''a start from a checkout on another machine that failed is tried again there from the same branch''',
      (tester) async {
        await bddSetUp(tester);
        await theMachineHasTheCheckoutOnOf(
          tester,
          'elsewhere',
          '/home/me/src/tools',
          'feature/x',
          'git@example.org:acme/tools.git',
        );
        await iWatchAnotherMachineCalled(tester, 'elsewhere');
        await iStartNewWork(tester);
        await iChooseTheMachineForIt(tester, 'elsewhere');
        await iChooseTheProjectForIt(tester, 'default');
        await iChooseTheCheckoutThere(tester, '/home/me/src/tools');
        await iCallIt(tester, 'tools-work');
        await iStartIt(tester);
        await theStartOnFails(tester, 'elsewhere');
        await iPress(tester, 'Try again');
        await iStartIt(tester);
        await theSameStartWasSentToTwice(tester, 'elsewhere');
      },
    );
    testWidgets('''a repository worked on before in default is started on again without naming it''', (tester) async {
      await bddSetUp(tester);
      await defaultHoldsAtAlready(tester, 'tools', 'git@example.org:acme/tools.git');
      await iSelectTheProject(tester, 'default');
      await iStartWorkInThisProject(tester);
      await iStartWorkInDefaultOnTheOneCalled(tester, 'tools');
      await theRepositoryIsChosen(tester, 'tools');
      await nothingWasPutIntoDefaultAgain(tester);
    });
    testWidgets('''default offers every repository it holds, and the one started on is chosen''', (tester) async {
      await bddSetUp(tester);
      await defaultHoldsAtAlready(tester, 'utils4j', 'git@example.org:acme/utils4j.git');
      await defaultHoldsAtAlready(tester, 'units4j', 'git@example.org:acme/units4j.git');
      await iSelectTheProject(tester, 'default');
      await iStartWorkInThisProject(tester);
      await iStartWorkInDefaultOnTheOneCalled(tester, 'utils4j');
      await theRepositoryIsChosen(tester, 'utils4j');
      await theRepositoryIsOfferedToStartIn(tester, 'units4j');
    });
    testWidgets('''a repository picked at a forge fills its https address, and goes with a start put away''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
      await iSelectTheProject(tester, 'default');
      await iStartWorkInThisProject(tester);
      await iPickAtTheForgeForDefault(tester, 'acme/api');
      await theAddressForDefaultReads(tester, 'https://github.com/acme/api.git');
      await iStartWorkOnItFromDefault(tester);
      await defaultHoldsAt(tester, 'api', 'https://github.com/acme/api.git');
      await iPutTheStartAway(tester);
      await defaultNoLongerHolds(tester, 'api');
    });
    testWidgets('''default opened from its row says what it is and offers its repositories, and nothing it lacks''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await iSelectTheProject(tester, 'default');
      await theProjectHeaderDoesNotSay(tester, 'not on this machine');
      await theProjectHeaderDoesNotSay(tester, 'environment not prepared');
      await theProjectHeaderSays(tester, 'worked on with Porelo’s own settings');
      await theStartTileSays(tester, 'Start work');
    });
    testWidgets('''default's page lists every repository it holds''', (tester) async {
      await bddSetUp(tester);
      await defaultHoldsAtAlready(tester, 'utils4j', 'git@example.org:acme/utils4j.git');
      await defaultHoldsAtAlready(tester, 'units4j', 'git@example.org:acme/units4j.git');
      await defaultHoldsAtAlready(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
      await iSelectTheProject(tester, 'default');
      await theProjectsRepositoriesAre(tester, 'utils4j, units4j, foo-2');
    });
    testWidgets(
      '''default's page opened from its machine lists every repository it holds, and no row named default''',
      (tester) async {
        await bddSetUp(tester);
        await defaultHoldsAtAlready(tester, 'default', 'git@example.org:acme/default.git');
        await defaultHoldsAtAlready(tester, 'utils4j', 'git@example.org:acme/utils4j.git');
        await defaultHoldsAtAlready(tester, 'units4j', 'git@example.org:acme/units4j.git');
        await defaultHoldsAtAlready(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
        await iOpenFromTheProjectsOfThisMachine(tester, 'default');
        await theProjectsRepositoriesAre(tester, 'utils4j, units4j, foo-2');
      },
    );
    testWidgets('''default holding nothing but an older Porelo's row named default lists no repositories''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await defaultHoldsAtAlready(tester, 'default', 'git@example.org:acme/default.git');
      await iSelectTheProject(tester, 'default');
      await theProjectListsNoRepositories(tester);
    });
    testWidgets('''each repository on default's page says where it is''', (tester) async {
      await bddSetUp(tester);
      await defaultHoldsFromTheCheckoutWhoseRemoteIs(
        tester,
        'utils4j',
        '/work/utils4j',
        'git@example.org:acme/utils4j.git',
      );
      await defaultHoldsFromTheRemote(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
      await iSelectTheProject(tester, 'default');
      await theRepositorySays(tester, 'utils4j', 'From the checkout /work/utils4j');
      await theRepositorySays(tester, 'foo-2', 'From git@example.org:acme/foo-2.git, and back there');
    });
    testWidgets('''a repository is taken out of default from its row on default's page''', (tester) async {
      await bddSetUp(tester);
      await defaultHoldsFromTheCheckoutWhoseRemoteIs(
        tester,
        'utils4j',
        '/work/utils4j',
        'git@example.org:acme/utils4j.git',
      );
      await defaultHoldsFromTheRemote(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
      await theMachineKeepsTheDeployKeyForInDefault(tester, 'porelo vm default/foo-2', 'foo-2');
      await iSelectTheProject(tester, 'default');
      await iTakeOutOfDefaultFromItsRow(tester, 'foo-2');
      await defaultNoLongerHolds(tester, 'foo-2');
      await theProjectsRepositoriesAre(tester, 'utils4j');
      await itSays(tester, 'foo-2 is out of default. Its mirror, and anything waiting in it, stay');
      await itSays(tester, 'porelo vm default/foo-2');
    });
    testWidgets('''a repository a task of default works on stays in default when taken out from its row''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await defaultHoldsFromTheRemote(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
      await theTaskOfDefaultWorksOn(tester, 'porelo-default-fix', 'foo-2');
      await iSelectTheProject(tester, 'default');
      await iTakeOutOfDefaultFromItsRow(tester, 'foo-2');
      await defaultStillHolds(tester, 'foo-2');
      await itSays(tester, 'Tasks of default still work on foo-2: porelo-default-fix');
      await theProjectsRepositoriesAre(tester, 'foo-2');
    });
    testWidgets('''a repository of default is taken out once, however often its row is asked while it runs''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await defaultHoldsFromTheRemote(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
      await theMachineKeepsTheDeployKeyForInDefault(tester, 'porelo vm default/foo-2', 'foo-2');
      await iSelectTheProject(tester, 'default');
      await theMachineHoldsBackItsAnswerToTakingARepositoryOutOfDefault(tester);
      await iTakeOutOfDefaultFromItsRow(tester, 'foo-2');
      await iTakeOutOfDefaultFromItsRow(tester, 'foo-2');
      await theMachineAnswersTheTakingOut(tester);
      await theMachineWasAskedToTakeOutOfDefaultOnce(tester, 'foo-2');
      await itSays(tester, 'porelo vm default/foo-2');
      await itDoesNotSay(tester, 'was not in default any more');
    });
    testWidgets('''default's page says when the machine did not say what default holds''', (tester) async {
      await bddSetUp(tester);
      await defaultHoldsFromTheRemote(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
      await theMachineCannotSayWhatDefaultHolds(tester);
      await iSelectTheProject(tester, 'default');
      await itSays(tester, 'did not say what default holds');
      await theRepositorySays(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
    });
    testWidgets('''the Default dialog refuses a repository a task of default works on, as the page does''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await defaultHoldsFromTheRemote(tester, 'foo-2', 'git@example.org:acme/foo-2.git');
      await theTaskOfDefaultWorksOn(tester, 'porelo-default-fix', 'foo-2');
      await iSelectTheProject(tester, 'default');
      await iChooseTheCommand(tester, 'Repositories of the Default project');
      await iTakeOutOfDefault(tester, 'foo-2');
      await defaultStillHolds(tester, 'foo-2');
      await itSays(tester, 'Tasks of default still work on foo-2: porelo-default-fix');
    });
    testWidgets('''only the Default project holds such repositories''', (tester) async {
      await bddSetUp(tester);
      await iSelectTheProject(tester, 'checkout');
      await iOpenTheCommandFinder(tester);
      await theCommandIsUnavailableBecause(
        tester,
        'Repositories of the Default project',
        'only the Default project holds such repositories',
      );
    });
    testWidgets('''work of default that goes to a forge names the forge's address''', (tester) async {
      await bddSetUp(tester);
      await theWaitingPushGoesTo(tester, 'https://forge.example.org/acme/foo-2.git');
      await iSelectTheProject(tester, 'default');
      await iReviewWhatIsWaitingAtTheGate(tester);
      await iOpenTheWaitingPush(tester);
      await itSays(tester, 'Forward it to forge.example.org/acme/foo-2');
      await iForwardItOntoTheBranch(tester, 'fix-rounding');
      await theStatusLineMentions(tester, 'was forwarded to fix-rounding');
    });
    testWidgets('''work of default that goes back into its checkout names the checkout and asks for no branch''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theWaitingPushGoesIntoTheCheckoutAs(tester, '/work/foo-2', 'porelo/migrate');
      await iSelectTheProject(tester, 'default');
      await iReviewWhatIsWaitingAtTheGate(tester);
      await iOpenTheWaitingPush(tester);
      await itSays(tester, 'Put it into the checkout /work/foo-2');
      await iPutItIntoTheCheckout(tester);
      await theStatusLineMentions(tester, 'is in the checkout /work/foo-2');
      await theForwardNamedNoBranch(tester);
    });
    testWidgets('''work in the Default project is listed on its machine''', (tester) async {
      await bddSetUp(tester);
      await iGoToThePlace(tester, 'projects');
      await itSays(tester, 'Default');
      await theProjectsPageListsOn(tester, 'checkout', 'this machine');
    });
    testWidgets('''a first task on a repository of default with no checkout here starts''', (tester) async {
      await bddSetUp(tester);
      await iGoToTheWork(tester);
      await iSelectTheProject(tester, 'default');
      await iPressTheStartTile(tester);
      await iStartWorkInDefaultOn(tester, 'git@example.org:acme/tools.git');
      await iCallIt(tester, 'tools-work');
      await iStartIt(tester);
      await oneStartWasSent(tester);
    });
    testWidgets('''while the machine is asked, default says once what it is reading''', (tester) async {
      await bddSetUp(tester);
      await defaultHoldsAtAlready(tester, 'tools', 'git@example.org:acme/tools.git');
      await iSelectTheProject(tester, 'default');
      await theMachineIsSlowToAnswer(tester);
      await iPressTheStartTile(tester);
      await iLetTheRepositoriesComeFrom(tester, 'Worked on before');
      await itShowsThatItIsReading(tester, 'which repositories default holds');
      await itDoesNotSay(tester, 'Any failure will appear here');
      await theMachineHasAnswered(tester);
      await itNoLongerShowsThatItIsReading(tester);
      await itSays(tester, 'git@example.org:acme/tools.git');
    });
  });
}
