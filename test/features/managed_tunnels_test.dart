// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/the_machine_is_added_reached_over_ssh_as.dart';
import './step/the_forward_was_raised_for.dart';
import './step/the_machine_says_the_forward_is_raised_here.dart';
import './step/i_watch_another_machine_called.dart';
import './step/nothing_was_raised_for.dart';
import './step/the_machine_does_not_say_the_forward_is_raised_here.dart';
import './step/raising_a_forward_will_fail_with.dart';
import './step/the_machine_says.dart';
import './step/nothing_answers_on_that_machine.dart';
import './step/i_switch_to_the_machine.dart';
import './step/i_ask_to_start_porelo_on_this_machine.dart';
import './step/nothing_was_started_on_that_machine.dart';
import './step/i_agree_to_start_it.dart';
import './step/the_machine_was_asked_to_start.dart';
import './step/the_session_recorded.dart';
import './step/the_machine_answers_again.dart';
import './step/i_do_not_agree_to_start_it.dart';
import './step/the_machine_can_answer_again.dart';
import './step/starting_porelo_will_fail_with.dart';
import './step/i_go_to_what_needs_a_person.dart';
import './step/a_failed_operation_waits_saying.dart';
import './step/i_open_the_command_finder.dart';
import './step/the_command_is_unavailable_because.dart';
import './step/i_ask_to_stop_porelo_on_this_machine.dart';
import './step/it_says.dart';
import './step/nothing_was_stopped_on_that_machine.dart';
import './step/i_agree_to_stop_it.dart';
import './step/the_machine_was_asked_to_stop.dart';
import './step/the_machine_no_longer_answers.dart';
import './step/the_command_is_offered.dart';
import './step/i_do_not_agree_to_stop_it.dart';
import './step/i_close_the_interface.dart';
import './step/no_forward_this_interface_raised_is_still_running.dart';
import './step/nothing_was_torn_down_for.dart';
import './step/the_machine_is_reached_through_a_host_entry_this_window_wrote.dart';
import './step/i_ask_to_forget_this_machine.dart';
import './step/i_forget_it.dart';
import './step/the_ssh_config_still_has_the_host.dart';
import './step/i_also_remove_its_host_entry.dart';
import './step/the_ssh_config_no_longer_has_the_host.dart';
import './step/the_ssh_config_as_it_was_before_is_kept.dart';
import './step/the_machine_is_reached_through_a_host_entry_written_by_hand.dart';
import './step/the_machine_is_no_longer_watched.dart';
import './step/the_machine_is_still_watched.dart';
import './step/on_the_machines_page_shows_the_refusal.dart';

void main() {
  group('''Raising and dropping the forward that reaches a machine''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''a machine reached over ssh has its forward raised here''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await theForwardWasRaisedFor(tester, 'the build machine');
      await theMachineSaysTheForwardIsRaisedHere(tester, 'the build machine');
    });
    testWidgets('''a machine whose socket is already forwarded has nothing raised for it''', (tester) async {
      await bddSetUp(tester);
      await iWatchAnotherMachineCalled(tester, 'elsewhere');
      await nothingWasRaisedFor(tester, 'elsewhere');
      await theMachineDoesNotSayTheForwardIsRaisedHere(tester, 'elsewhere');
    });
    testWidgets('''a forward that cannot be raised says what the transport said''', (tester) async {
      await bddSetUp(tester);
      await raisingAForwardWillFailWith(tester, 'Host key verification failed.');
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await theMachineSays(
        tester,
        'the build machine',
        'This computer does not know user@build.example.test’s SSH host key yet, or it changed.',
      );
    });
    testWidgets('''a watched machine that is silent can be started from its menu, once somebody agrees''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await nothingAnswersOnThatMachine(tester);
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await iSwitchToTheMachine(tester, 'the build machine');
      await iAskToStartPoreloOnThisMachine(tester);
      await nothingWasStartedOnThatMachine(tester);
      await iAgreeToStartIt(tester);
      await theMachineWasAskedToStart(tester, 'setsid porelod');
      await theSessionRecorded(tester, 'Start Porelo on user@build.example.test');
      await theMachineAnswersAgain(tester, 'the build machine');
    });
    testWidgets('''a start nobody agreed to runs nothing''', (tester) async {
      await bddSetUp(tester);
      await nothingAnswersOnThatMachine(tester);
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await iSwitchToTheMachine(tester, 'the build machine');
      await iAskToStartPoreloOnThisMachine(tester);
      await iDoNotAgreeToStartIt(tester);
      await nothingWasStartedOnThatMachine(tester);
      await theMachineCanAnswerAgain(tester);
      await theMachineAnswersAgain(tester, 'the build machine');
    });
    testWidgets('''a start that failed waits under what needs a person''', (tester) async {
      await bddSetUp(tester);
      await nothingAnswersOnThatMachine(tester);
      await startingPoreloWillFailWith(tester, 'no porelod is installed there');
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await iSwitchToTheMachine(tester, 'the build machine');
      await iAskToStartPoreloOnThisMachine(tester);
      await iAgreeToStartIt(tester);
      await iGoToWhatNeedsAPerson(tester);
      await aFailedOperationWaitsSaying(tester, 'no porelod is installed there');
    });
    testWidgets('''a machine that answers is offered no start at all''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await iSwitchToTheMachine(tester, 'the build machine');
      await iOpenTheCommandFinder(tester);
      await theCommandIsUnavailableBecause(tester, 'Start Porelo on this machine', 'already answering');
    });
    testWidgets('''a machine somebody else forwards is offered no start, because there is no host''', (tester) async {
      await bddSetUp(tester);
      await iWatchAnotherMachineCalled(tester, 'elsewhere');
      await iSwitchToTheMachine(tester, 'elsewhere');
      await iOpenTheCommandFinder(tester);
      await theCommandIsUnavailableBecause(tester, 'Start Porelo on this machine', 'somebody else');
    });
    testWidgets('''a machine that answers can be stopped from its menu, told first what stopping costs''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await iSwitchToTheMachine(tester, 'the build machine');
      await iAskToStopPoreloOnThisMachine(tester);
      await itSays(tester, 'What runs there goes on running');
      await itSays(tester, 'nothing here watches it');
      await itSays(tester, 'goes unanswered and runs out');
      await nothingWasStoppedOnThatMachine(tester);
      await iAgreeToStopIt(tester);
      await theMachineWasAskedToStop(tester, 'systemctl --user stop porelod');
      await theSessionRecorded(tester, 'Stop Porelo on user@build.example.test');
      await theMachineNoLongerAnswers(tester, 'the build machine');
      await iOpenTheCommandFinder(tester);
      await theCommandIsOffered(tester, 'Start Porelo on this machine');
      await theMachineCanAnswerAgain(tester);
      await theMachineAnswersAgain(tester, 'the build machine');
    });
    testWidgets('''a stop nobody agreed to runs nothing''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await iSwitchToTheMachine(tester, 'the build machine');
      await iAskToStopPoreloOnThisMachine(tester);
      await iDoNotAgreeToStopIt(tester);
      await nothingWasStoppedOnThatMachine(tester);
      await theMachineAnswersAgain(tester, 'the build machine');
    });
    testWidgets('''a machine that is not answering is offered no stop''', (tester) async {
      await bddSetUp(tester);
      await nothingAnswersOnThatMachine(tester);
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await iSwitchToTheMachine(tester, 'the build machine');
      await iOpenTheCommandFinder(tester);
      await theCommandIsUnavailableBecause(tester, 'Stop Porelo on this machine', 'not answering');
      await theMachineCanAnswerAgain(tester);
      await theMachineAnswersAgain(tester, 'the build machine');
    });
    testWidgets('''a machine somebody else forwards is offered no stop, because there is no host''', (tester) async {
      await bddSetUp(tester);
      await iWatchAnotherMachineCalled(tester, 'elsewhere');
      await iSwitchToTheMachine(tester, 'elsewhere');
      await iOpenTheCommandFinder(tester);
      await theCommandIsUnavailableBecause(tester, 'Stop Porelo on this machine', 'somebody else');
    });
    testWidgets('''closing the interface leaves no forward it raised still running''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsAddedReachedOverSshAs(tester, 'the build machine', 'user@build.example.test');
      await iCloseTheInterface(tester);
      await noForwardThisInterfaceRaisedIsStillRunning(tester);
    });
    testWidgets('''a forward the interface did not raise is never torn down by it''', (tester) async {
      await bddSetUp(tester);
      await iWatchAnotherMachineCalled(tester, 'elsewhere');
      await iCloseTheInterface(tester);
      await nothingWasTornDownFor(tester, 'elsewhere');
    });
    testWidgets('''forgetting a machine offers the Host entry this window wrote for it, and removes it not unasked''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theMachineIsReachedThroughAHostEntryThisWindowWrote(tester, 'build');
      await iSwitchToTheMachine(tester, 'build');
      await iAskToForgetThisMachine(tester);
      await itSays(tester, 'Also remove Host porelo-build from ~/.ssh/config');
      await iForgetIt(tester);
      await theSshConfigStillHasTheHost(tester, 'porelo-build');
    });
    testWidgets('''forgetting a machine removes the Host entry this window wrote for it when asked''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsReachedThroughAHostEntryThisWindowWrote(tester, 'build');
      await iSwitchToTheMachine(tester, 'build');
      await iAskToForgetThisMachine(tester);
      await iAlsoRemoveItsHostEntry(tester);
      await iForgetIt(tester);
      await theSshConfigNoLongerHasTheHost(tester, 'porelo-build');
      await theSshConfigAsItWasBeforeIsKept(tester);
    });
    testWidgets('''a Host entry written by hand is never offered for removal''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsReachedThroughAHostEntryWrittenByHand(tester, 'handmade');
      await iSwitchToTheMachine(tester, 'handmade');
      await iAskToForgetThisMachine(tester);
      await iForgetIt(tester);
      await theSshConfigStillHasTheHost(tester, 'handmade');
      await theMachineIsNoLongerWatched(tester, 'handmade');
    });
    testWidgets('''forgetting a machine says what it does, and does nothing before it is agreed to''', (tester) async {
      await bddSetUp(tester);
      await theMachineIsReachedThroughAHostEntryWrittenByHand(tester, 'handmade');
      await iSwitchToTheMachine(tester, 'handmade');
      await iAskToForgetThisMachine(tester);
      await itSays(
        tester,
        'This interface stops watching it and takes down the tunnel it raised to it. Nothing on the machine changes: its Porelo, its work and its vault stay as they are, and Add a machine… adds it again.',
      );
      await theMachineIsStillWatched(tester, 'handmade');
      await iForgetIt(tester);
      await theMachineIsNoLongerWatched(tester, 'handmade');
    });
    testWidgets('''a forward whose login is refused explains why beside the machine on the machines page''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await raisingAForwardWillFailWith(tester, 'Permission denied (publickey).');
      await theMachineIsReachedThroughAHostEntryThisWindowWrote(tester, 'build');
      await onTheMachinesPageShowsTheRefusal(
        tester,
        'build',
        'porelo-build accepted none of the keys your ssh agent offered',
      );
      await onTheMachinesPageShowsTheRefusal(tester, 'build', 'It would log in with ~/.ssh/porelo-build-agent');
    });
  });
}
