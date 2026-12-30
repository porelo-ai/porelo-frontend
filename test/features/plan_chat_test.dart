// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/work_in_has_the_conversation.dart';
import './step/the_app_is_running.dart';
import './step/i_open_the_menu_of_the_tile.dart';
import './step/the_menu_holds.dart';
import './step/the_menu_does_not_hold.dart';

void main() {
  group('''a chat opens from the work that talks in it''', () {
    testWidgets('''work in a plan offers its plan's chat''', (tester) async {
      await aBackendWithWorkOnIt(tester);
      await workInHasTheConversation(tester, 'porelo-checkout-planned', 'checkout', 'plan-1');
      await theAppIsRunning(tester);
      await iOpenTheMenuOfTheTile(tester, 'porelo-checkout-planned');
      await theMenuHolds(tester, "Open its plan's chat");
    });
    testWidgets('''work in a chat of another name offers that chat''', (tester) async {
      await aBackendWithWorkOnIt(tester);
      await workInHasTheConversation(tester, 'porelo-checkout-alone', 'checkout', 'talk');
      await theAppIsRunning(tester);
      await iOpenTheMenuOfTheTile(tester, 'porelo-checkout-alone');
      await theMenuHolds(tester, 'Open chat');
      await theMenuDoesNotHold(tester, "Open its plan's chat");
    });
    testWidgets('''work that stands alone offers none''', (tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iOpenTheMenuOfTheTile(tester, 'porelo-checkout-migrate');
      await theMenuDoesNotHold(tester, "Open its plan's chat");
      await theMenuDoesNotHold(tester, 'Open chat');
    });
  });
}
