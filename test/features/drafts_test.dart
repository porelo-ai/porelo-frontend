// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/drafts_open_in_a_viewer_this_test_watches.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_select_the_project.dart';
import './step/i_select_the_work.dart';
import './step/the_work_showed_a_named.dart';
import './step/i_open_the_selection.dart';
import './step/the_drafts_read.dart';
import './step/it_says.dart';
import './step/the_draft_of_the_work_is_pushed_out.dart';
import './step/i_click_the_draft.dart';
import './step/the_viewer_opened_only_kept_to_this_account.dart';
import './step/the_opened_copy_holds_the_bytes_of_draft_of_the_work.dart';
import './step/no_copy_is_named_after.dart';
import './step/the_work_showed_a_whose_bytes_differ_from_what_the_machine_named.dart';
import './step/the_viewer_opened_nothing.dart';
import './step/the_opened_copy_is_a_png.dart';
import './step/the_machine_hands_out_no_drafts.dart';
import './step/there_is_no_drafts_section.dart';

void main() {
  group('''A task's drafts, listed on its page and opened as the window's copy''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await draftsOpenInAViewerThisTestWatches(tester);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
      await iSelectTheProject(tester, 'checkout');
      await iSelectTheWork(tester, 'porelo-checkout-shell');
    }

    testWidgets('''the drafts a task showed are listed newest first, with their names as text''', (tester) async {
      await bddSetUp(tester);
      await theWorkShowedANamed(tester, 'porelo-checkout-shell', 'png', 'chart.png');
      await theWorkShowedANamed(tester, 'porelo-checkout-shell', 'gif', 'loop.gif');
      await iOpenTheSelection(tester);
      await theDraftsRead(tester, '2, 1');
      await itSays(tester, 'chart.png');
      await itSays(tester, 'loop.gif');
    });
    testWidgets('''a draft shown while the page is open joins the list at its top''', (tester) async {
      await bddSetUp(tester);
      await theWorkShowedANamed(tester, 'porelo-checkout-shell', 'png', 'first.png');
      await iOpenTheSelection(tester);
      await theWorkShowedANamed(tester, 'porelo-checkout-shell', 'png', 'second.png');
      await theDraftsRead(tester, '2, 1');
    });
    testWidgets('''a draft the machine pushed out leaves the list''', (tester) async {
      await bddSetUp(tester);
      await theWorkShowedANamed(tester, 'porelo-checkout-shell', 'png', 'old.png');
      await theWorkShowedANamed(tester, 'porelo-checkout-shell', 'png', 'new.png');
      await iOpenTheSelection(tester);
      await theDraftOfTheWorkIsPushedOut(tester, 1, 'porelo-checkout-shell');
      await theDraftsRead(tester, '2');
    });
    testWidgets('''a click opens the window's own copy, kept to this account, never under the task's name''', (
      tester,
    ) async {
      await bddSetUp(tester);
      await theWorkShowedANamed(tester, 'porelo-checkout-shell', 'png', 'chart.png');
      await iOpenTheSelection(tester);
      await iClickTheDraft(tester, 1);
      await theViewerOpenedOnlyKeptToThisAccount(tester, 'porelo-checkout-shell-1.png');
      await theOpenedCopyHoldsTheBytesOfDraftOfTheWork(tester, 1, 'porelo-checkout-shell');
      await noCopyIsNamedAfter(tester, 'chart');
    });
    testWidgets('''a copy whose digest differs from what the machine named is not opened''', (tester) async {
      await bddSetUp(tester);
      await theWorkShowedAWhoseBytesDifferFromWhatTheMachineNamed(tester, 'porelo-checkout-shell', 'png');
      await iOpenTheSelection(tester);
      await iClickTheDraft(tester, 1);
      await itSays(tester, 'not what the machine named');
      await theViewerOpenedNothing(tester);
    });
    testWidgets('''a drawing opens as a PNG the window made, never as the drawing''', (tester) async {
      await bddSetUp(tester);
      await theWorkShowedANamed(tester, 'porelo-checkout-shell', 'svg', 'plan.svg');
      await iOpenTheSelection(tester);
      await iClickTheDraft(tester, 1);
      await theViewerOpenedOnlyKeptToThisAccount(tester, 'porelo-checkout-shell-1.png');
      await theOpenedCopyIsAPng(tester);
      await noCopyIsNamedAfter(tester, '.svg');
    });
    testWidgets('''a machine that hands out no drafts shows no Drafts section''', (tester) async {
      await bddSetUp(tester);
      await theMachineHandsOutNoDrafts(tester);
      await iOpenTheSelection(tester);
      await thereIsNoDraftsSection(tester);
    });
  });
}
