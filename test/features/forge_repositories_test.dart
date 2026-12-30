// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/the_machines_accounts_reach_and.dart';
import './step/i_open_central_forges.dart';
import './step/i_choose_the_forge.dart';
import './step/it_says.dart';
import './step/no_token_is_asked_for.dart';
import './step/the_forges_repository_is_listed.dart';
import './step/the_forges_repository_says.dart';
import './step/i_search_the_repositories_for.dart';
import './step/the_forges_repository_is_not_listed.dart';
import './step/the_machine_has_the_project_from.dart';
import './step/i_choose_the_command.dart';
import './step/i_press.dart';
import './step/the_machine_was_cleared_after_a_dry_run.dart';
import './step/the_machines_gate_holds_the_change_saying.dart';
import './step/i_look_at_the_changes_waiting_at.dart';
import './step/merging_the_change_is_not_offered_yet.dart';
import './step/i_review_the_change.dart';
import './step/i_merge_the_change_signed.dart';
import './step/the_change_was_merged_here_signed_with.dart';
import './step/the_machine_was_told_landed_on.dart';
import './step/the_change_is_no_longer_listed.dart';
import './step/the_machine_answers_that_the_end_of_a_push_was_not_kept_saying.dart';
import './step/the_upstream_does_not_hold_what_is_merged_yet.dart';
import './step/the_change_is_still_listed.dart';
import './step/the_rail_lists_in_this_order.dart';
import './step/i_go_to_the_forges.dart';
import './step/the_repository_is_worked_on_on.dart';
import './step/i_look_at_the_forges_repository.dart';
import './step/i_choose_from_the_card_of.dart';
import './step/default_holds_at.dart';

void main() {
  group('''A forge's repositories, and what waits at a gate''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
    }

    testWidgets('''the repositories the machine's account reaches are listed without a token here''', (tester) async {
      await bddSetUp(tester);
      await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
      await iOpenCentralForges(tester);
      await iChooseTheForge(tester, 'github.com');
      await itSays(tester, 'GitHub');
      await noTokenIsAskedFor(tester);
      await theForgesRepositoryIsListed(tester, 'acme/api');
    });
    testWidgets('''every repository says whether it can be pushed to''', (tester) async {
      await bddSetUp(tester);
      await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
      await iOpenCentralForges(tester);
      await iChooseTheForge(tester, 'github.com');
      await theForgesRepositorySays(tester, 'acme/api', 'can push');
      await theForgesRepositorySays(tester, 'acme/web', 'can push');
    });
    testWidgets('''the list narrows to what is searched for''', (tester) async {
      await bddSetUp(tester);
      await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
      await iOpenCentralForges(tester);
      await iChooseTheForge(tester, 'github.com');
      await iSearchTheRepositoriesFor(tester, 'web');
      await theForgesRepositoryIsListed(tester, 'acme/web');
      await theForgesRepositoryIsNotListed(tester, 'acme/api');
    });
    testWidgets('''a machine is cleared in one step''', (tester) async {
      await bddSetUp(tester);
      await theMachineHasTheProjectFrom(tester, 'api', 'git@github.com:acme/api.git');
      await iChooseTheCommand(tester, 'Clear this machine of everything Porelo put there…');
      await itSays(tester, 'This goes, on');
      await iPress(tester, 'Clear it');
      await theMachineWasClearedAfterADryRun(tester, 'everything');
    });
    testWidgets(
      '''a configuration change waiting at a machine's gate is reviewed, merged signed here, and cleared there''',
      (tester) async {
        await bddSetUp(tester);
        await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
        await theMachineHasTheProjectFrom(tester, 'api', 'git@github.com:acme/api.git');
        await theMachinesGateHoldsTheChangeSaying(tester, 'plan', 'Add the internal mirror');
        await iOpenCentralForges(tester);
        await iChooseTheForge(tester, 'github.com');
        await iLookAtTheChangesWaitingAt(tester, 'acme/api');
        await mergingTheChangeIsNotOfferedYet(tester, 'plan');
        await iReviewTheChange(tester, 'plan');
        await itSays(tester, '+  sets: [internal-mirror]');
        await iMergeTheChangeSigned(tester, 'plan');
        await theChangeWasMergedHereSignedWith(tester, 'plan', 'SHA256:person');
        await theMachineWasToldLandedOn(tester, 'plan', 'main');
        await itSays(tester, 'and pushed it to main.');
        await theChangeIsNoLongerListed(tester, 'plan');
      },
    );
    testWidgets(
      '''a landed merge whose push end the machine could not keep says so beside the merge, which stays done''',
      (tester) async {
        await bddSetUp(tester);
        await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
        await theMachineHasTheProjectFrom(tester, 'api', 'git@github.com:acme/api.git');
        await theMachinesGateHoldsTheChangeSaying(tester, 'plan', 'Add the internal mirror');
        await theMachineAnswersThatTheEndOfAPushWasNotKeptSaying(tester, 'the task record of plan is gone');
        await iOpenCentralForges(tester);
        await iChooseTheForge(tester, 'github.com');
        await iLookAtTheChangesWaitingAt(tester, 'acme/api');
        await iReviewTheChange(tester, 'plan');
        await iMergeTheChangeSigned(tester, 'plan');
        await theMachineWasToldLandedOn(tester, 'plan', 'main');
        await itSays(tester, 'gate. The push');
        await itSays(tester, 'could not be kept: the task record of plan is gone');
        await theChangeIsNoLongerListed(tester, 'plan');
      },
    );
    testWidgets('''a merge the upstream does not hold yet is said in the machine's words, and stays listed''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
      await theMachinesGateHoldsTheChangeSaying(tester, 'plan', 'Add the internal mirror');
      await theUpstreamDoesNotHoldWhatIsMergedYet(tester);
      await theMachineHasTheProjectFrom(tester, 'api', 'git@github.com:acme/api.git');
      await iOpenCentralForges(tester);
      await iChooseTheForge(tester, 'github.com');
      await iLookAtTheChangesWaitingAt(tester, 'acme/api');
      await iReviewTheChange(tester, 'plan');
      await iMergeTheChangeSigned(tester, 'plan');
      await itSays(tester, 'push the merge first');
      await theChangeIsStillListed(tester, 'plan');
    });
    testWidgets('''the forges are a place of their own, after the machines, each opened to its repositories''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
      await theMachineHasTheProjectFrom(tester, 'checkout', 'git@github.com:acme/api.git');
      await theRailListsInThisOrder(tester, 'Machines, Forges, Projects');
      await iGoToTheForges(tester);
      await itSays(tester, 'Connect a forge');
      await iChooseTheForge(tester, 'github.com');
      await theForgesRepositoryIsListed(tester, 'acme/api');
      await theRepositoryIsWorkedOnOn(tester, 'acme/api', 'this machine');
    });
    testWidgets('''a repository is worked on in the Default project from its card''', (tester) async {
      await bddSetUp(tester);
      await theMachinesAccountsReachAnd(tester, 'acme/api', 'acme/web');
      await iGoToTheForges(tester);
      await iChooseTheForge(tester, 'github.com');
      await iLookAtTheForgesRepository(tester, 'acme/api');
      await iChooseFromTheCardOf(tester, 'default-add', 'acme/api');
      await defaultHoldsAt(tester, 'api', 'https://github.com/acme/api.git');
    });
  });
}
