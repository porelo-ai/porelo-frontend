// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/the_project_has_the_repositories.dart';
import './step/i_go_to_the_work.dart';
import './step/i_select_the_project.dart';
import './step/the_checkout_of_holds_the_subtree_from_found_by.dart';
import './step/i_start_work_in_this_project.dart';
import './step/i_go_back_to_the_repositories.dart';
import './step/the_row_of_the_subtree_says.dart';
import './step/it_does_not_say.dart';
import './step/i_start_it.dart';
import './step/the_launch_was_in_the_repository_alone.dart';
import './step/the_checkout_of_holds_the_submodule.dart';
import './step/the_checkout_of_holds_the_subtree_added_without_squash.dart';
import './step/i_cannot_go_on.dart';
import './step/the_machine_finds_the_repository_as.dart';
import './step/the_machine_was_asked_to_keep_nothing.dart';
import './step/i_keep_the_address_of_the_subtree.dart';
import './step/the_machine_was_asked_to_keep.dart';
import './step/i_can_go_on.dart';
import './step/i_forget_the_address_of_the_subtree.dart';
import './step/the_checkout_of_holds_the_subtree_of_no_known_address.dart';
import './step/i_type_as_the_address_of_the_subtree.dart';
import './step/the_address_does_not_hold_the_subtree.dart';
import './step/the_address_of_the_subtree_still_reads.dart';
import './step/the_source_of_in_the_checkout_of_moved_on.dart';
import './step/the_machine_holds_the_pull_back.dart';
import './step/the_subtree_cannot_be_brought_current.dart';
import './step/i_bring_the_subtree_current.dart';
import './step/the_pull_goes_on.dart';
import './step/the_checkout_holds_work_that_is_not_committed_in.dart';
import './step/nobody_can_say_whether_the_source_of_in_the_checkout_of_moved_because.dart';
import './step/the_row_of_the_subtree_does_not_say.dart';
import './step/the_subtrees_of_the_checkout_cannot_be_read_because.dart';
import './step/it_says.dart';
import './step/the_subtrees_of_the_checkout_can_be_read_again.dart';
import './step/i_press.dart';

void main() {
  group('''Starting work on a checkout that holds subtrees''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await theProjectHasTheRepositories(tester, 'checkout', 'shop');
      await iGoToTheWork(tester);
      await iSelectTheProject(tester, 'checkout');
    }

    testWidgets('''the subtrees of a checkout show where they come from and start with it''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(
        tester,
        'shop',
        'vendor/lib',
        'https://me:secret@example.org/lib.git',
        'kept',
      );
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(tester, 'shop', 'tools', 'https://example.org/tools.git', 'made');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'https://example.org/lib.git');
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'main');
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'squashed');
      await theRowOfTheSubtreeSays(tester, 'tools', 'https://example.org/tools.git');
      await itDoesNotSay(tester, 'secret');
      await iStartIt(tester);
      await theLaunchWasInTheRepositoryAlone(tester, 'shop');
    });
    testWidgets('''a checkout without a subtree starts as before''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubmodule(tester, 'shop', 'docs/theme');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await itDoesNotSay(tester, 'docs/theme');
      await itDoesNotSay(tester, 'ubtree');
      await iStartIt(tester);
      await theLaunchWasInTheRepositoryAlone(tester, 'shop');
    });
    testWidgets('''a subtree added without squash holds the start on its row''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeAddedWithoutSquash(tester, 'shop', 'vendor/lib');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'added without --squash');
      await iCannotGoOn(tester);
    });
    testWidgets('''a submodule beside a subtree holds the start on a row of its own''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(
        tester,
        'shop',
        'vendor/lib',
        'https://example.org/lib.git',
        'kept',
      );
      await theCheckoutOfHoldsTheSubmodule(tester, 'shop', 'docs/theme');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await theRowOfTheSubtreeSays(tester, 'docs/theme', 'submodule');
      await iCannotGoOn(tester);
    });
    testWidgets('''an outcome this window does not know holds the start''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(
        tester,
        'shop',
        'vendor/lib',
        'https://example.org/lib.git',
        'kept',
      );
      await theMachineFindsTheRepositoryAs(tester, 'vendor/lib', 'SOMETHING_NEW');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'said of vendor/lib');
      await iCannotGoOn(tester);
    });
    testWidgets('''a suggested address is used only once it is kept''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(tester, 'shop', 'vendor/lib', 'git@example.org:lib.git', 'remote');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'only suggested');
      await iCannotGoOn(tester);
      await theMachineWasAskedToKeepNothing(tester);
      await iKeepTheAddressOfTheSubtree(tester, 'vendor/lib');
      await theMachineWasAskedToKeep(tester, 'shop vendor/lib git@example.org:lib.git main');
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'kept on this machine');
      await iCanGoOn(tester);
      await iForgetTheAddressOfTheSubtree(tester, 'vendor/lib');
      await iCannotGoOn(tester);
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'Where it comes from is not known');
    });
    testWidgets('''an unknown address is typed once and kept''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeOfNoKnownAddress(tester, 'shop', 'vendor/lib');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iCannotGoOn(tester);
      await iTypeAsTheAddressOfTheSubtree(tester, 'https://example.org/lib.git', 'vendor/lib');
      await iKeepTheAddressOfTheSubtree(tester, 'vendor/lib');
      await theMachineWasAskedToKeep(tester, 'shop vendor/lib https://example.org/lib.git');
      await iCanGoOn(tester);
    });
    testWidgets('''an address with a password is refused before anything is sent''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeOfNoKnownAddress(tester, 'shop', 'vendor/lib');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iTypeAsTheAddressOfTheSubtree(tester, 'https://me:secret@example.org/lib.git', 'vendor/lib');
      await iKeepTheAddressOfTheSubtree(tester, 'vendor/lib');
      await theMachineWasAskedToKeepNothing(tester);
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'without a name or a password');
      await iCannotGoOn(tester);
    });
    testWidgets('''an address that does not hold the directory is said and stays to be corrected''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeOfNoKnownAddress(tester, 'shop', 'vendor/lib');
      await theAddressDoesNotHoldTheSubtree(tester);
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iTypeAsTheAddressOfTheSubtree(tester, 'https://example.org/other.git', 'vendor/lib');
      await iKeepTheAddressOfTheSubtree(tester, 'vendor/lib');
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'the address does not hold the commit');
      await theAddressOfTheSubtreeStillReads(tester, 'vendor/lib', 'https://example.org/other.git');
      await iCannotGoOn(tester);
    });
    testWidgets('''a moved source is brought current on its row''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(
        tester,
        'shop',
        'vendor/lib',
        'https://example.org/lib.git',
        'kept',
      );
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(tester, 'shop', 'tools', 'https://example.org/tools.git', 'kept');
      await theSourceOfInTheCheckoutOfMovedOn(tester, 'vendor/lib', 'shop');
      await theMachineHoldsThePullBack(tester);
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await theSubtreeCannotBeBroughtCurrent(tester, 'tools');
      await iBringTheSubtreeCurrent(tester, 'vendor/lib');
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'Bringing it up');
      await iCannotGoOn(tester);
      await thePullGoesOn(tester);
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'pulled into the checkout');
      await theSubtreeCannotBeBroughtCurrent(tester, 'vendor/lib');
      await iCanGoOn(tester);
    });
    testWidgets('''a checkout with open work is not pulled into and its files are named''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(
        tester,
        'shop',
        'vendor/lib',
        'https://example.org/lib.git',
        'kept',
      );
      await theSourceOfInTheCheckoutOfMovedOn(tester, 'vendor/lib', 'shop');
      await theCheckoutHoldsWorkThatIsNotCommittedIn(tester, 'notes.txt, src/open.dart');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await iBringTheSubtreeCurrent(tester, 'vendor/lib');
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'notes.txt');
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'src/open.dart');
    });
    testWidgets('''a source nobody could ask is never shown as current''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(
        tester,
        'shop',
        'vendor/lib',
        'https://example.org/lib.git',
        'kept',
      );
      await nobodyCanSayWhetherTheSourceOfInTheCheckoutOfMovedBecause(
        tester,
        'vendor/lib',
        'shop',
        'the host did not answer',
      );
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'could not be checked: the host did not answer');
      await theRowOfTheSubtreeDoesNotSay(tester, 'vendor/lib', 'newest');
      await theSubtreeCannotBeBroughtCurrent(tester, 'vendor/lib');
    });
    testWidgets('''subtrees that cannot be read are said and read again''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfHoldsTheSubtreeFromFoundBy(
        tester,
        'shop',
        'vendor/lib',
        'https://example.org/lib.git',
        'kept',
      );
      await theSubtreesOfTheCheckoutCannotBeReadBecause(tester, 'git is missing');
      await iStartWorkInThisProject(tester);
      await iGoBackToTheRepositories(tester);
      await itSays(tester, 'could not be read: git is missing');
      await theSubtreesOfTheCheckoutCanBeReadAgain(tester);
      await iPress(tester, 'Try again');
      await theRowOfTheSubtreeSays(tester, 'vendor/lib', 'https://example.org/lib.git');
    });
  });
}
