// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_select_the_project.dart';
import './step/i_start_work_in_this_project.dart';
import './step/the_start_has_the_steps.dart';
import './step/i_start_it.dart';
import './step/the_launch_had_its_gate.dart';
import './step/it_does_not_say.dart';
import './step/a_backend_that_offers_beside_the_core.dart';
import './step/the_launch_had_no_gate.dart';
import './step/nothing_beyond_the_core_was_asked.dart';
import './step/the_project_has_the_repositories.dart';
import './step/i_choose_the_repository.dart';
import './step/the_launch_was_in_the_repository.dart';

void main() {
  group('''Starting work asks only what the machine can use''', () {
    testWidgets('''a machine that offers everything is asked everything''', (tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
      await iSelectTheProject(tester, 'checkout');
      await iStartWorkInThisProject(tester);
      await theStartHasTheSteps(tester, 'Machine & project, Repositories, The task, More options, Check and start');
      await iStartIt(tester);
      await theLaunchHadItsGate(tester);
      await itDoesNotSay(tester, 'The agent works in an empty folder');
    });
    testWidgets('''without a gate and with a vault, more credentials are still asked for''', (tester) async {
      await aBackendThatOffersBesideTheCore(tester, 'Vault');
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
      await iSelectTheProject(tester, 'checkout');
      await iStartWorkInThisProject(tester);
      await theStartHasTheSteps(tester, 'Machine & project, The task, More options, Check and start');
      await iStartIt(tester);
      await theLaunchHadNoGate(tester);
      await nothingBeyondTheCoreWasAsked(tester);
    });
    testWidgets('''with a gate and without the projects, one repository is chosen''', (tester) async {
      await aBackendThatOffersBesideTheCore(tester, 'Gate');
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
      await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api, billing');
      await iSelectTheProject(tester, 'checkout');
      await iStartWorkInThisProject(tester);
      await theStartHasTheSteps(tester, 'Machine & project, Repositories, The task, Check and start');
      await iChooseTheRepository(tester, 'payments-api');
      await iChooseTheRepository(tester, 'billing');
      await iStartIt(tester);
      await theLaunchWasInTheRepository(tester, 'billing');
      await theLaunchHadItsGate(tester);
      await nothingBeyondTheCoreWasAsked(tester);
    });
  });
}
