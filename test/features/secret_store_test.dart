// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_show_the_vault.dart';
import './step/it_lists_the_credential.dart';
import './step/it_says.dart';
import './step/nothing_was_done_to_the_store.dart';
import './step/i_open_the_credential.dart';
import './step/two_running_tasks_still_hold_what_they_read.dart';
import './step/i_shut_the_store.dart';
import './step/the_store_was_already_shut.dart';
import './step/the_store_is_shut.dart';
import './step/it_does_not_list_any_credential.dart';
import './step/the_store_is_open_and_holds_nothing.dart';
import './step/the_menu_of_the_vault_says.dart';
import './step/reading_the_store_is_slow.dart';
import './step/i_ask_about_the_store_twice.dart';
import './step/the_newer_answer_is_the_one_on_screen.dart';
import './step/the_machine_is_reached_over_ssh_as.dart';
import './step/i_open_it_here_with_its_passphrase.dart';
import './step/a_terminal_runs_on_the_machine.dart';
import './step/the_unlock_terminal_ends_and_is_put_away.dart';
import './step/the_machine_is_asked_again_whether_the_store_is_open.dart';
import './step/i_open_the_store_from_the_machines_page.dart';
import './step/the_machine_is_a_socket_somebody_else_forwards.dart';
import './step/i_open_the_command_finder.dart';
import './step/the_command_is_unavailable_because.dart';
import './step/the_machine_has_no_store_yet.dart';
import './step/i_choose_the_command.dart';
import './step/the_command_is_offered_as_unavailable.dart';
import './step/it_does_not_say.dart';
import './step/the_machines_page_says_of_its_vault.dart';
import './step/i_make_it_here_with_a_passphrase.dart';
import './step/the_store_holds_with_the_setting_as.dart';

void main() {
  group('''Seeing and shutting the secret store, without showing a value''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''what the store holds is visible without doing anything to it''', (tester) async {
      await bddSetUp(tester);
      await iShowTheVault(tester);
      await itListsTheCredential(tester, 'a-provider');
      await itSays(tester, 'open · 1 entry');
      await nothingWasDoneToTheStore(tester);
    });
    testWidgets('''a value is never shown, only that something is there''', (tester) async {
      await bddSetUp(tester);
      await iShowTheVault(tester);
      await iOpenTheCredential(tester, 'a-provider');
      await itSays(tester, 'API key');
      await itSays(tester, 'not recorded: a plain entry has no description');
    });
    testWidgets('''shutting it says what locking could not reach''', (tester) async {
      await bddSetUp(tester);
      await twoRunningTasksStillHoldWhatTheyRead(tester);
      await iShowTheVault(tester);
      await iShutTheStore(tester);
      await itSays(tester, 'The vault is shut.');
      await itSays(tester, '2 running tasks still hold what they read at start');
    });
    testWidgets('''a store that was already shut says so rather than claiming it did something''', (tester) async {
      await bddSetUp(tester);
      await theStoreWasAlreadyShut(tester);
      await iShowTheVault(tester);
      await iShutTheStore(tester);
      await itSays(tester, 'The vault was already shut.');
    });
    testWidgets('''a shut store is not an empty one''', (tester) async {
      await bddSetUp(tester);
      await theStoreIsShut(tester);
      await iShowTheVault(tester);
      await itSays(tester, 'Entries without a description are listed once it is open.');
      await itDoesNotListAnyCredential(tester);
    });
    testWidgets('''an open store holding nothing says that, as a state''', (tester) async {
      await bddSetUp(tester);
      await theStoreIsOpenAndHoldsNothing(tester);
      await iShowTheVault(tester);
      await itSays(tester, 'It is open and holds nothing.');
    });
    testWidgets('''the vault's menu says how its passphrase is changed at the machine''', (tester) async {
      await bddSetUp(tester);
      await iShowTheVault(tester);
      await theMenuOfTheVaultSays(tester, '`porelo vault passphrase` at the machine changes its passphrase');
    });
    testWidgets('''a slow answer never lands on top of a newer one''', (tester) async {
      await bddSetUp(tester);
      await readingTheStoreIsSlow(tester);
      await iAskAboutTheStoreTwice(tester);
      await theNewerAnswerIsTheOneOnScreen(tester);
    });
    testWidgets('''a shut store is opened by its passphrase in a terminal on the machine, then asked again''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theStoreIsShut(tester);
      await theMachineIsReachedOverSshAs(tester, 'alice@vm');
      await iShowTheVault(tester);
      await iOpenItHereWithItsPassphrase(tester);
      await aTerminalRunsOnTheMachine(tester, 'ssh -t alice@vm porelo vault unlock');
      await theUnlockTerminalEndsAndIsPutAway(tester);
      await theMachineIsAskedAgainWhetherTheStoreIsOpen(tester);
    });
    testWidgets(
      '''a shut store on a device that is not enrolled is opened from the machine's page by its passphrase''',
      (tester) async {
        await bddSetUp(tester);
        await theStoreIsShut(tester);
        await theMachineIsReachedOverSshAs(tester, 'alice@vm');
        await iOpenTheStoreFromTheMachinesPage(tester);
        await aTerminalRunsOnTheMachine(tester, 'ssh -t alice@vm porelo vault unlock');
      },
    );
    testWidgets('''a machine whose socket somebody else forwards is not offered a terminal to open it''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theStoreIsShut(tester);
      await theMachineIsASocketSomebodyElseForwards(tester);
      await iOpenTheCommandFinder(tester);
      await theCommandIsUnavailableBecause(
        tester,
        'Open the vault with its passphrase, in a terminal',
        'forwarded by somebody else',
      );
    });
    testWidgets('''this machine's own daemon is opened by its own porelo, here''', (tester) async {
      await bddSetUp(tester);
      await theStoreIsShut(tester);
      await iShowTheVault(tester);
      await iOpenItHereWithItsPassphrase(tester);
      await aTerminalRunsOnTheMachine(tester, 'porelo vault unlock');
    });
    testWidgets('''a machine with no store is offered to make one on its page, in a terminal there''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsReachedOverSshAs(tester, 'alice@vm');
      await theMachineHasNoStoreYet(tester);
      await iOpenTheStoreFromTheMachinesPage(tester);
      await aTerminalRunsOnTheMachine(tester, 'ssh -t alice@vm porelo vault init');
    });
    testWidgets('''a machine with no store makes it from the finder, in a terminal there''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsReachedOverSshAs(tester, 'alice@vm');
      await theMachineHasNoStoreYet(tester);
      await iChooseTheCommand(tester, 'Make the vault, in a terminal');
      await aTerminalRunsOnTheMachine(tester, 'ssh -t alice@vm porelo vault init');
    });
    testWidgets('''a machine with a store offers no second one''', (tester) async {
      await bddSetUp(tester);
      await iOpenTheCommandFinder(tester);
      await theCommandIsOfferedAsUnavailable(tester, 'Make the vault, in a terminal');
    });
    testWidgets('''a machine with no store does not say one is open and empty''', (tester) async {
      await bddSetUp(tester);
      await theMachineHasNoStoreYet(tester);
      await iShowTheVault(tester);
      await itSays(tester, 'There is no vault yet');
      await itDoesNotSay(tester, 'It is open and holds nothing');
      await theMachinesPageSaysOfItsVault(tester, 'None');
    });
    testWidgets('''the store's own view makes one where there is none, and asks the machine afterwards''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachineHasNoStoreYet(tester);
      await iShowTheVault(tester);
      await iMakeItHereWithAPassphrase(tester);
      await aTerminalRunsOnTheMachine(tester, 'porelo vault init');
      await theUnlockTerminalEndsAndIsPutAway(tester);
      await theMachineIsAskedAgainWhetherTheStoreIsOpen(tester);
    });
    testWidgets('''an entry's settings are shown whole beside it''', (tester) async {
      await bddSetUp(tester);
      await theStoreHoldsWithTheSettingAs(tester, 'f56-api', 'token_url', 'https://auth.example.com/token');
      await iShowTheVault(tester);
      await iOpenTheCredential(tester, 'f56-api');
      await itSays(tester, 'token_url');
      await itSays(tester, 'https://auth.example.com/token');
    });
  });
}
