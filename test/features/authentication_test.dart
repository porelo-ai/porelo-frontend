// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_show_what_this_machine_can_authenticate_against.dart';
import './step/it_says.dart';
import './step/i_open_the_provider.dart';
import './step/the_command_to_store_one_is.dart';
import './step/the_store_cannot_be_read.dart';
import './step/the_agent_holds_an_api_key_for.dart';
import './step/the_import_button_says.dart';
import './step/i_import_what_the_agent_already_has.dart';
import './step/the_provider_says.dart';
import './step/no_secret_crossed_the_socket.dart';
import './step/importing_will_find_nothing.dart';
import './step/importing_will_be_refused.dart';
import './step/it_does_not_say.dart';
import './step/importing_will_find_the_store_shut.dart';

void main() {
  group('''Which providers a machine is authenticated against''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''what a machine can authenticate against is listed with what each one is''', (tester) async {
      await bddSetUp(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await itSays(tester, 'A Provider');
      await itSays(tester, 'Another Provider');
      await iOpenTheProvider(tester, 'A Provider');
      await itSays(tester, 'api.example.test');
    });
    testWidgets('''which are authenticated and which are not is stated''', (tester) async {
      await bddSetUp(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await itSays(tester, 'a-provider · authenticated');
      await itSays(tester, 'other-provider · not authenticated');
    });
    testWidgets('''where a credential belongs is taken from the machine, never worked out here''', (tester) async {
      await bddSetUp(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await iOpenTheProvider(tester, 'Another Provider');
      await itSays(tester, 'other-provider');
      await theCommandToStoreOneIs(tester, 'porelo vault put other-provider --type oauth');
    });
    testWidgets('''nothing here asks for a secret, and it says where one is typed instead''', (tester) async {
      await bddSetUp(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await itSays(tester, 'You type a password or a token in a terminal on the machine, never on this page.');
    });
    testWidgets('''a shut store says it cannot tell, rather than showing everything as unauthenticated''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theStoreCannotBeRead(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await itSays(tester, 'cannot say while the vault is shut');
      await itSays(tester, 'That is not the same as none of them being');
    });
    testWidgets('''what an agent already holds there is imported without a secret crossing''', (tester) async {
      await bddSetUp(tester);
      await theAgentHoldsAnApiKeyFor(tester, 'an-agent', 'a-provider');
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await iOpenTheProvider(tester, 'A Provider');
      await theImportButtonSays(tester, 'has on this computer');
      await iImportWhatTheAgentAlreadyHas(tester);
      await theProviderSays(tester, 'a-provider', 'Stored as a-provider: 51 characters');
      await noSecretCrossedTheSocket(tester);
    }, tags: ['linux']);
    testWidgets('''nothing to import is a sentence with a next step, never a failure''', (tester) async {
      await bddSetUp(tester);
      await theAgentHoldsAnApiKeyFor(tester, 'an-agent', 'a-provider');
      await importingWillFindNothing(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await iOpenTheProvider(tester, 'A Provider');
      await iImportWhatTheAgentAlreadyHas(tester);
      await theProviderSays(tester, 'a-provider', 'nobody has logged in with it on that machine yet');
      await theProviderSays(tester, 'a-provider', 'Logging in there is the next step');
    });
    testWidgets('''a refused import is said at its button, and the providers stay read''', (tester) async {
      await bddSetUp(tester);
      await theAgentHoldsAnApiKeyFor(tester, 'an-agent', 'a-provider');
      await importingWillBeRefused(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await iOpenTheProvider(tester, 'A Provider');
      await iImportWhatTheAgentAlreadyHas(tester);
      await theProviderSays(tester, 'a-provider', 'The import was refused');
      await itDoesNotSay(tester, 'providers not read');
    });
    testWidgets('''a shut store is not drawn as a missing credential''', (tester) async {
      await bddSetUp(tester);
      await theAgentHoldsAnApiKeyFor(tester, 'an-agent', 'a-provider');
      await importingWillFindTheStoreShut(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await iOpenTheProvider(tester, 'A Provider');
      await iImportWhatTheAgentAlreadyHas(tester);
      await theProviderSays(tester, 'a-provider', 'The vault is shut, so nothing here can say whether it holds one');
    });
    testWidgets('''where a provider has more than one way in, what differs is said''', (tester) async {
      await bddSetUp(tester);
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
      await iOpenTheProvider(tester, 'Another Provider');
      await itSays(tester, 'A key and a subscription token are stored differently');
      await itSays(tester, 'the agent’s own login, on the machine');
    });
  });
}
