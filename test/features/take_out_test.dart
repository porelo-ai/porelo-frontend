// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import './step/a_backend_with_work_on_it.dart';
import './step/the_tasks_hold_the_file_of_bytes.dart';
import './step/the_app_is_running.dart';
import './step/i_go_to_the_work.dart';
import './step/i_choose_from_the_menu_of_the_tile.dart';
import './step/it_says.dart';
import './step/i_choose_the_file_of_the_task.dart';
import './step/i_press_enter.dart';
import './step/no_part_of_a_file_was_asked_for.dart';
import './step/i_press.dart';
import './step/the_file_downloaded_is_saved_as.dart';
import './step/the_download_ends.dart';
import './step/the_status_line_mentions.dart';
import './step/the_file_saved_is_of.dart';
import './step/the_tasks_no_longer_hold_the_file_they_list.dart';
import './step/it_does_not_say.dart';
import './step/a_file_holding_stands_there.dart';
import './step/the_file_saved_still_holds.dart';
import './step/i_open_the_menu_of_the_tile.dart';
import './step/the_menu_offers_as_unavailable_because.dart';
import './step/i_close_the_menu.dart';
import './step/this_machine_gives_no_file_out_of_a_task.dart';
import './step/the_menu_offers.dart';
import './step/the_menu_does_not_offer.dart';

void main() {
  group('''Downloading a file out of a task, after a reminder of the risk''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithWorkOnIt(tester);
      await theTasksHoldTheFileOfBytes(tester, '/workspace/report.pdf', 5000000);
      await theTasksHoldTheFileOfBytes(tester, '/workspace/notes.md', 300);
      await theAppIsRunning(tester);
      await iGoToTheWork(tester);
    }

    testWidgets('''nothing of a file is asked for before the reminder is answered''', (tester) async {
      await bddSetUp(tester);
      await iChooseFromTheMenuOfTheTile(tester, 'Download a file out of it', 'porelo-checkout-shell');
      await itSays(tester, 'Nobody reviewed the file.');
      await iChooseTheFileOfTheTask(tester, '/workspace/report.pdf');
      await iPressEnter(tester);
      await noPartOfAFileWasAskedFor(tester);
      await iPress(tester, 'Cancel');
      await noPartOfAFileWasAskedFor(tester);
    });
    testWidgets('''a file is saved whole, and the next one is reminded of again''', (tester) async {
      await bddSetUp(tester);
      await theFileDownloadedIsSavedAs(tester, 'saved.pdf');
      await iChooseFromTheMenuOfTheTile(tester, 'Download a file out of it', 'porelo-checkout-shell');
      await iChooseTheFileOfTheTask(tester, '/workspace/report.pdf');
      await iPress(tester, 'Download it all the same…');
      await theDownloadEnds(tester);
      await theStatusLineMentions(tester, 'Saved report.pdf as ');
      await theFileSavedIsOf(tester, 'saved.pdf', '/workspace/report.pdf', 'porelo-checkout-shell');
      await iChooseFromTheMenuOfTheTile(tester, 'Download a file out of it', 'porelo-checkout-shell');
      await itSays(tester, 'Nobody reviewed the file.');
      await itSays(tester, 'No file chosen');
    });
    testWidgets('''a refusal stands in the dialog, and another file can be chosen at once''', (tester) async {
      await bddSetUp(tester);
      await theTasksNoLongerHoldTheFileTheyList(tester, '/workspace/report.pdf');
      await theFileDownloadedIsSavedAs(tester, 'saved.md');
      await iChooseFromTheMenuOfTheTile(tester, 'Download a file out of it', 'porelo-checkout-shell');
      await iChooseTheFileOfTheTask(tester, '/workspace/report.pdf');
      await iPress(tester, 'Download it all the same…');
      await itSays(tester, 'It is not there any more.');
      await iChooseTheFileOfTheTask(tester, '/workspace/notes.md');
      await itDoesNotSay(tester, 'It is not there any more.');
      await iPress(tester, 'Download it all the same…');
      await theDownloadEnds(tester);
      await theFileSavedIsOf(tester, 'saved.md', '/workspace/notes.md', 'porelo-checkout-shell');
    });
    testWidgets('''a file that stands there stays unless the person has it replaced''', (tester) async {
      await bddSetUp(tester);
      await theFileDownloadedIsSavedAs(tester, 'saved.md');
      await aFileHoldingStandsThere(tester, 'saved.md', 'older');
      await iChooseFromTheMenuOfTheTile(tester, 'Download a file out of it', 'porelo-checkout-shell');
      await iChooseTheFileOfTheTask(tester, '/workspace/notes.md');
      await iPress(tester, 'Download it all the same…');
      await itSays(tester, 'Replace it?');
      await iPress(tester, 'Cancel');
      await theFileSavedStillHolds(tester, 'saved.md', 'older');
      await iChooseFromTheMenuOfTheTile(tester, 'Download a file out of it', 'porelo-checkout-shell');
      await iChooseTheFileOfTheTask(tester, '/workspace/notes.md');
      await iPress(tester, 'Download it all the same…');
      await iPress(tester, 'Replace it');
      await theDownloadEnds(tester);
      await theFileSavedIsOf(tester, 'saved.md', '/workspace/notes.md', 'porelo-checkout-shell');
    });
    testWidgets('''a stopped task gives a file out and takes none''', (tester) async {
      await bddSetUp(tester);
      await theFileDownloadedIsSavedAs(tester, 'saved.md');
      await iOpenTheMenuOfTheTile(tester, 'porelo-checkout-migrate');
      await theMenuOffersAsUnavailableBecause(tester, 'Hand it a file from this computer', 'not running');
      await iCloseTheMenu(tester);
      await iChooseFromTheMenuOfTheTile(tester, 'Download a file out of it', 'porelo-checkout-migrate');
      await iChooseTheFileOfTheTask(tester, '/workspace/notes.md');
      await iPress(tester, 'Download it all the same…');
      await theDownloadEnds(tester);
      await theFileSavedIsOf(tester, 'saved.md', '/workspace/notes.md', 'porelo-checkout-migrate');
    });
    testWidgets('''a machine without the download offers it in neither place''', (tester) async {
      await bddSetUp(tester);
      await thisMachineGivesNoFileOutOfATask(tester);
      await iOpenTheMenuOfTheTile(tester, 'porelo-checkout-shell');
      await theMenuOffers(tester, 'Hand it a file from this computer');
      await theMenuDoesNotOffer(tester, 'Download a file out of it');
      await iCloseTheMenu(tester);
      await iChooseFromTheMenuOfTheTile(tester, 'See its details', 'porelo-checkout-shell');
      await itSays(tester, 'Hand it a file from this computer');
      await itDoesNotSay(tester, 'Download a file out of it');
    });
  });
}
