import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machine_functions.dart' show servesCommand;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/panes.dart' show WorkDetail;
import 'package:porelo_frontend/src/ui/told_parts.dart' show PotentiallyInsecureSign;

import '../features/step/i_choose_from_the_menu_of_the_tile.dart';
import '../features/step/i_close_the_menu.dart';
import '../features/step/i_open_the_menu_of_the_tile.dart';
import '../features/support/downloads.dart';
import '../features/support/explanations.dart';
import '../features/support/world.dart';
import '../support/capabilities.dart';
import '../support/menu_entries.dart';
import '../support/real_letters.dart';
import '../support/said.dart';

const _running = 'porelo-checkout-shell';
const _stopped = 'porelo-checkout-migrate';
const _report = '/workspace/report.pdf';
const _notes = '/workspace/notes.md';
const _entry = 'Download a file out of it';
const _busyHere = 'Unavailable: a file of it is being downloaded already';
const _busyElsewhere = 'Unavailable: a file of other work is being downloaded already';

const _takeOut = Key('detail work.takeOut');
const _handIn = Key('detail work.handIn');
const _use = Key('folder-use');

final _page = find.byType(WorkDetail);

Future<void> _start(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  double letters = 1,
  Set<String>? offers,
  Set<String>? protections,
  List<Task>? work,
}) async {
  await World.startBackend(work ?? World.work);
  final said = World.backend.whatItIs;
  World.backend.whatItIs = ServiceInfo(
    product: said.product,
    version: said.version,
    vendor: said.vendor,
    contracts: said.contracts,
    capabilities: ContractCapabilities(
      functions: offers ?? said.capabilities.functions,
      protections: protections ?? said.capabilities.protections,
    ),
  );
  putIntoTheTasks(_report, 5000000);
  putIntoTheTasks(_notes, 300);
  await World.startApp(tester);
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = letters;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await World.settle(tester);
}

Future<void> _openPage(WidgetTester tester, String task) async {
  await iChooseFromTheMenuOfTheTile(tester, 'See its details', task);
  await closeTheExplanations(tester);
  expect(_page, findsOneWidget);
}

Future<void> _closePage(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Close (Esc)'));
  await World.settle(tester);
}

Future<void> _bring(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await World.settle(tester);
}

Future<void> _press(WidgetTester tester, Key key) async {
  await _bring(tester, find.byKey(key));
  await tester.tap(find.byKey(key));
  await World.settle(tester);
}

/// Opens the dialog from the task's page.
Future<void> _choose(WidgetTester tester, [String path = _report]) async {
  await _press(tester, _takeOut);
  await pressTheFile(tester, path);
}

bool _isGray(WidgetTester tester, Key key) => tester.widget<ButtonStyleButton>(find.byKey(key)).onPressed == null;

/// Expects the menu's entry of [task] gray with [why], or free where that is null.
Future<void> _menuSays(WidgetTester tester, String task, String? why) async {
  await iOpenTheMenuOfTheTile(tester, task);
  // This submenu alone: in a narrow window another one that opens lies over it.
  await _bring(tester, find.text('Write and hand over'));
  await tester.tap(find.text('Write and hand over'));
  await World.settle(tester);
  final entry = menuEntry(_entry);
  expect(entry, findsOneWidget);
  expect(menuEntryEnabled(tester, entry), why == null);
  if (why != null) expect(find.descendant(of: entry, matching: find.textContaining(why)), findsOneWidget);
  expect(
    find.descendant(of: entry, matching: find.byType(PotentiallyInsecureSign)),
    findsOneWidget,
    reason: 'the sign, gray or not',
  );
  expect(find.bySemanticsLabel(RegExp('Potentially insecure')), findsWidgets);
  final others = find.byType(MenuItemButton).evaluate().length;
  expect(others, greaterThan(1));
  expect(
    find.descendant(of: find.byType(MenuItemButton), matching: find.byType(PotentiallyInsecureSign)),
    findsOneWidget,
    reason: 'on no other entry',
  );
  await iCloseTheMenu(tester);
}

/// Everything of [what] lies within the window.
void _inTheWindow(WidgetTester tester, Finder what) {
  final window = Offset.zero & tester.view.physicalSize;
  final at = tester.getRect(what);
  expect(at.left >= 0 && at.right <= window.right && at.top >= 0 && at.bottom <= window.bottom, isTrue, reason: '$at');
}

String _said(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('status-line'))).data ?? '';

/// Where the button for the download stands beside the one for handing in.
Offset _beside(WidgetTester tester) => tester.getTopLeft(find.byKey(_takeOut)) - tester.getTopLeft(find.byKey(_handIn));

/// Whether the reminder scrolls with the folders.
bool _scrolls(WidgetTester tester) {
  final all = find.descendant(of: find.byKey(const Key('folder-scroll')), matching: find.byType(Scrollable));
  return tester.state<ScrollableState>(all.first).position.maxScrollExtent > 0;
}

void main() {
  // How much room words take decides what these tests look at.
  setUpAll(loadRealLetters);

  for (final size in const [Size(1400, 900), Size(1280, 800), Size(390, 844)]) {
    final width = size.width.toInt();

    testWidgets('$width wide: the files stand above the facts and below what protection is missing', (tester) async {
      await _start(
        tester,
        size: size,
        protections: offersEverything.protections.skip(1).toSet(),
        work: [
          for (final each in World.work)
            Task.from(
              said(contract.Task.fromJson, <String, dynamic>{
                ...wire(each),
                'hostDirectory': {'path': '/home/somebody/exchange'},
              }),
            ),
        ],
      );
      World.backend.placeFetched(
        _running,
        const HandedFile(name: 'brief.txt', bytes: 1840, sha256: '', at: '', by: 'somebody', run: ''),
      );
      await World.settle(tester);
      await _openPage(tester, _running);

      final files = tester.getRect(find.byKey(const Key('task-files')));
      expect(files.top, greaterThanOrEqualTo(tester.getRect(find.byKey(const Key('work-protection'))).bottom));
      expect(files.bottom, lessThanOrEqualTo(tester.getRect(find.text('Project').first).top));
      for (final line in ['task-host-folder', 'handed-in', 'hand-in-record']) {
        expect(find.descendant(of: find.byKey(const Key('task-files')), matching: find.byKey(Key(line))), findsOne);
      }
      for (final button in [_takeOut, _handIn]) {
        expect(find.descendant(of: find.byKey(const Key('task-files')), matching: find.byKey(button)), findsOne);
        expect(_isGray(tester, button), isFalse);
      }
      expect(tester.takeException(), isNull);
    });

    // Harm: the person never reads why it is risky, or the explanation takes the page with it.
    testWidgets('$width wide: the sign is on the download alone, and the i explains it', (tester) async {
      final semantics = tester.ensureSemantics();
      await _start(tester, size: size);
      await _menuSays(tester, _running, null);
      await _openPage(tester, _running);
      expect(find.descendant(of: _page, matching: find.byType(PotentiallyInsecureSign)), findsOneWidget);
      expect(find.descendant(of: find.byKey(_takeOut), matching: find.byType(PotentiallyInsecureSign)), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(_takeOut)).label,
        allOf(contains('Potentially insecure'), contains(_entry)),
      );
      expect(find.byKey(const Key('task-download-explanation')), findsNothing);

      await _press(tester, const Key('task-download-why'));
      expect(find.byKey(const Key('task-download-explanation')), findsOneWidget);
      _inTheWindow(tester, find.byKey(const Key('task-download-explanation-close')));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await World.settle(tester);
      expect(find.byKey(const Key('task-download-explanation')), findsNothing);
      expect(_page, findsOneWidget, reason: 'the page stays');
      expect(World.backend.pagesOfATask, 0, reason: 'nothing was begun');
      semantics.dispose();
    });

    // Harm: a second download is begun beside the first, or none can be begun ever again.
    testWidgets('$width wide: while a file comes in both places are gray for every task, and free after', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      saveAs('saved.pdf');
      await _start(tester, size: size);
      await _openPage(tester, _running);
      final beside = _beside(tester);
      final held = World.backend.holdTheParts = Completer<void>();
      await _choose(tester);
      await tester.tap(find.byKey(_use));
      await letItGoOn(tester, () => find.byKey(const Key('taking-out')).evaluate().isNotEmpty);
      await letItGoOn(tester, () => World.backend.partsOut.length == 2);

      expect(find.textContaining('report.pdf: 2 MiB of 4.8 MiB'), findsOneWidget);
      expect(_isGray(tester, _takeOut), isTrue);
      expect(find.text(_busyHere), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _closePage(tester);
      await _menuSays(tester, _running, 'a file of it is being downloaded already');
      await _menuSays(tester, _stopped, 'a file of other work is being downloaded already');
      await _openPage(tester, _stopped);
      expect(_isGray(tester, _takeOut), isTrue);
      expect(find.text(_busyElsewhere), findsOneWidget);
      expect(_isGray(tester, _handIn), isTrue);
      expect(find.text('Unavailable: it is not running, and a file goes only to running work'), findsOneWidget);
      if (width != 390) expect(_beside(tester), beside, reason: 'the reason under the first moves the second nowhere');
      expect(find.byKey(const Key('taking-out')), findsNothing, reason: 'nothing comes out of this one');

      held.complete();
      await letItGoOn(tester, () => _said(tester).startsWith('Saved report.pdf as '));
      expect(File('${downloads.path}/saved.pdf').readAsBytesSync(), World.backend.inTheTask[_report]);
      expect(_isGray(tester, _takeOut), isFalse);
      await _closePage(tester);
      await _menuSays(tester, _running, null);
      semantics.dispose();
    });

    testWidgets('$width wide: a file too large or refused says so whole, and the button keeps its place', (
      tester,
    ) async {
      await _start(tester, size: size);
      final long = '/workspace/${'a-folder-' * 20}/${'of-the-agent-' * 15}.bin';
      World.backend.foldersInTheTask['/workspace']!.addAll([
        const FolderEntry(
          name: 'memory.dump',
          path: '/workspace/memory.dump',
          kind: FolderEntryKind.file,
          bytes: 94371840,
        ),
        FolderEntry(name: 'long.bin', path: long, kind: FolderEntryKind.file, bytes: 5),
      ]);
      await _openPage(tester, _running);
      await _choose(tester, '/workspace/memory.dump');
      expect(
        find.text(
          'The file has 90 MiB, and at most 64 MiB can be downloaded. A larger limit is set in the project file.',
        ),
        findsOneWidget,
      );
      expect(_isGray(tester, _use), isTrue);
      await pressTheFile(tester, long);
      expect(tester.widget<Text>(find.byKey(const Key('folder-chosen'))).data, long);
      expect(tester.widget<Text>(find.byKey(const Key('folder-chosen'))).maxLines, isNull);
      await tester.tap(find.byKey(_use));
      await World.settle(tester);
      expect(find.text('It is not there any more.'), findsOneWidget);
      for (final each in ['folder-use', 'folder-cancel', 'folder-chosen-said', 'folder-filter']) {
        _inTheWindow(tester, find.byKey(Key(each)));
      }
      expect(tester.takeException(), isNull);
    });
  }

  // Harm: in a low window nothing is left of the list, so no file can be chosen, or the button is out of sight.
  for (final size in const [Size(1024, 600), Size(390, 640)]) {
    for (final letters in const [1.0, 1.5]) {
      testWidgets('$size, letters $letters: a file can be chosen and downloaded', (tester) async {
        saveAs(null);
        await _start(tester, size: size);
        await _openPage(tester, _running);
        tester.platformDispatcher.textScaleFactorTestValue = letters;
        await World.settle(tester);
        await _press(tester, _takeOut);
        expect(_scrolls(tester), isTrue);
        expect(find.text('This is potentially insecure').hitTestable(), findsOneWidget, reason: 'read first');
        await tester.ensureVisible(find.byKey(const ValueKey<String>('folder $_notes')));
        await World.settle(tester);
        final row = tester.getRect(find.byKey(const ValueKey<String>('folder $_notes')));
        expect(row.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const Key('folder-chosen'))).top));
        await tester.tap(find.byKey(const ValueKey<String>('folder $_notes')));
        await World.settle(tester);
        expect(find.text('300 bytes'), findsWidgets);
        _inTheWindow(tester, find.byKey(_use));
        await tester.tap(find.byKey(_use));
        await World.settle(tester);
        expect(World.backend.partsOut.single.path, _notes);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a window made low while the dialog stands keeps what was typed and chosen', (tester) async {
    await _start(tester);
    await _openPage(tester, _running);
    await _choose(tester);
    await tester.enterText(find.byKey(const Key('folder-filter')), 'report');
    await World.settle(tester);
    for (final (size, low) in const [(Size(1024, 600), true), (Size(1280, 800), false)]) {
      tester.view.physicalSize = size;
      await World.settle(tester);
      expect(_scrolls(tester), low);
      expect(tester.widget<TextField>(find.byKey(const Key('folder-filter'))).controller!.text, 'report');
      expect(tester.widget<Text>(find.byKey(const Key('folder-chosen'))).data, _report);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('at large letters nothing leaves the card of the files', (tester) async {
    await _start(tester, size: const Size(390, 844));
    await _openPage(tester, _stopped);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await World.settle(tester);
    await _bring(tester, find.byKey(_takeOut));
    final card = tester.getRect(find.byKey(const Key('task-files')));
    for (final each in [_takeOut, _handIn, const Key('task-download-why')]) {
      final at = tester.getRect(find.byKey(each));
      expect(at.left >= card.left && at.right <= card.right, isTrue, reason: '$each at $at in $card');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('no section stands where a machine offers neither and nothing is to be said', (tester) async {
    await _start(tester, offers: {...offersEverything.functions}..removeAll(['TaskFiles', 'TakeOut']));
    await _openPage(tester, _running);
    expect(find.byKey(const Key('task-files')), findsNothing);
  });

  // Harm: a machine of an older Porelo is offered what it answers with an error.
  test('a machine that never said what it offers is offered no download', () {
    final fleet = FleetModel(FakeBackend(World.work));
    addTearDown(fleet.dispose);
    expect(fleet.capabilities, isNull);
    for (final each in [null, fleet]) {
      expect(servesCommand(each, 'work.takeOut'), isFalse);
      expect(servesCommand(each, 'work.handIn'), isTrue);
    }
  });

  // Harm: an answer to a press the person took back opens a save dialog, or closes the page behind the dialog.
  testWidgets('putting the dialog away while the first part is awaited gives it up', (tester) async {
    saveAs('saved.pdf');
    await _start(tester);
    await _openPage(tester, _running);
    final slow = World.backend.holdTheFirstPart = Completer<void>();
    await _choose(tester);
    await tester.tap(find.byKey(_use));
    await tester.pump();
    expect(_isGray(tester, _use), isTrue, reason: 'one press asks once');
    await tester.tap(find.byKey(const Key('folder-cancel')));
    slow.complete();
    await World.settle(tester);
    expect(find.byKey(const Key('choose-folder')), findsNothing);
    expect(_page, findsOneWidget);
    expect(_isGray(tester, _takeOut), isFalse);
    expect(World.backend.partsOut, hasLength(1));
    expect(downloads.listSync(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  // Harm: the person sees one file chosen and gets another.
  testWidgets('choosing another file while the first part is awaited frees the button, and the old answer goes', (
    tester,
  ) async {
    saveAs('saved.md');
    await _start(tester);
    await _openPage(tester, _running);
    final slow = World.backend.holdTheFirstPart = Completer<void>();
    await _choose(tester);
    await tester.tap(find.byKey(_use));
    await tester.pump();
    await pressTheFile(tester, _notes);
    expect(_isGray(tester, _use), isFalse);
    slow.complete();
    await World.settle(tester);
    expect(find.byKey(const Key('choose-folder')), findsOneWidget, reason: 'the old answer closes nothing');
    await tester.tap(find.byKey(_use));
    await letItGoOn(tester, () => _said(tester).startsWith('Saved notes.md as '));
    expect(File('${downloads.path}/saved.md').readAsBytesSync(), World.backend.inTheTask[_notes]);
  });

  testWidgets('given up in the save dialog, or failed, the next download is free', (tester) async {
    saveAs(null);
    await _start(tester);
    await _openPage(tester, _running);
    await _choose(tester);
    await tester.tap(find.byKey(_use));
    await World.settle(tester);
    expect(_isGray(tester, _takeOut), isFalse);
    saveAs('saved.pdf');
    await _choose(tester);
    World.backend.holdTheParts = Completer<void>();
    await tester.tap(find.byKey(_use));
    await letItGoOn(tester, () => World.backend.partsOut.last.offset > 0);
    expect(_isGray(tester, _takeOut), isTrue);
    World.backend.nextPartFails = const DaemonRefusal('CopyGone', <String, dynamic>{});
    World.backend.holdTheParts!.complete();
    await letItGoOn(tester, () => _said(tester).startsWith('Not saved: '));
    expect(_said(tester), 'Not saved: The machine does not have its copy of the file any more. Download it again.');
    expect(_isGray(tester, _takeOut), isFalse);
    expect(downloads.listSync(), isEmpty);
  });

  // Harm: the window asks another machine for the rest, or says on its page what came of a file it never had.
  testWidgets('a download stays with its machine while another one with the same task is selected', (tester) async {
    saveAs('saved.pdf');
    await _start(tester);
    final here = World.machines.current;
    const other = Machine(name: 'elsewhere', socketPath: '/unused');
    World.elsewhere.publish(World.work);
    await World.machines.add(other);
    World.machines.select(here);
    await World.settle(tester);
    await _openPage(tester, _running);
    final held = World.backend.holdTheParts = Completer<void>();
    await _choose(tester);
    await tester.tap(find.byKey(_use));
    await letItGoOn(tester, () => World.backend.partsOut.length == 2);
    await _closePage(tester);
    World.machines.select(other);
    await World.settle(tester);
    await _openPage(tester, _running);
    expect(find.text(_busyElsewhere), findsOneWidget, reason: 'the task of the same name there is other work');
    expect(find.byKey(const Key('taking-out')), findsNothing);
    held.complete();
    await letItGoOn(tester, () => World.machines.watching(here)!.status.startsWith('Saved report.pdf as '));
    expect(File('${downloads.path}/saved.pdf').readAsBytesSync(), World.backend.inTheTask[_report]);
    expect(World.elsewhere.partsOut, isEmpty);
    expect(World.fleet.status, isNot(contains('report.pdf')));
  });

  // Harm: a machine set up anew under the name gives the rest of a file.
  testWidgets('a machine that is no longer watched ends its download', (tester) async {
    saveAs('saved.pdf');
    await _start(tester);
    const other = Machine(name: 'elsewhere', socketPath: '/unused');
    World.elsewhere.publish(World.work);
    World.elsewhere.inTheTask.addAll(World.backend.inTheTask);
    World.elsewhere.foldersInTheTask.addAll(World.backend.foldersInTheTask);
    await World.machines.add(other);
    World.machines.select(other);
    await World.settle(tester);
    await _openPage(tester, _running);
    final held = World.elsewhere.holdTheParts = Completer<void>();
    await _choose(tester);
    await tester.tap(find.byKey(_use));
    await letItGoOn(tester, () => World.elsewhere.partsOut.length == 2);
    await World.machines.forget(other);
    await World.settle(tester);
    held.complete();
    await _openPage(tester, _running);
    await letItGoOn(tester, () => !_isGray(tester, _takeOut));
    expect(World.elsewhere.partsOut, hasLength(2), reason: 'nothing more is asked for');
    expect(downloads.listSync(), isEmpty);
  });

  // Harm: the yes to a file of one task fetches it from another one made under its name.
  testWidgets('a task made anew under its name while the dialog stands gives nothing', (tester) async {
    List<Task> work(int run) => [
      for (final each in World.work)
        Task.from(said(contract.Task.fromJson, <String, dynamic>{...wire(each), 'run': '${each.name}-run-$run'})),
    ];
    saveAs('saved.pdf');
    await _start(tester, work: work(1));
    await _openPage(tester, _running);
    await _choose(tester);
    World.backend.publish(work(2));
    await World.settle(tester);
    await tester.tap(find.byKey(_use));
    await World.settle(tester);
    expect(World.backend.partsOut, isEmpty);
    expect(find.textContaining('is not on this machine any more.'), findsOneWidget);
    expect(downloads.listSync(), isEmpty);
  });

  testWidgets('a menu that stands open turns gray and free by itself', (tester) async {
    saveAs('saved.pdf');
    await _start(tester);
    await _openPage(tester, _running);
    final held = World.backend.holdTheParts = Completer<void>();
    await _choose(tester);
    await tester.tap(find.byKey(_use));
    await letItGoOn(tester, () => World.backend.partsOut.length == 2);
    await _closePage(tester);
    await iOpenTheMenuOfTheTile(tester, _running);
    final entry = await revealMenuEntryLabeled(tester, _entry);
    expect(menuEntryEnabled(tester, entry), isFalse);
    held.complete();
    await letItGoOn(tester, () => _said(tester).startsWith('Saved report.pdf as '));
    expect(menuEntryEnabled(tester, menuEntry(_entry)), isTrue);
  });
}
