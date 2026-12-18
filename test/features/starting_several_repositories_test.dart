// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_machine_has_the_project_default.dart';
import './step/my_forges_on_the_machine_serve.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_select_the_project.dart';
import './step/has_the_branches.dart';
import './step/i_start_work_in_this_project.dart';
import './step/i_go_back_to_the_repositories.dart';
import './step/i_let_the_repositories_come_from.dart';
import './step/my_forges_list.dart';
import './step/it_says.dart';
import './step/i_look_for_in_my_forges.dart';
import './step/i_put_into_the_new_checkout.dart';
import './step/the_new_checkout_is_called.dart';
import './step/i_look_for_in_the_branches_of.dart';
import './step/i_take_the_branch.dart';
import './step/i_go_on_to_the_review.dart';
import './step/i_start_it.dart';
import './step/the_launch_was_in_with_the_checkout_of.dart';
import './step/the_forge_does_not_list_its_repositories_because.dart';
import './step/my_forges_answer_repositories_at_a_time.dart';
import './step/i_press.dart';
import './step/it_does_not_say.dart';
import './step/my_forges_cannot_be_asked_because.dart';
import './step/my_forges_can_be_asked_again.dart';
import './step/the_project_has_the_repositories.dart';
import './step/i_put_the_project_repository_into_the_new_checkout.dart';
import './step/the_machine_finds_the_repository_as.dart';
import './step/i_cannot_go_on.dart';
import './step/nobody_can_check_the_push_to_the_repository.dart';
import './step/i_call_the_new_checkout.dart';
import './step/the_machine_cannot_start_several_repositories.dart';
import './step/the_start_is_refused_as_the_repository_holds_a_submodule.dart';
import './step/i_leave_without_starting.dart';
import './step/the_job_is_already_named_on_the_checkout_of.dart';
import './step/i_choose_the_command.dart';

void main() {
  group('''Starting work on several repositories in a new checkout''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theMachineHasTheProjectDefault(tester);
      await myForgesOnTheMachineServe(tester, 'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop');
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
      await iSelectTheProject(tester, 'checkout');
    }

    testWidgets(
      '''repositories of my forges are chosen from a searched list and start in a new checkout in Default''',
      (tester) async {
        await bddSetUp(tester);
        await hasTheBranches(tester, 'fuinorg/objects4j', 'main, develop, maintenance/2.x');
        await iStartWorkInThisProject(tester);
        await iGoBackToTheRepositories(tester);
        await iLetTheRepositoriesComeFrom(tester, 'From my forges');
        await myForgesList(tester, 'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop');
        await itSays(tester, '4 repositories');
        await iLookForInMyForges(tester, '4J');
        await myForgesList(tester, 'fuinorg/utils4j, fuinorg/objects4j');
        await itSays(tester, '2 of 4 repositories');
        await iPutIntoTheNewCheckout(tester, 'fuinorg/utils4j');
        await iPutIntoTheNewCheckout(tester, 'fuinorg/objects4j');
        await theNewCheckoutIsCalled(tester, 'utils4j-objects4j');
        await iLookForInTheBranchesOf(tester, 'maint', 'fuinorg/objects4j');
        await itSays(tester, '1 of 3 branches');
        await iTakeTheBranch(tester, 'maintenance/2.x');
        await iGoOnToTheReview(tester);
        await itSays(tester, 'https://github.com/fuinorg/objects4j.git, maintenance/2.x, in objects4j/');
        await itSays(tester, 'https://github.com/fuinorg/utils4j.git, the default branch (main), in utils4j/');
        await iStartIt(tester);
        await theLaunchWasInWithTheCheckoutOf(
          tester,
          'default',
          'utils4j-objects4j',
          'fuinorg/utils4j, fuinorg/objects4j@maintenance/2.x',
        );
      },
    );
    testWidgets('''a forge that does not answer is named above the list of the others''', (tester) async {
      await bddSetUp(tester);
      await theForgeDoesNotListItsRepositoriesBecause(tester, 'bitbucket.org', 'no-credential');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iLetTheRepositoriesComeFrom(tester, 'From my forges');
      await itSays(tester, 'bitbucket.org is not in this list: the machine holds no credential for it');
      await myForgesList(tester, 'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop');
    });
    testWidgets('''a long list says how much of it is read, and reads on''', (tester) async {
      await bddSetUp(tester);
      await myForgesAnswerRepositoriesAtATime(tester, '2');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iLetTheRepositoriesComeFrom(tester, 'From my forges');
      await itSays(tester, '2 of 4 repositories, the rest not read yet');
      await iPress(tester, 'Show more');
      await myForgesList(tester, 'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop');
      await itDoesNotSay(tester, 'the rest not read yet');
    });
    testWidgets('''a list that cannot be read is said, and read again''', (tester) async {
      await bddSetUp(tester);
      await myForgesCannotBeAskedBecause(tester, 'the vault is locked');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iLetTheRepositoriesComeFrom(tester, 'From my forges');
      await itSays(tester, 'The list could not be read: the vault is locked');
      await itDoesNotSay(tester, 'serve no repository');
      await myForgesCanBeAskedAgain(tester);
      await iPress(tester, 'Try again');
      await myForgesList(tester, 'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop');
    });
    testWidgets('''the project's own repositories start together in a new checkout in the project''', (tester) async {
      await bddSetUp(tester);
      await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api, billing');
      await iStartWorkInThisProject(tester);
      await iLetTheRepositoriesComeFrom(tester, 'The project’s');
      await iPutTheProjectRepositoryIntoTheNewCheckout(tester, 'payments-api');
      await iPutTheProjectRepositoryIntoTheNewCheckout(tester, 'billing');
      await iStartIt(tester);
      await theLaunchWasInWithTheCheckoutOf(tester, 'checkout', 'payments-api-billing', 'payments-api, billing');
    });
    testWidgets('''a project with one repository does not offer to put its own together''', (tester) async {
      await bddSetUp(tester);
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await itSays(tester, 'From my forges');
      await itDoesNotSay(tester, 'The project’s');
    });
    testWidgets('''a repository that cannot take the work holds the start and says so on its row''', (tester) async {
      await bddSetUp(tester);
      await theMachineFindsTheRepositoryAs(tester, 'utils4j', 'PUSH_REFUSED');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iLetTheRepositoriesComeFrom(tester, 'From my forges');
      await iPutIntoTheNewCheckout(tester, 'fuinorg/utils4j');
      await itSays(tester, 'Your credential may not push there');
      await iCannotGoOn(tester);
    });
    testWidgets('''a repository whose push nobody could check is warned about and starts''', (tester) async {
      await bddSetUp(tester);
      await nobodyCanCheckThePushToTheRepository(tester, 'utils4j');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iLetTheRepositoriesComeFrom(tester, 'From my forges');
      await iPutIntoTheNewCheckout(tester, 'fuinorg/utils4j');
      await itSays(tester, 'Nobody could check whether it takes the branch of this work');
      await iGoOnToTheReview(tester);
      await itSays(tester, 'Nobody could check whether it takes the branch of this work');
      await iStartIt(tester);
      await theLaunchWasInWithTheCheckoutOf(tester, 'default', 'utils4j', 'fuinorg/utils4j');
    });
    testWidgets('''a name the machine would refuse is refused before it is asked''', (tester) async {
      await bddSetUp(tester);
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iLetTheRepositoriesComeFrom(tester, 'From my forges');
      await iPutIntoTheNewCheckout(tester, 'fuinorg/utils4j');
      await iCallTheNewCheckout(tester, 'My Checkout');
      await itSays(tester, 'holds only lowercase letters, digits');
      await iCannotGoOn(tester);
    });
    testWidgets('''a machine that cannot start several repositories says so and is asked for none''', (tester) async {
      await bddSetUp(tester);
      await theMachineCannotStartSeveralRepositories(tester);
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iLetTheRepositoriesComeFrom(tester, 'From my forges');
      await itSays(tester, 'This machine needs a newer Porelo.');
      await iCannotGoOn(tester);
    });
    testWidgets('''several repositories of my forges are reached from the Default project's own start''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await iSelectTheProject(tester, 'default');
      await iStartWorkInThisProject(tester);
      await iPress(tester, 'Several from my forges');
      await myForgesList(tester, 'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop');
      await iPutIntoTheNewCheckout(tester, 'acme/shop');
      await iStartIt(tester);
      await theLaunchWasInWithTheCheckoutOf(tester, 'default', 'shop', 'acme/shop');
    });
    testWidgets(
      '''a repository refused after the dialog closed opens the same choices again with the refusal on its row''',
      (tester) async {
        await bddSetUp(tester);
        await iStartWorkInThisProject(tester);
        await iGoBackToTheRepositories(tester);
        await iLetTheRepositoriesComeFrom(tester, 'From my forges');
        await iPutIntoTheNewCheckout(tester, 'fuinorg/utils4j');
        await iPutIntoTheNewCheckout(tester, 'acme/shop');
        await iStartIt(tester);
        await theStartIsRefusedAsTheRepositoryHoldsASubmodule(tester, 'shop');
        await theNewCheckoutIsCalled(tester, 'utils4j-shop');
        await itSays(tester, 'submodule');
        await itSays(tester, 'A repository could not take part when the work was started');
        await iCannotGoOn(tester);
        await iPress(tester, 'Try it again as it is');
        await itDoesNotSay(tester, 'A repository could not take part when the work was started');
      },
    );
    testWidgets('''a start refused that was left can be changed from its own page''', (tester) async {
      await bddSetUp(tester);
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iLetTheRepositoriesComeFrom(tester, 'From my forges');
      await iPutIntoTheNewCheckout(tester, 'acme/shop');
      await iStartIt(tester);
      await theStartIsRefusedAsTheRepositoryHoldsASubmodule(tester, 'shop');
      await iLeaveWithoutStarting(tester);
      await iPress(tester, 'Change the repositories');
      await theNewCheckoutIsCalled(tester, 'shop');
      await iCannotGoOn(tester);
    });
    testWidgets('''a job on several repositories makes its checkout anew where the machine has it no longer''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theJobIsAlreadyNamedOnTheCheckoutOf(tester, 'nightly', 'utils4j-shop', 'fuinorg/utils4j, acme/shop@next');
      await iSelectTheProject(tester, 'default');
      await iChooseTheCommand(tester, 'Run nightly in default');
      await itSays(tester, 'The checkout utils4j-shop is not on this machine.');
      await theNewCheckoutIsCalled(tester, 'utils4j-shop');
      await iStartIt(tester);
      await theLaunchWasInWithTheCheckoutOf(tester, 'default', 'utils4j-shop', 'fuinorg/utils4j, acme/shop@next');
    });
  });
}
