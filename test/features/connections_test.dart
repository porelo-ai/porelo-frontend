// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/the_store_is_shut.dart';
import './step/the_machine_holds_for_as_a_key_in_the_vault.dart';
import './step/the_machine_holds_for_as_a_token_in_a_file.dart';
import './step/i_choose_the_command.dart';
import './step/i_open_the_credential.dart';
import './step/it_says.dart';
import './step/the_credential_is_marked_not_protected.dart';
import './step/the_credential_is_not_marked_not_protected.dart';
import './step/the_connections_of_the_machine_are_open.dart';
import './step/i_add_a_connection_to.dart';
import './step/going_on_is_not_offered_yet.dart';
import './step/the_dialog_shows_its_scrollbar_and_its_first_label_whole.dart';
import './step/the_dialog_offers.dart';
import './step/the_dialog_does_not_offer.dart';
import './step/i_choose_it_to_be.dart';
import './step/going_on_is_offered.dart';
import './step/no_two_fields_of_the_dialog_overlap.dart';
import './step/i_go_on.dart';
import './step/i_choose.dart';
import './step/nothing_was_declared.dart';
import './step/i_add_it.dart';
import './step/it_was_declared_as_for_kept_in.dart';
import './step/a_terminal_runs_on_the_machine.dart';
import './step/this_computer_has_the_key.dart';
import './step/the_file_dialog_will_answer_with_the_key.dart';
import './step/i_fill_the_key_from_a_file.dart';
import './step/the_machine_was_given_a_key_by.dart';
import './step/the_status_line_mentions.dart';
import './step/the_private_key_field_is_empty.dart';
import './step/nothing_was_given_to_the_machine.dart';
import './step/i_paste_the_private_key.dart';
import './step/what_a_walk_writes_down_does_not_hold.dart';
import './step/the_is_blanked_in_a_walks_picture.dart';
import './step/the_wizard_is_at_step.dart';
import './step/i_paste_a_private_key.dart';
import './step/i_go_back.dart';
import './step/the_machine_has_the_key.dart';
import './step/the_machine_has_only_the_public_half_of.dart';
import './step/it_was_declared_with_the_key.dart';
import './step/it_was_declared_into_the_vault_from_the_file.dart';
import './step/the_machine_ran_with_nothing_on_its_standard_input.dart';
import './step/the_forge_says_logs_in_as.dart';
import './step/the_machine_cannot_list_its_keys.dart';
import './step/it_is_kept_in_the_file_on_the_machine.dart';
import './step/i_name_the_variable.dart';
import './step/adding_it_is_not_offered_yet.dart';
import './step/the_machine_has_the_variable.dart';
import './step/the_machine_answers_each_check_only_when_told.dart';
import './step/the_machine_answers_the_later_check_then_the_earlier_one.dart';
import './step/i_name_the_user.dart';
import './step/the_machine_has_no_store_yet.dart';
import './step/the_machine_is_reached_over_ssh_as.dart';
import './step/i_make_the_vault_from_the_check.dart';
import './step/the_unlock_terminal_ends_and_is_put_away.dart';
import './step/the_machine_was_asked_again_whether_it_would_work.dart';
import './step/i_open_the_vault_from_the_check.dart';
import './step/adding_a_connection_is_offered.dart';
import './step/removing_stands_in_the_menu_of.dart';
import './step/i_begin_removing_the_credential.dart';
import './step/no_secret_was_asked_to_go.dart';
import './step/i_remove_the_credential.dart';
import './step/the_secret_was_asked_to_go.dart';
import './step/the_machine_refuses_to_delete_a_secret_with.dart';
import './step/it_does_not_say.dart';
import './step/the_machine_deletes_secrets_again.dart';
import './step/i_delete_the_secret_that_was_left.dart';
import './step/storing_on_the_machine_will_fail.dart';
import './step/the_way_to_store_it_is_still_offered.dart';
import './step/nothing_pasted_is_left_on_screen.dart';
import './step/i_paste_and_send_it.dart';
import './step/the_way_to_store_it_says.dart';
import './step/the_machine_declares_the_destination_at.dart';
import './step/the_machine_is_slow_to_answer.dart';
import './step/it_shows_that_it_is_reading.dart';
import './step/the_machine_has_answered.dart';
import './step/it_no_longer_shows_that_it_is_reading.dart';

void main() {
  group('''How a machine connects out, and giving it a credential''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''connections are listed with the vault shut, one outside it marked not protected''', (tester) async {
      await bddSetUp(tester);
      await theStoreIsShut(tester);
      await theMachineHoldsForAsAKeyInTheVault(tester, 'key-github', 'ssh://github.com');
      await theMachineHoldsForAsATokenInAFile(tester, 'token-gitlab', 'https://gitlab.example/acme/');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iOpenTheCredential(tester, 'key-github');
      await itSays(tester, 'ssh://github.com');
      await itSays(tester, 'while it is locked, nothing says whether the secret is there');
      await theCredentialIsMarkedNotProtected(tester, 'token-gitlab');
      await theCredentialIsNotMarkedNotProtected(tester, 'key-github');
    });
    testWidgets('''the command finder opens the connections of the machine''', (tester) async {
      await bddSetUp(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await theConnectionsOfTheMachineAreOpen(tester);
    });
    testWidgets('''what a credential is, is chosen and never read off its address''', (tester) async {
      await bddSetUp(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await goingOnIsNotOfferedYet(tester);
      await theDialogShowsItsScrollbarAndItsFirstLabelWhole(tester);
      await theDialogOffers(tester, 'A token');
      await theDialogDoesNotOffer(tester, 'An OAuth token');
      await iChooseItToBe(tester, 'TOKEN');
      await goingOnIsOffered(tester);
      await noTwoFieldsOfTheDialogOverlap(tester);
    });
    testWidgets('''a token in the vault is typed into a terminal on the machine, after the check''', (tester) async {
      await bddSetUp(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await iChooseItToBe(tester, 'TOKEN');
      await iGoOn(tester);
      await iChoose(tester, 'I type it into a terminal; it goes into the vault');
      await itSays(tester, 'a terminal opens where you type it');
      await iGoOn(tester);
      await itSays(tester, 'This can be added');
      await nothingWasDeclared(tester);
      await iAddIt(tester);
      await itWasDeclaredAsForKeptIn(tester, 'TOKEN', 'https://gitlab.example/acme/', 'VAULT');
      await aTerminalRunsOnTheMachine(
        tester,
        'porelo credentials declare --id=token-gitlab-example --instance=git@https://gitlab.example/acme/ --holder=PERSON --kind=token',
      );
    });
    testWidgets('''an ssh key of this computer is filled from its file and sent into the vault''', (tester) async {
      await bddSetUp(tester);
      await thisComputerHasTheKey(tester, 'id_work');
      await theFileDialogWillAnswerWithTheKey(tester, 'id_work');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key on this computer, sent into the vault');
      await iFillTheKeyFromAFile(tester);
      await iGoOn(tester);
      await iAddIt(tester);
      await theMachineWasGivenAKeyBy(
        tester,
        'porelo credentials declare --id=ssh-key-gitlab-example --instance=git@ssh://gitlab.example/ --holder=PERSON --kind=ssh-key',
      );
      await theStatusLineMentions(tester, 'is stored on');
    });
    testWidgets('''the public half chosen from this computer is refused before anything is sent''', (tester) async {
      await bddSetUp(tester);
      await thisComputerHasTheKey(tester, 'id_work');
      await theFileDialogWillAnswerWithTheKey(tester, 'id_work.pub');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key on this computer, sent into the vault');
      await iFillTheKeyFromAFile(tester);
      await itSays(tester, 'That is the public half of a key');
      await thePrivateKeyFieldIsEmpty(tester);
      await goingOnIsNotOfferedYet(tester);
      await nothingWasGivenToTheMachine(tester);
    });
    testWidgets('''pasted text that is no key at all is refused, and leaves the field''', (tester) async {
      await bddSetUp(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key on this computer, sent into the vault');
      await iPasteThePrivateKey(tester, 'hunter2');
      await whatAWalkWritesDownDoesNotHold(tester, 'hunter2');
      await theIsBlankedInAWalksPicture(tester, 'connection-private-key');
      await iGoOn(tester);
      await itSays(tester, 'That is not a private key');
      await theWizardIsAtStep(tester, '2');
      await thePrivateKeyFieldIsEmpty(tester);
      await nothingWasDeclared(tester);
    });
    testWidgets('''going back from the check takes the pasted key out of its field''', (tester) async {
      await bddSetUp(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key on this computer, sent into the vault');
      await iPasteAPrivateKey(tester);
      await iGoOn(tester);
      await theWizardIsAtStep(tester, '3');
      await iGoBack(tester);
      await theWizardIsAtStep(tester, '2');
      await thePrivateKeyFieldIsEmpty(tester);
    });
    testWidgets('''a key already on the machine is picked from its list and used where it lies''', (tester) async {
      await bddSetUp(tester);
      await theMachineHasTheKey(tester, '/home/me/.ssh/id_ed25519');
      await theMachineHasOnlyThePublicHalfOf(tester, '/home/me/.ssh/company_key');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key already on the machine');
      await theDialogOffers(tester, '/home/me/.ssh/id_ed25519');
      await theDialogDoesNotOffer(tester, '/home/me/.ssh/company_key');
      await goingOnIsNotOfferedYet(tester);
      await iChoose(tester, '/home/me/.ssh/id_ed25519');
      await itSays(tester, 'me@laptop');
      await iGoOn(tester);
      await iAddIt(tester);
      await itWasDeclaredWithTheKey(tester, '/home/me/.ssh/id_ed25519');
      await itSays(tester, 'Its secret is already where you said');
    });
    testWidgets('''a key already on the machine is copied into the vault by the machine''', (tester) async {
      await bddSetUp(tester);
      await theMachineHasTheKey(tester, '/home/me/.ssh/id_ed25519');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key already on the machine');
      await iChoose(tester, '/home/me/.ssh/id_ed25519');
      await iChoose(tester, 'It is copied into the vault');
      await iGoOn(tester);
      await iAddIt(tester);
      await itWasDeclaredIntoTheVaultFromTheFile(tester, '/home/me/.ssh/id_ed25519');
      await theMachineRanWithNothingOnItsStandardInput(
        tester,
        'porelo credentials declare --id=ssh-key-gitlab-example --instance=git@ssh://gitlab.example/ --holder=PERSON --kind=ssh-key --from-file=/home/me/.ssh/id_ed25519',
      );
    });
    testWidgets('''the check says who a key logs in as''', (tester) async {
      await bddSetUp(tester);
      await theMachineHasTheKey(tester, '/home/me/.ssh/id_ed25519');
      await theForgeSaysLogsInAs(tester, '/home/me/.ssh/id_ed25519', 'Hi fuinorg/utils4j!');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://github.com/');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key already on the machine');
      await iChoose(tester, '/home/me/.ssh/id_ed25519');
      await iGoOn(tester);
      await itSays(tester, 'Hi fuinorg/utils4j!');
    });
    testWidgets('''a machine without a private key says so, rather than showing an empty list''', (tester) async {
      await bddSetUp(tester);
      await theMachineHasOnlyThePublicHalfOf(tester, '/home/me/.ssh/company_key');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key already on the machine');
      await itSays(tester, 'This machine has no private key');
      await goingOnIsNotOfferedYet(tester);
    });
    testWidgets('''a machine that cannot list its keys takes a typed path, never its public half''', (tester) async {
      await bddSetUp(tester);
      await theMachineCannotListItsKeys(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await itIsKeptInTheFileOnTheMachine(tester, '/home/me/.ssh/id_work.pub');
      await itSays(tester, 'cannot list its keys yet, so its path is typed');
      await itSays(tester, 'That is the public half');
      await goingOnIsNotOfferedYet(tester);
    });
    testWidgets('''a public half typed with a space after it is still the public half''', (tester) async {
      await bddSetUp(tester);
      await theMachineCannotListItsKeys(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await itIsKeptInTheFileOnTheMachine(tester, '/home/me/.ssh/id_work.pub ');
      await itSays(tester, 'That is the public half');
      await goingOnIsNotOfferedYet(tester);
    });
    testWidgets('''a variable the machine does not have is refused by the check''', (tester) async {
      await bddSetUp(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await iChooseItToBe(tester, 'TOKEN');
      await iGoOn(tester);
      await iChoose(tester, 'An environment variable on the machine');
      await iNameTheVariable(tester, 'GITLAB_TOKEN');
      await iGoOn(tester);
      await itSays(tester, 'This cannot be added yet');
      await addingItIsNotOfferedYet(tester);
    });
    testWidgets('''an answer to an earlier check never replaces the answer to the one on screen''', (tester) async {
      await bddSetUp(tester);
      await theMachineHasTheVariable(tester, 'GITLAB_PASSWORD');
      await theMachineAnswersEachCheckOnlyWhenTold(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await iChooseItToBe(tester, 'TOKEN');
      await iGoOn(tester);
      await iChoose(tester, 'An environment variable on the machine');
      await iNameTheVariable(tester, 'GITLAB_TOKEN');
      await iGoOn(tester);
      await iGoBack(tester);
      await iNameTheVariable(tester, 'GITLAB_PASSWORD');
      await iGoOn(tester);
      await theMachineAnswersTheLaterCheckThenTheEarlierOne(tester);
      await iAddIt(tester);
      await itWasDeclaredAsForKeptIn(tester, 'TOKEN', 'https://gitlab.example/acme/', 'ENVIRONMENT');
    });
    testWidgets('''a login and password in the vault have the password typed at the machine''', (tester) async {
      await bddSetUp(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await iChooseItToBe(tester, 'BASIC');
      await iNameTheUser(tester, 'me');
      await iGoOn(tester);
      await iChoose(tester, 'I type the password into a terminal; it goes into the vault');
      await iGoOn(tester);
      await iAddIt(tester);
      await aTerminalRunsOnTheMachine(
        tester,
        'porelo credentials declare --id=basic-me-gitlab-example --instance=git@https://gitlab.example/acme/ --holder=PERSON --account=me --kind=basic',
      );
    });
    testWidgets('''an account without a vault is sent to make one, and checked again''', (tester) async {
      await bddSetUp(tester);
      await theMachineHasNoStoreYet(tester);
      await theMachineIsReachedOverSshAs(tester, 'alice@vm');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await iChooseItToBe(tester, 'TOKEN');
      await iGoOn(tester);
      await iChoose(tester, 'I type it into a terminal; it goes into the vault');
      await iGoOn(tester);
      await itSays(tester, 'no vault yet');
      await addingItIsNotOfferedYet(tester);
      await iMakeTheVaultFromTheCheck(tester);
      await aTerminalRunsOnTheMachine(tester, 'ssh -t alice@vm porelo vault init');
      await theUnlockTerminalEndsAndIsPutAway(tester);
      await theMachineWasAskedAgainWhetherItWouldWork(tester);
    });
    testWidgets('''a shut vault is opened from the check, and checked again''', (tester) async {
      await bddSetUp(tester);
      await theStoreIsShut(tester);
      await theMachineIsReachedOverSshAs(tester, 'alice@vm');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await iChooseItToBe(tester, 'TOKEN');
      await iGoOn(tester);
      await iChoose(tester, 'I type it into a terminal; it goes into the vault');
      await iGoOn(tester);
      await itSays(tester, 'the vault is shut');
      await iOpenTheVaultFromTheCheck(tester);
      await aTerminalRunsOnTheMachine(tester, 'ssh -t alice@vm porelo vault unlock');
      await theUnlockTerminalEndsAndIsPutAway(tester);
      await theMachineWasAskedAgainWhetherItWouldWork(tester);
    });
    testWidgets('''leaving the wizard declares nothing''', (tester) async {
      await bddSetUp(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await iChooseItToBe(tester, 'TOKEN');
      await iGoOn(tester);
      await iChoose(tester, 'I type it into a terminal; it goes into the vault');
      await iGoOn(tester);
      await iChoose(tester, 'Leave it');
      await nothingWasDeclared(tester);
    });
    testWidgets('''adding stands in the view, removing in the menu of its row''', (tester) async {
      await bddSetUp(tester);
      await theMachineHoldsForAsAKeyInTheVault(tester, 'key-github', 'ssh://github.com');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await addingAConnectionIsOffered(tester);
      await removingStandsInTheMenuOf(tester, 'key-github');
      await iAddAConnectionTo(tester, 'https://gitlab.example/acme/');
      await theDialogOffers(tester, 'A token');
    });
    testWidgets('''removing asks first, and says that the secret goes too''', (tester) async {
      await bddSetUp(tester);
      await theMachineHoldsForAsAKeyInTheVault(tester, 'key-github', 'ssh://github.com');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iBeginRemovingTheCredential(tester, 'key-github');
      await itSays(tester, 'Remove key-github?');
      await itSays(tester, 'its secret is deleted from the vault. This cannot be undone.');
      await noSecretWasAskedToGo(tester);
    });
    testWidgets('''removing a credential of the vault takes its secret with it''', (tester) async {
      await bddSetUp(tester);
      await theMachineHoldsForAsAKeyInTheVault(tester, 'key-github', 'ssh://github.com');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iRemoveTheCredential(tester, 'key-github');
      await itSays(tester, 'Removed key-github. Its secret is deleted from the vault.');
      await theSecretWasAskedToGo(tester, 'credential/key-github');
    });
    testWidgets('''a secret that could not be deleted is said to lie there still, and can be tried again''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachineHoldsForAsAKeyInTheVault(tester, 'key-github', 'ssh://github.com');
      await theMachineRefusesToDeleteASecretWith(tester, 'GRANTED');
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iRemoveTheCredential(tester, 'key-github');
      await itSays(tester, 'Porelo no longer uses key-github, but its secret still lies in the vault.');
      await itSays(tester, 'porelo vault remove credential/key-github');
      await itDoesNotSay(tester, 'Removed key-github');
      await theMachineDeletesSecretsAgain(tester);
      await iDeleteTheSecretThatWasLeft(tester);
      await itSays(tester, 'Removed key-github. Its secret is deleted from the vault.');
    });
    testWidgets('''a key that could not be stored leaves the way to try again''', (tester) async {
      await bddSetUp(tester);
      await storingOnTheMachineWillFail(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key on this computer, sent into the vault');
      await iPasteAPrivateKey(tester);
      await iGoOn(tester);
      await iAddIt(tester);
      await theStatusLineMentions(tester, 'Storing the key did not work');
      await theWayToStoreItIsStillOffered(tester);
      await nothingPastedIsLeftOnScreen(tester);
    });
    testWidgets('''trying again with a public half is refused beside the way to try again''', (tester) async {
      await bddSetUp(tester);
      await storingOnTheMachineWillFail(tester);
      await iChooseTheCommand(tester, 'Connections — how this machine connects out');
      await iAddAConnectionTo(tester, 'ssh://gitlab.example');
      await iChooseItToBe(tester, 'SSH_KEY');
      await iGoOn(tester);
      await iChoose(tester, 'A key on this computer, sent into the vault');
      await iPasteAPrivateKey(tester);
      await iGoOn(tester);
      await iAddIt(tester);
      await iPasteAndSendIt(tester, 'ssh-ed25519 AAAAC3Nza me@work');
      await theWayToStoreItSays(tester, 'That is the public half of a key');
      await nothingPastedIsLeftOnScreen(tester);
      await theIsBlankedInAWalksPicture(tester, 'store-paste');
    });
    testWidgets(
      '''while the machine is asked, the destinations card on the credentials page says what is being read''',
      (tester) async {
        await bddSetUp(tester);
        await theMachineDeclaresTheDestinationAt(tester, 'weather', 'https://api.weather.example/v1');
        await theMachineIsSlowToAnswer(tester);
        await iChooseTheCommand(tester, 'Connections — how this machine connects out');
        await itShowsThatItIsReading(tester, 'which destinations this machine declares');
        await theMachineHasAnswered(tester);
        await itNoLongerShowsThatItIsReading(tester);
        await itSays(tester, 'weather');
      },
    );
  });
}
