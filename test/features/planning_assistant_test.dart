// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@Tags(['linux'])
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_planning.dart';
import './step/the_app_is_running.dart';
import './step/i_open_the_planning_board.dart';
import './step/the_work_rules_offer_the_agents_and.dart';
import './step/i_tell_the_assistant.dart';
import './step/i_start_the_assistant_with_the_agent.dart';
import './step/the_planner_was_asked_for_the_assistant_with_the_agent.dart';
import './step/the_window_asked_its_machine_to_start_no_ordered_task.dart';
import './step/the_session_is_not_on_screen.dart';
import './step/i_open_the_assistants_terminal_from_the_board.dart';
import './step/the_session_of_the_assistant_is_on_screen.dart';
import './step/i_turn_the_assistant_away.dart';
import './step/no_assistant_is_started.dart';
import './step/no_notice_says_a_start_was_refused.dart';
import './step/the_project_file_lacks_the_line.dart';
import './step/i_press_start_assistant.dart';
import './step/the_wizard_shows_the_line_and_asks_nothing_yet.dart';
import './step/the_planners_assistant_start_is_refused_as_saying.dart';
import './step/the_planning_board_says_once.dart';
import './step/the_planner_holds_the_assistants_start_because.dart';

void main() {
  group('''Start an assistant from the planning board''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithPlanning(tester);
      await theAppIsRunning(tester);
      await iOpenThePlanningBoard(tester);
      await theWorkRulesOfferTheAgentsAnd(tester, 'an-agent', 'other-agent');
    }

    testWidgets(
      '''The person says what to do and picks the agent, and opens the assistant's terminal once it is ready''',
      (tester) async {
        await bddSetUp(tester);
        await iTellTheAssistant(tester, 'Put the three stories about the login together');
        await iStartTheAssistantWithTheAgent(tester, 'other-agent');
        await thePlannerWasAskedForTheAssistantWithTheAgent(tester, 'other-agent');
        await theWindowAskedItsMachineToStartNoOrderedTask(tester);
        await theSessionIsNotOnScreen(tester);
        await iOpenTheAssistantsTerminalFromTheBoard(tester);
        await theSessionOfTheAssistantIsOnScreen(tester);
      },
    );
    testWidgets('''Turning the assistant away starts nothing''', (tester) async {
      await bddSetUp(tester);
      await iTellTheAssistant(tester, 'Put the three stories about the login together');
      await iTurnTheAssistantAway(tester);
      await noAssistantIsStarted(tester);
      await noNoticeSaysAStartWasRefused(tester);
    });
    testWidgets('''A project file that lacks lines shows them first, and nothing is started''', (tester) async {
      await bddSetUp(tester);
      await theProjectFileLacksTheLine(tester, 'signed: true');
      await iPressStartAssistant(tester);
      await theWizardShowsTheLineAndAsksNothingYet(tester, 'signed: true');
      await noAssistantIsStarted(tester);
    });
    testWidgets(
      '''An assistant Porelo refuses to start is said on the board in the planner's words and opens no session''',
      (tester) async {
        await bddSetUp(tester);
        await thePlannersAssistantStartIsRefusedAsSaying(
          tester,
          'NoCertifiedKey',
          'Porelo has no certified key left for this start.',
        );
        await iTellTheAssistant(tester, 'Put the three stories about the login together');
        await iStartTheAssistantWithTheAgent(tester, 'other-agent');
        await thePlanningBoardSaysOnce(tester, 'Porelo has no certified key left for this start.');
        await theSessionIsNotOnScreen(tester);
      },
    );
    testWidgets(
      '''An assistant held for a locked vault is said on the board with what lifts the hold, and opens no session''',
      (tester) async {
        await bddSetUp(tester);
        await thePlannerHoldsTheAssistantsStartBecause(tester, 'the Porelo-Vault is locked');
        await iTellTheAssistant(tester, 'Put the three stories about the login together');
        await iStartTheAssistantWithTheAgent(tester, 'other-agent');
        await thePlanningBoardSaysOnce(tester, 'the Porelo-Vault is locked. Unlock it in Porelo.');
        await theSessionIsNotOnScreen(tester);
      },
    );
    testWidgets('''An assistant held while Porelo holds the starts is said on the board, and opens no session''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await thePlannerHoldsTheAssistantsStartBecause(tester, 'Porelo holds the starts');
      await iTellTheAssistant(tester, 'Put the three stories about the login together');
      await iStartTheAssistantWithTheAgent(tester, 'other-agent');
      await thePlanningBoardSaysOnce(tester, 'Porelo holds the starts on this machine. Lift the hold in Porelo.');
      await theSessionIsNotOnScreen(tester);
    });
    testWidgets(
      '''An assistant that waits for a function this machine lacks is said on the board, and opens no session''',
      (tester) async {
        await bddSetUp(tester);
        await thePlannerHoldsTheAssistantsStartBecause(tester, 'this machine offers no gate');
        await iTellTheAssistant(tester, 'Put the three stories about the login together');
        await iStartTheAssistantWithTheAgent(tester, 'other-agent');
        await thePlanningBoardSaysOnce(tester, "this machine's Porelo does not offer Gate.");
        await theSessionIsNotOnScreen(tester);
      },
    );
  });
}
