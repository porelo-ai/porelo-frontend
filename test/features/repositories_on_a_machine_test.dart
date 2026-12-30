// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_select_the_project.dart';
import './step/the_project_has_the_repositories.dart';
import './step/the_machine_says_it_does_not_carry_the_repository.dart';
import './step/i_open_from_the_projects_of_this_machine.dart';
import './step/the_repository_says.dart';
import './step/the_repository_cannot_be_started_from_its_row.dart';
import './step/i_start_work_in_this_project.dart';
import './step/the_repository_is_not_offered_to_start_in.dart';
import './step/the_repository_is_offered_to_start_in.dart';
import './step/the_machine_says_the_repository_stands_against_central_with_no_count.dart';
import './step/the_repository_does_not_say.dart';
import './step/the_machine_says_it_carries_the_repository.dart';

void main() {
  group('''What a machine says of each repository of a project it holds''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
      await iSelectTheProject(tester, 'checkout');
      await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api, billing');
    }

    testWidgets('''a repository the machine does not carry says so, and its row starts nothing''', (tester) async {
      await bddSetUp(tester);
      await theMachineSaysItDoesNotCarryTheRepository(tester, 'billing');
      await iOpenFromTheProjectsOfThisMachine(tester, 'checkout');
      await theRepositorySays(tester, 'billing', 'Where it is, is not known');
      await theRepositoryCannotBeStartedFromItsRow(tester, 'billing');
    });
    testWidgets('''a repository the machine does not carry is not offered to start in''', (tester) async {
      await bddSetUp(tester);
      await theMachineSaysItDoesNotCarryTheRepository(tester, 'billing');
      await iStartWorkInThisProject(tester);
      await theRepositoryIsNotOfferedToStartIn(tester, 'billing');
      await theRepositoryIsOfferedToStartIn(tester, 'payments-api');
    });
    testWidgets('''ahead of central with no count reported is never none ahead''', (tester) async {
      await bddSetUp(tester);
      await theMachineSaysTheRepositoryStandsAgainstCentralWithNoCount(tester, 'payments-api', 'ahead');
      await iOpenFromTheProjectsOfThisMachine(tester, 'checkout');
      await theRepositorySays(tester, 'payments-api', 'not on the central forge yet, how many is not known');
      await theRepositoryDoesNotSay(tester, 'payments-api', '0 approved');
    });
    testWidgets('''a central state not reported yet is never at central''', (tester) async {
      await bddSetUp(tester);
      await theMachineSaysItCarriesTheRepository(tester, 'payments-api');
      await iOpenFromTheProjectsOfThisMachine(tester, 'checkout');
      await theRepositorySays(tester, 'payments-api', 'how main stands on the central forge is not known');
      await theRepositoryDoesNotSay(tester, 'payments-api', 'the same as');
    });
    testWidgets('''a central state of a later Porelo is said as not known, never as at central''', (tester) async {
      await bddSetUp(tester);
      await theMachineSaysTheRepositoryStandsAgainstCentralWithNoCount(tester, 'payments-api', 'diverged');
      await iOpenFromTheProjectsOfThisMachine(tester, 'checkout');
      await theRepositorySays(tester, 'payments-api', 'how main stands on the central forge is not known');
      await theRepositoryDoesNotSay(tester, 'payments-api', 'the same as');
    });
  });
}
