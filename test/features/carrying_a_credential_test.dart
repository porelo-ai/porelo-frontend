// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/a_host_that_carries_credentials.dart';
import './step/i_switch_to_the_machine.dart';
import './step/i_show_what_this_machine_can_authenticate_against.dart';
import './step/the_vault_here_holds_of_kind.dart';
import './step/it_says.dart';
import './step/i_open_the_provider.dart';
import './step/i_import_from_this_computer.dart';
import './step/i_pick_to_carry.dart';
import './step/i_press.dart';
import './step/the_carry_says.dart';
import './step/the_host_holds_of_kind.dart';
import './step/the_agent_here_is_signed_in_to_as.dart';
import './step/this_computer_sealed_what_holds_for.dart';
import './step/the_agent_here_now_holds_only_for.dart';
import './step/it_does_not_say.dart';
import './step/the_host_already_holds_of_kind.dart';
import './step/the_hosts_api_key_for_is.dart';

void main() {
  group('''Carrying a credential from this computer to a host''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await aHostThatCarriesCredentials(tester, 'elsewhere');
      await iSwitchToTheMachine(tester, 'elsewhere');
      await iShowWhatThisMachineCanAuthenticateAgainst(tester);
    }

    testWidgets(
      '''the API key the vault here keeps for a provider is carried, and the host reads its provider as authenticated''',
      (tester) async {
        await bddSetUp(tester);
        await theVaultHereHoldsOfKind(tester, 'other-provider', 'api-key');
        await itSays(tester, 'other-provider · not authenticated');
        await iOpenTheProvider(tester, 'Another Provider');
        await iImportFromThisComputer(tester, 'other-provider');
        await iPickToCarry(tester, 'vault other-provider-api-key');
        await iPress(tester, 'Carry to elsewhere');
        await theCarrySays(tester, 'Carried: the host holds it as other-provider');
        await theHostHoldsOfKind(tester, 'other-provider', 'api-key');
        await iPress(tester, 'Close');
        await itSays(tester, 'other-provider · authenticated');
      },
    );
    testWidgets('''the API key is carried also where the vault here keeps a subscription beside it''', (tester) async {
      await bddSetUp(tester);
      await theVaultHereHoldsOfKind(tester, 'other-provider', 'oauth');
      await theVaultHereHoldsOfKind(tester, 'other-provider', 'api-key');
      await iOpenTheProvider(tester, 'Another Provider');
      await iImportFromThisComputer(tester, 'other-provider');
      await iPickToCarry(tester, 'vault other-provider-api-key');
      await iPress(tester, 'Carry to elsewhere');
      await theCarrySays(tester, 'Carried: the host holds it as other-provider');
      await theHostHoldsOfKind(tester, 'other-provider', 'api-key');
    });
    testWidgets('''the API key an agent here holds is carried, and the host reads its provider as authenticated''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theAgentHereIsSignedInToAs(tester, 'an-agent', 'other-provider', 'api-key');
      await itSays(tester, 'other-provider · not authenticated');
      await iOpenTheProvider(tester, 'Another Provider');
      await iImportFromThisComputer(tester, 'other-provider');
      await iPickToCarry(tester, 'agent an-agent');
      await iPress(tester, 'Carry to elsewhere');
      await theCarrySays(tester, 'Carried: the host holds it as other-provider');
      await thisComputerSealedWhatHoldsFor(tester, 'an-agent', 'other-provider');
      await theHostHoldsOfKind(tester, 'other-provider', 'api-key');
      await iPress(tester, 'Close');
      await itSays(tester, 'other-provider · authenticated');
    });
    testWidgets(
      '''a sign-in that is a subscription by the time it is carried stays here, and says to sign in on the host''',
      (tester) async {
        await bddSetUp(tester);
        await theAgentHereIsSignedInToAs(tester, 'an-agent', 'other-provider', 'api-key');
        await iOpenTheProvider(tester, 'Another Provider');
        await iImportFromThisComputer(tester, 'other-provider');
        await iPickToCarry(tester, 'agent an-agent');
        await theAgentHereNowHoldsOnlyFor(tester, 'an-agent', 'oauth', 'other-provider');
        await iPress(tester, 'Carry to elsewhere');
        await theCarrySays(tester, 'a copy could not be renewed. Sign in on the host instead.');
        await itDoesNotSay(tester, 'SIGN_IN_INSTEAD');
        await iPress(tester, 'Cancel');
        await itSays(tester, 'other-provider · not authenticated');
      },
    );
    testWidgets('''what the host already holds is kept until replacing it is asked for''', (tester) async {
      await bddSetUp(tester);
      await theHostAlreadyHoldsOfKind(tester, 'other-provider', 'api-key');
      await theVaultHereHoldsOfKind(tester, 'other-provider', 'api-key');
      await iOpenTheProvider(tester, 'Another Provider');
      await iImportFromThisComputer(tester, 'other-provider');
      await iPickToCarry(tester, 'vault other-provider-api-key');
      await iPress(tester, 'Carry to elsewhere');
      await theCarrySays(tester, 'The host already holds other-provider and kept it');
      await theHostsApiKeyForIs(tester, 'other-provider', 'its own');
      await iPress(tester, 'Replace it on the host');
      await theCarrySays(tester, 'Carried: the host holds it as other-provider');
      await theHostsApiKeyForIs(tester, 'other-provider', 'the one carried');
    });
  });
}
