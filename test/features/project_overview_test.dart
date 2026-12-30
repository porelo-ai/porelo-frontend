// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/the_project_is_listed.dart';
import './step/work_is_started_elsewhere_in.dart';
import './step/the_work_is_listed.dart';
import './step/i_select_the_project.dart';
import './step/nothing_was_asked_of_the_backend_about.dart';
import './step/the_project_is_removed_at_the_machine.dart';
import './step/i_refresh_every_machine.dart';
import './step/the_project_is_not_listed.dart';
import './step/i_choose_to_refresh_automatically.dart';
import './step/seconds_pass.dart';
import './step/the_app_is_restarted.dart';
import './step/refreshing_automatically_is_off.dart';

void main() {
  group('''Which projects there are, and asking the machines again''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''a project nothing can act on is listed, never left out''', (tester) async {
      await bddSetUp(tester);
      await theProjectIsListed(tester, 'unrecorded');
    });
    testWidgets('''what changed elsewhere arrives without anybody asking for it''', (tester) async {
      await bddSetUp(tester);
      await workIsStartedElsewhereIn(tester, 'checkout');
      await theWorkIsListed(tester, 'porelo-checkout-elsewhere');
    });
    testWidgets('''selecting a project changes nothing about it''', (tester) async {
      await bddSetUp(tester);
      await iSelectTheProject(tester, 'checkout');
      await nothingWasAskedOfTheBackendAbout(tester, 'checkout');
    });
    testWidgets('''a project removed at the machine goes when every machine is asked again''', (tester) async {
      await bddSetUp(tester);
      await theProjectIsRemovedAtTheMachine(tester, 'unrecorded');
      await iRefreshEveryMachine(tester);
      await theProjectIsNotListed(tester, 'unrecorded');
    });
    testWidgets('''every machine is asked again on its own, as often as chosen''', (tester) async {
      await bddSetUp(tester);
      await theProjectIsRemovedAtTheMachine(tester, 'unrecorded');
      await iChooseToRefreshAutomatically(tester, 'every 30 seconds');
      await secondsPass(tester, 31);
      await theProjectIsNotListed(tester, 'unrecorded');
    });
    testWidgets('''asking again on its own can be turned off, and that survives a restart''', (tester) async {
      await bddSetUp(tester);
      await theProjectIsRemovedAtTheMachine(tester, 'unrecorded');
      await iChooseToRefreshAutomatically(tester, 'off');
      await secondsPass(tester, 120);
      await theProjectIsListed(tester, 'unrecorded');
      await theAppIsRestarted(tester);
      await refreshingAutomaticallyIsOff(tester);
    });
  });
}
