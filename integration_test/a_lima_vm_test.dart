// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:integration_test/integration_test.dart';

import './step/the_interface_is_running.dart';
import './step/i_make_a_lima_vm_with_gb_of_memory_from_the_page_of_this_computer.dart';
import './step/i_set_porelo_up_in_that_vm_with_a_passphrase_made_for_this_run.dart';
import './step/every_check_of_that_vm_passed_and_i_watch_it.dart';
import './step/that_vm_was_set_up_in_time.dart';
import './step/that_vm_is_this_computer_under_its_name.dart';
import './step/the_page_of_that_vm_is_read.dart';
import './step/the_vault_in_that_vm_is_open.dart';
import './step/the_test_machine_has_porelos_stub_agent.dart';
import './step/work_of_the_stub_agent_waits_for_input_on_the_test_machine.dart';
import './step/i_work_in_that_work_by_hand_from_the_interface.dart';
import './step/i_type_into_the_terminal_of_the_work.dart';
import './step/the_work_received_each_line_whole_and_unchanged.dart';
import './step/the_work_of_the_stub_agent_and_its_project_are_removed_again.dart';
import './step/i_stop_the_daemon_in_that_vm.dart';
import './step/the_page_of_that_vm_says.dart';
import './step/i_stop_that_vm.dart';
import './step/i_start_that_vm_and_the_daemon_in_it_again.dart';
import './step/that_vm_answers_again.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('''The window sets Porelo up in a Lima VM and works in it''', () {
    testWidgets('''the window makes a VM and sets Porelo up in it, and every check passes''', (tester) async {
      await theInterfaceIsRunning(tester);
      await iMakeALimaVmWithGbOfMemoryFromThePageOfThisComputer(tester, '5');
      await iSetPoreloUpInThatVmWithAPassphraseMadeForThisRun(tester);
      await everyCheckOfThatVmPassedAndIWatchIt(tester);
    });
    testWidgets('''the VM is this computer, and its page is read''', (tester) async {
      await theInterfaceIsRunning(tester);
      await thatVmWasSetUpInTime(tester);
      await thatVmIsThisComputerUnderItsName(tester);
      await thePageOfThatVmIsRead(tester);
    });
    testWidgets('''what I type into the terminal of a task in the VM arrives''', (tester) async {
      await theInterfaceIsRunning(tester);
      await thatVmWasSetUpInTime(tester);
      await theVaultInThatVmIsOpen(tester);
      await theTestMachineHasPorelosStubAgent(tester);
      await workOfTheStubAgentWaitsForInputOnTheTestMachine(tester);
      await iWorkInThatWorkByHandFromTheInterface(tester);
      await iTypeIntoTheTerminalOfTheWork(tester, 'Grüße von Zoë, mit Ångström und Leerzeichen');
      await theWorkReceivedEachLineWholeAndUnchanged(tester);
      await theWorkOfTheStubAgentAndItsProjectAreRemovedAgain(tester);
    }, tags: ['lima-task']);
    testWidgets('''a daemon and a VM that are stopped are each said so, and answer again''', (tester) async {
      await theInterfaceIsRunning(tester);
      await thatVmWasSetUpInTime(tester);
      await iStopTheDaemonInThatVm(tester);
      await thePageOfThatVmSays(tester, 'Porelo does not run in it');
      await iStopThatVm(tester);
      await thePageOfThatVmSays(tester, 'is stopped, and this window does not start it');
      await iStartThatVmAndTheDaemonInItAgain(tester);
      await thatVmAnswersAgain(tester);
    });
  });
}
