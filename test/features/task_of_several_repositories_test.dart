// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_select_the_project.dart';
import './step/the_work_is_on_the_repositories_and.dart';
import './step/i_select_the_work.dart';
import './step/i_open_the_selection.dart';
import './step/the_repository_of_the_open_work_says.dart';
import './step/the_next_approval_leaves_as_saying.dart';
import './step/i_review_what_is_waiting_at_the_gate.dart';
import './step/i_open_the_waiting_push.dart';
import './step/i_forward_it_onto_the_branch.dart';
import './step/the_status_line_mentions.dart';
import './step/the_project_of_is.dart';
import './step/the_repository_of_was_pushed_and_its_build_failed_in.dart';
import './step/the_repository_of_was_pushed_and_has_no_build_yet.dart';
import './step/the_work_counts_as_built_as.dart';
import './step/a_tile_says.dart';
import './step/it_does_not_say.dart';
import './step/it_says.dart';
import './step/no_push_went_upstream.dart';
import './step/i_approve_it_again.dart';
import './step/both_approvals_sent_the_commit_onto.dart';
import './step/i_close_what_is_open.dart';
import './step/i_refresh_every_machine.dart';
import './step/i_open_the_review_of_the_repository_of_the_open_work.dart';
import './step/another_window_decides_the_waiting_push.dart';
import './step/the_checkout_of_was_made_by_porelo.dart';
import './step/i_forward_it_without_naming_a_branch.dart';
import './step/the_forward_named_no_branch.dart';
import './step/the_file_of_the_waiting_push_lies_outside_every_repository.dart';
import './step/the_machine_says_nothing_of_the_repositories_of_but_that_its_repository_holds.dart';

void main() {
  group('''Work on several repositories, each with its own push and build''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
      await iSelectTheProject(tester, 'checkout');
      await theWorkIsOnTheRepositoriesAnd(tester, 'porelo-checkout-migrate', 'libs/core', 'apps/web', 'docs');
      await iSelectTheWork(tester, 'porelo-checkout-migrate');
    }

    testWidgets('''before it is approved every repository waits for review''', (tester) async {
      await bddSetUp(tester);
      await iOpenTheSelection(tester);
      await theRepositoryOfTheOpenWorkSays(tester, 'libs/core', 'Waits for review');
      await theRepositoryOfTheOpenWorkSays(tester, 'apps/web', 'Waits for review');
      await theRepositoryOfTheOpenWorkSays(tester, 'docs', 'Waits for review');
    });
    testWidgets('''approving says what each repository got, and each row keeps it''', (tester) async {
      await bddSetUp(tester);
      await theNextApprovalLeavesAsSaying(tester, 'docs', 'unchanged', '');
      await iReviewWhatIsWaitingAtTheGate(tester);
      await iOpenTheWaitingPush(tester);
      await iForwardItOntoTheBranch(tester, 'porelo/migrate');
      await theStatusLineMentions(tester, 'libs/core: pushed to porelo/migrate');
      await theStatusLineMentions(tester, 'docs: the task changed nothing there');
      await iOpenTheSelection(tester);
      await theRepositoryOfTheOpenWorkSays(tester, 'libs/core', 'Pushed to porelo/migrate, 5d1f0c3b7a9e');
      await theRepositoryOfTheOpenWorkSays(tester, 'docs', 'The task changed nothing there, so it has no branch');
    });
    testWidgets(
      '''in an online project each repository shows its own build, and the tile the machine's word over all''',
      (tester) async {
        await bddSetUp(tester);
        await theProjectOfIs(tester, 'porelo-checkout-migrate', 'online');
        await theRepositoryOfWasPushedAndItsBuildFailedIn(
          tester,
          'libs/core',
          'porelo-checkout-migrate',
          'Build / unit tests',
        );
        await theRepositoryOfWasPushedAndHasNoBuildYet(tester, 'apps/web', 'porelo-checkout-migrate');
        await theWorkCountsAsBuiltAs(tester, 'porelo-checkout-migrate', 'failure');
        await aTileSays(tester, 'Build failed');
        await aTileSays(tester, '3 repositories · failed in libs/core');
        await iOpenTheSelection(tester);
        await theRepositoryOfTheOpenWorkSays(tester, 'libs/core', 'Branch porelo/migrate');
        await theRepositoryOfTheOpenWorkSays(
          tester,
          'libs/core',
          'Build / unit tests: failure, log in /porelo/files/build-core-1.log',
        );
        await theRepositoryOfTheOpenWorkSays(tester, 'apps/web', 'no build read yet; read from forgejo');
        await theRepositoryOfTheOpenWorkSays(tester, 'docs', 'Nothing released yet');
      },
    );
    testWidgets('''in a guarded project a repository shows its push and no build, whatever the machine sends''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theRepositoryOfWasPushedAndItsBuildFailedIn(
        tester,
        'libs/core',
        'porelo-checkout-migrate',
        'Build / unit tests',
      );
      await theWorkCountsAsBuiltAs(tester, 'porelo-checkout-migrate', 'failure');
      await iOpenTheSelection(tester);
      await theRepositoryOfTheOpenWorkSays(tester, 'libs/core', 'pushed to porelo/migrate');
      await itDoesNotSay(tester, 'unit tests');
    });
    testWidgets(
      '''a repository that refused keeps its reason, and approving again sends the same commit and branch''',
      (tester) async {
        await bddSetUp(tester);
        await theNextApprovalLeavesAsSaying(tester, 'apps/web', 'refused', 'no write access');
        await iReviewWhatIsWaitingAtTheGate(tester);
        await iOpenTheWaitingPush(tester);
        await iForwardItOntoTheBranch(tester, 'porelo/migrate');
        await itSays(tester, 'Not every repository got this work');
        await itSays(tester, 'apps/web: refused, nothing went: no write access');
        await noPushWentUpstream(tester);
        await iApproveItAgain(tester);
        await itDoesNotSay(tester, 'Not every repository got this work');
        await bothApprovalsSentTheCommitOnto(tester, '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d', 'porelo/migrate');
      },
    );
    testWidgets('''a push that may not have arrived says so, and approving again answers where it did''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theNextApprovalLeavesAsSaying(tester, 'apps/web', 'uncertain', 'the connection ended');
      await iReviewWhatIsWaitingAtTheGate(tester);
      await iOpenTheWaitingPush(tester);
      await iForwardItOntoTheBranch(tester, 'porelo/migrate');
      await itSays(tester, 'apps/web: may or may not have arrived: the connection ended');
      await iApproveItAgain(tester);
      await theStatusLineMentions(tester, 'apps/web: pushed to porelo/migrate');
    });
    testWidgets('''the refusal is still on the row once the review is left, with the way back to the review''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theNextApprovalLeavesAsSaying(tester, 'apps/web', 'refused', 'no write access');
      await iReviewWhatIsWaitingAtTheGate(tester);
      await iOpenTheWaitingPush(tester);
      await iForwardItOntoTheBranch(tester, 'porelo/migrate');
      await iCloseWhatIsOpen(tester);
      await iRefreshEveryMachine(tester);
      await iOpenTheSelection(tester);
      await theRepositoryOfTheOpenWorkSays(tester, 'apps/web', 'Last release: refused, nothing went: no write access');
      await iOpenTheReviewOfTheRepositoryOfTheOpenWork(tester, 'apps/web');
      await itSays(tester, 'Not every repository got this work');
    });
    testWidgets('''a push another window decided is no longer offered to approve again''', (tester) async {
      await bddSetUp(tester);
      await theNextApprovalLeavesAsSaying(tester, 'apps/web', 'refused', 'no write access');
      await iReviewWhatIsWaitingAtTheGate(tester);
      await iOpenTheWaitingPush(tester);
      await iForwardItOntoTheBranch(tester, 'porelo/migrate');
      await anotherWindowDecidesTheWaitingPush(tester);
      await iApproveItAgain(tester);
      await itDoesNotSay(tester, 'Not every repository got this work');
    });
    testWidgets('''work in a checkout Porelo made is approved without a branch asked''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfWasMadeByPorelo(tester, 'porelo-checkout-migrate');
      await iReviewWhatIsWaitingAtTheGate(tester);
      await iOpenTheWaitingPush(tester);
      await iForwardItWithoutNamingABranch(tester);
      await theStatusLineMentions(tester, 'libs/core: pushed to porelo/migrate');
      await theForwardNamedNoBranch(tester);
    });
    testWidgets('''files no repository gets are named before the work is approved, and again after''', (tester) async {
      await bddSetUp(tester);
      await theCheckoutOfWasMadeByPorelo(tester, 'porelo-checkout-migrate');
      await theFileOfTheWaitingPushLiesOutsideEveryRepository(tester, 'README.md');
      await iReviewWhatIsWaitingAtTheGate(tester);
      await iOpenTheWaitingPush(tester);
      await itSays(tester, 'No repository gets these files');
      await itSays(tester, 'README.md');
      await iForwardItWithoutNamingABranch(tester);
      await theStatusLineMentions(tester, 'No repository got README.md');
    });
    testWidgets('''a machine that names the repositories but not how they stand needs a newer Porelo''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachineSaysNothingOfTheRepositoriesOfButThatItsRepositoryHolds(tester, 'porelo-checkout-migrate', 3);
      await iOpenTheSelection(tester);
      await itSays(
        tester,
        'It works on 3 repositories. It does not say what each repository got: its Porelo needs to be newer.',
      );
      await itDoesNotSay(tester, 'Nothing released yet');
    });
  });
}
