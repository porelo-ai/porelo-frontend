// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_start_watching_another_machine.dart';
import './step/the_forwarded_socket_is.dart';
import './step/i_go_on.dart';
import './step/i_say_it_is_called.dart';
import './step/i_add_the_machine.dart';
import './step/the_machine_is_watched_through.dart';
import './step/nothing_was_raised_for.dart';
import './step/i_leave_adding_it.dart';
import './step/the_machine_is_no_longer_watched.dart';
import './step/i_open_the_machine_dialog.dart';
import './step/i_go_on_with_what_was_left.dart';
import './step/the_new_machine_answers_only_after_a_moment.dart';
import './step/i_add_another_machine_called.dart';
import './step/i_open_the_credentials_of.dart';
import './step/the_new_machine_answers.dart';
import './step/the_page_of_is_open.dart';
import './step/it_does_not_say.dart';
import './step/adding_a_connection_is_offered.dart';

void main() {
  group('''Adding a machine from the window''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''a machine another program connects is added by its socket and its name alone''', (tester) async {
      await bddSetUp(tester);
      await iStartWatchingAnotherMachine(tester);
      await theForwardedSocketIs(tester, '/tmp/porelo-build.sock');
      await iGoOn(tester);
      await iSayItIsCalled(tester, 'the build machine');
      await iAddTheMachine(tester);
      await theMachineIsWatchedThrough(tester, 'the build machine', '/tmp/porelo-build.sock');
      await nothingWasRaisedFor(tester, 'the build machine');
    });
    testWidgets('''a wizard that is left adds nothing''', (tester) async {
      await bddSetUp(tester);
      await iStartWatchingAnotherMachine(tester);
      await theForwardedSocketIs(tester, '/tmp/porelo-build.sock');
      await iGoOn(tester);
      await iSayItIsCalled(tester, 'the build machine');
      await iLeaveAddingIt(tester);
      await theMachineIsNoLongerWatched(tester, 'the build machine');
    });
    testWidgets('''a machine whose adding was left is gone on with where it is reached''', (tester) async {
      await bddSetUp(tester);
      await iStartWatchingAnotherMachine(tester);
      await theForwardedSocketIs(tester, '/tmp/porelo-build.sock');
      await iGoOn(tester);
      await iSayItIsCalled(tester, 'the build machine');
      await iLeaveAddingIt(tester);
      await iOpenTheMachineDialog(tester);
      await iGoOnWithWhatWasLeft(tester);
      await iAddTheMachine(tester);
      await theMachineIsWatchedThrough(tester, 'the build machine', '/tmp/porelo-build.sock');
    });
    testWidgets('''the connections of a new machine are asked once it answers, not before''', (tester) async {
      await bddSetUp(tester);
      await theNewMachineAnswersOnlyAfterAMoment(tester);
      await iAddAnotherMachineCalled(tester, 'the build machine');
      await iOpenTheCredentialsOf(tester, 'the build machine');
      await theNewMachineAnswers(tester);
      await thePageOfIsOpen(tester, 'Credentials', 'the build machine');
      await itDoesNotSay(tester, 'has not answered yet');
      await addingAConnectionIsOffered(tester);
    });
  });
}
