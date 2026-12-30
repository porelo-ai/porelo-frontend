import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/block_shell.dart';
import 'package:porelo_frontend/src/ui/start_review_view.dart';
import 'package:porelo_frontend/src/ui/tokens.dart' show Space;

import '../features/support/world.dart';

BlockEntry _entry(String place, String label, {int? count}) =>
    BlockEntry(id: place, place: place, label: label, icon: Icons.extension, count: count);

void main() {
  late FakeBlock block;
  late FakeBlock other;
  late BlockHost host;

  Future<void> start(
    WidgetTester tester, {
    double width = 1280,
    double height = 800,
    String? second,
    BlockLevelAnswer Function(BlockLogLevel level)? leveling,
  }) async {
    await World.startBackend(World.work);
    World.makeBlocks = (hostOf) {
      host = hostOf('one');
      block = FakeBlock(id: 'one', name: 'One')..entries(null).value = [_entry('first', 'First row')];
      if (leveling != null) block.leveling = leveling;
      other = FakeBlock(id: 'two', name: 'Two')..entries(null).value = [_entry('second', 'Second row')];
      return [block, if (second != null) other];
    };
    await World.startApp(tester);
    tester.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.settle(tester);
  }

  Finder row(String id, String? machine, String place) =>
      find.byKey(ValueKey('rail ${ShellPlace.blockKey(id, machine, place)}'));

  testWidgets('a row opens the page of its block, with the title the block gives', (tester) async {
    await start(tester);
    block.titles = (place) => 'Title of ${place.place}';
    await tester.tap(row('one', null, 'first'));
    await World.settle(tester);
    expect(find.text('page first'), findsOneWidget);
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Title of first')), findsOneWidget);
    expect(host.place, const BlockPlace(place: 'first'));
  });

  // Harm: a block's error leaves the window with no way to anything else.
  testWidgets('a throwing page leaves the rail usable, and Again builds it anew', (tester) async {
    await start(tester);
    var broken = true;
    block.pages = (place, frame) => broken ? throw StateError('broken page') : const Text('mended');
    await tester.tap(row('one', null, 'first'));
    await World.settle(tester);
    expect(find.byKey(const Key('block-failed')), findsOneWidget);
    expect(World.blockLog.join(), contains('broken page'));
    broken = false;
    await tester.tap(find.byKey(const Key('block-again')));
    await World.settle(tester);
    expect(find.text('mended'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('rail work')));
    await tester.tap(find.byKey(const ValueKey('rail work')));
    await World.settle(tester);
    expect(World.shell.section, Section.work);
  });

  // Harm: a list of rows that cannot be read takes the whole rail with it.
  testWidgets('rows that cannot be read leave the other rows and the window', (tester) async {
    await World.startBackend(World.work);
    World.makeBlocks = (hostOf) {
      other = FakeBlock(id: 'two', name: 'Two')..entries(null).value = [_entry('second', 'Second row')];
      return [_Broken(), other];
    };
    await World.startApp(tester);
    await World.settle(tester);
    expect(row('two', null, 'second'), findsOneWidget);
    expect(find.byKey(const ValueKey('rail work')), findsOneWidget);
    expect(World.blockLog, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  // Harm: the rows a block wants seen stand folded away, or come back each time the person folds them.
  testWidgets('a row that starts open is unfolded once, and the fold the person makes stands', (tester) async {
    await start(tester);
    expect(row('one', null, 'under'), findsNothing);
    final entries = [
      const BlockEntry(id: 'p', place: 'first', label: 'First row', icon: Icons.extension, startsOpen: true),
      const BlockEntry(id: 'u', parent: 'p', place: 'under', label: 'Under', icon: Icons.extension),
    ];
    block.entries(null).value = entries;
    await World.settle(tester);
    expect(row('one', null, 'under'), findsOneWidget);
    World.shell.toggleFold(ShellPlace.blockKey('one', null, 'first'));
    block.entries(null).value = [...entries];
    await World.settle(tester);
    expect(row('one', null, 'under'), findsNothing);
  });

  // Harm: a machine added after the window started has its rows left folded, unlike every machine known at the start.
  testWidgets('the rows of a machine added later are unfolded as those of a machine known at the start', (
    tester,
  ) async {
    await start(tester);
    block.entries('elsewhere').value = const [
      BlockEntry(id: 'p', place: 'first', label: 'First row', icon: Icons.extension, startsOpen: true),
      BlockEntry(id: 'u', parent: 'p', place: 'under', label: 'Under', icon: Icons.extension),
    ];
    World.elsewhere.publish(World.work);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/tmp/world-elsewhere.sock'));
    await World.settle(tester);
    World.shell.toggleFold(ShellPlace.machineKey('elsewhere'));
    await World.settle(tester);
    expect(row('one', 'elsewhere', 'first'), findsOneWidget);
    expect(row('one', 'elsewhere', 'under'), findsOneWidget);
    // The rail is drawn anew for a change of the added machine's rows, too.
    expect(row('one', 'elsewhere', 'later'), findsNothing);
    block.entries('elsewhere').value = [
      ...block.entries('elsewhere').value,
      const BlockEntry(id: 'l', place: 'later', label: 'Later row', icon: Icons.extension),
    ];
    await World.settle(tester);
    expect(row('one', 'elsewhere', 'later'), findsOneWidget);
  });

  // Harm: the person opens a page whose row stands folded away, and the rail shows them nowhere.
  testWidgets('a place opened unfolds what its row stands under, and the fold the person makes stands', (tester) async {
    await start(tester);
    block.entries(null).value = const [
      BlockEntry(id: 'p', place: 'first', label: 'First row', icon: Icons.extension),
      BlockEntry(id: 'u', parent: 'p', place: 'under', label: 'Under', icon: Icons.extension),
    ];
    await World.settle(tester);
    expect(row('one', null, 'under'), findsNothing);

    host.go(const BlockPlace(place: 'under'));
    await World.settle(tester);
    expect(row('one', null, 'under'), findsOneWidget);

    World.shell.toggleFold(ShellPlace.blockKey('one', null, 'first'));
    await World.settle(tester);
    expect(row('one', null, 'under'), findsNothing);
    final semantics = tester.widget<Semantics>(
      find.ancestor(of: row('one', null, 'first'), matching: find.byType(Semantics)).first,
    );
    expect(semantics.properties.selected, isTrue, reason: 'the row it stands under stands for the folded one');
  });

  // Harm: a token goes to an address that only looks like the forge.
  testWidgets('a token is handed on only for a forge named as an https origin alone', (tester) async {
    await start(tester);
    for (final origin in ['https://github.com:443', 'https://user@github.com', 'http://github.com', 'https://']) {
      expect(await host.handOnForgeToken(World.machines.current.name, origin), isFalse, reason: origin);
    }
    expect(World.backend.storeAsked, isEmpty);
    // Held on Windows: this computer is a WSL distribution there, which this fleet does not list.
  }, skip: Platform.isWindows);

  // Harm: a vault still shut reads as open because its terminal ended.
  test('a vault stands open only where this computer says so once the unlock ended', () async {
    expect(await openedVaultHere(() async {}, () async => true), isTrue);
    expect(await openedVaultHere(() async {}, () async => false), isFalse);
    var asked = false;
    expect(await openedVaultHere(() async => throw StateError('closed'), () async => asked = true), isFalse);
    expect(asked, isFalse);
  });

  testWidgets('a place is kept over a restart', (tester) async {
    await start(tester);
    await tester.tap(row('one', null, 'first'));
    await World.settle(tester);
    await World.restartApp(tester);
    await World.settle(tester);
    expect(World.shell.place.block, 'one');
    expect(find.text('page first'), findsOneWidget);
  });

  testWidgets('a command is found and run', (tester) async {
    await start(tester);
    var ran = 0;
    block.commandsOn[null] = [BlockCommand(id: 'do', label: 'Do the thing', run: () async => ran++)];
    await World.rebuild(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('command-query')), 'Do the thing');
    await World.settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Do the thing'));
    await World.settle(tester);
    expect(ran, 1);
  });

  group('leaving', () {
    // Harm: what the person typed into a block's page goes without a word.
    testWidgets('a block that says no keeps its page, also from another block', (tester) async {
      await start(tester, second: 'two');
      await tester.tap(row('one', null, 'first'));
      await World.settle(tester);
      var asked = 0;
      block
        ..asksToLeave = true
        ..leaving = (_) async {
          asked++;
          return false;
        };
      await tester.ensureVisible(row('two', null, 'second'));
      await World.settle(tester);
      await tester.tap(row('two', null, 'second'));
      await World.settle(tester);
      expect(World.shell.place.block, 'one');
      await tester.ensureVisible(find.byKey(const ValueKey('rail work')));
      await tester.tap(find.byKey(const ValueKey('rail work')));
      await World.settle(tester);
      expect(World.shell.place.block, 'one');
      expect(asked, 2);
      block.leaving = (_) async => true;
      await tester.ensureVisible(row('two', null, 'second'));
      await World.settle(tester);
      await tester.tap(row('two', null, 'second'));
      await World.settle(tester);
      expect(World.shell.place.block, 'two');
    });

    // Harm: closing the window asks in the words for leaving a page, so the person does not know the window goes.
    testWidgets('a block is told whether the window closes or a page is left', (tester) async {
      await start(tester, second: 'two');
      await tester.tap(row('one', null, 'first'));
      await World.settle(tester);
      block
        ..asksToLeave = true
        ..leaving = (_) async => false;
      await tester.ensureVisible(row('two', null, 'second'));
      await World.settle(tester);
      await tester.tap(row('two', null, 'second'));
      await World.settle(tester);
      expect(block.closings, [false]);
      final exit = tester.binding.handleRequestAppExit();
      await World.settle(tester);
      expect(await exit, AppExitResponse.cancel);
      expect(block.closings, [false, true]);
    });

    // Harm: one block that never answers keeps the window open for ever.
    testWidgets('a block that never answers can be closed over, asked plainly', (tester) async {
      await start(tester);
      block
        ..asksToLeave = true
        ..leaving = (_) => Completer<bool>().future;
      unawaited(tester.binding.handleRequestAppExit());
      await World.settle(tester);
      final second = tester.binding.handleRequestAppExit();
      await World.settle(tester);
      expect(find.byKey(const Key('block-leave-anyway')), findsOneWidget);
      await tester.tap(find.text('Stay'));
      await World.settle(tester);
      expect(await second, AppExitResponse.cancel);
    });
  });

  // Harm: an error in the block's question throws away what the person typed, or holds them on its page for ever.
  testWidgets('a leave question that fails is asked by the window', (tester) async {
    await start(tester, second: 'two');
    await tester.tap(row('one', null, 'first'));
    await World.settle(tester);
    block
      ..asksToLeave = true
      ..leaving = (_) async => throw StateError('broken question');
    await tester.ensureVisible(row('two', null, 'second'));
    await World.settle(tester);
    await tester.tap(row('two', null, 'second'));
    await World.settle(tester);
    await tester.tap(find.text('Stay'));
    await World.settle(tester);
    expect(World.shell.place.block, 'one');
    final closing = tester.binding.handleRequestAppExit();
    await World.settle(tester);
    expect(find.byKey(const Key('block-leave-anyway')), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await World.settle(tester);
    expect(await closing, AppExitResponse.cancel);
    await tester.ensureVisible(row('two', null, 'second'));
    await World.settle(tester);
    await tester.tap(row('two', null, 'second'));
    await World.settle(tester);
    await tester.tap(find.text('Leave anyway'));
    await World.settle(tester);
    expect(World.shell.place.block, 'two');
  });

  // Harm: a late yes closes the window after the person chose to stay.
  testWidgets('an answer that comes after the window asked itself says nothing', (tester) async {
    await start(tester);
    final late = Completer<bool>();
    block
      ..asksToLeave = true
      ..leaving = (_) => late.future;
    final first = tester.binding.handleRequestAppExit();
    await World.settle(tester);
    final second = tester.binding.handleRequestAppExit();
    await World.settle(tester);
    await tester.tap(find.text('Stay'));
    await World.settle(tester);
    late.complete(true);
    await World.settle(tester);
    expect(await first, AppExitResponse.cancel);
    expect(await second, AppExitResponse.cancel);
  });

  // Harm: the page moves away under the question whether it may be left.
  testWidgets('a terminal opened from a page that asks leaves it only once it agreed', (tester) async {
    await start(tester);
    block.aboves = (place) => place.place == 'first' ? const BlockPlace(place: 'above') : null;
    await tester.tap(row('one', null, 'first'));
    await World.settle(tester);
    final answer = Completer<bool>();
    block
      ..asksToLeave = true
      ..leaving = (_) => answer.future;
    final machine = World.machines.current;
    final task = World.machines.of(machine).tasks.first;
    host.openTerminal(BlockTask(machine: machine.name, project: task.project, name: task.name));
    await World.settle(tester);
    expect(World.shell.place.blockPlace, const BlockPlace(place: 'first'));
    answer.complete(true);
    await World.settle(tester);
    expect(World.shell.section, Section.work);
  });

  // Harm: a wizard whose step fails has no way out.
  testWidgets('a wizard step that throws leaves the way out', (tester) async {
    await start(tester);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    final shown = host.wizard(
      tester.element(find.text('page first')),
      title: 'A wizard',
      steps: [
        BlockWizardStep(
          title: 'One',
          panel: (_) => throw StateError('broken panel'),
          check: () => throw StateError('broken check'),
          summary: () => throw StateError('broken summary'),
          shown: () => throw StateError('broken shown'),
        ),
      ],
      changes: ChangeNotifier(),
      startLabel: () => throw StateError('broken label'),
      start: () async => true,
      canCancel: () => throw StateError('broken cancel'),
    );
    await World.settle(tester);
    expect(find.byKey(const Key('block-failed')), findsOneWidget);
    await tester.tap(find.byKey(const Key('wizard-leave')));
    await World.settle(tester);
    expect(await shown, isFalse);
  });

  // Harm: a block's head or lead that throws takes the wizard down, or the way out with it.
  testWidgets("a block's wizard whose head and lead throw keeps its pages and its way out", (tester) async {
    await start(tester);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    final shown = host.wizard(
      tester.element(find.text('page first')),
      title: 'A wizard',
      steps: [
        BlockWizardStep(title: 'One', panel: (_) => const Text('panel one'), check: () => null, summary: () => ['one']),
      ],
      changes: ChangeNotifier(),
      startLabel: () => 'Start',
      start: () async => true,
      canCancel: () => true,
      head: () => throw StateError('broken head'),
      lead: (_) => throw StateError('broken lead'),
    );
    await World.settle(tester);
    expect(find.text('panel one'), findsOneWidget);
    expect(find.byKey(const Key('wizard-head')), findsNothing, reason: 'a head that throws stands as none');
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);
    expect(find.byKey(const Key('block-failed')), findsOneWidget, reason: 'the lead that threw stays with the block');
    expect(tester.widget<Text>(find.byKey(const ValueKey<String>('start-answer One'))).data, 'one');
    expect(find.byKey(const Key('wizard-start')), findsOneWidget);
    await tester.tap(find.byKey(const Key('wizard-leave')));
    await World.settle(tester);
    expect(await shown, isFalse);
  });

  // Harm: a block's wizard does not say which page it is on or what the work is, so the person starts work they did
  // not mean.
  testWidgets("a block's wizard marks its page, its head under the title, and its lead above every answer", (
    tester,
  ) async {
    await start(tester, width: 1280);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    final shown = host.wizard(
      tester.element(find.text('page first')),
      title: 'Start work',
      steps: [
        BlockWizardStep(
          title: 'Where',
          panel: (_) => const Text('panel where'),
          check: () => null,
          summary: () => ['on mock', 'state Implementing'],
        ),
        BlockWizardStep(
          title: 'Limits',
          panel: (_) => const Text('panel limits'),
          check: () => null,
          summary: () => ['42 tasks'],
        ),
      ],
      changes: ChangeNotifier(),
      startLabel: () => 'Start 7 tasks',
      start: () async => true,
      canCancel: () => true,
      head: () => 'Story ST1 on demo',
      lead: (_) => const Text('You release 42 tasks'),
    );
    await World.settle(tester);
    Text next() =>
        tester.widget<Text>(find.descendant(of: find.byKey(const Key('wizard-next')), matching: find.byType(Text)));
    expect(find.bySemanticsLabel(RegExp('^Step 1 of 3: Where')), findsOneWidget);
    expect(next().data, 'Next');
    expect(tester.widget<Text>(find.byKey(const Key('wizard-head'))).data, 'Story ST1 on demo');
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);
    expect(find.bySemanticsLabel(RegExp('^Step 2 of 3: Limits')), findsOneWidget);
    expect(next().data, 'Check and start');
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);
    expect(find.bySemanticsLabel(RegExp('^Step 3 of 3: Check and start')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('wizard-head'))).data, 'Story ST1 on demo');
    final rows = find.byType(ReviewedStep);
    expect(find.text('You release 42 tasks'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('You release 42 tasks')).dy,
      lessThanOrEqualTo(tester.getTopLeft(rows).dy),
      reason: 'the lead stands above the rows',
    );
    for (final text in ['Where', 'on mock\nstate Implementing', 'Limits', '42 tasks']) {
      expect(
        find.descendant(of: rows, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
    await tester.tap(find.byKey(const ValueKey<String>('wizard-step 1')));
    await World.settle(tester);
    expect(find.text('panel where'), findsOneWidget, reason: 'its mark leads back to a step');
    await tester.tap(find.byKey(const Key('wizard-leave')));
    await World.settle(tester);
    expect(await shown, isFalse);
  });

  // Harm: a button that promises the check of the answers while a step is still to come, or the other way round.
  testWidgets("a block's wizard names the check on the button that leads to it, as steps come and go", (tester) async {
    await start(tester, width: 1280);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    final more = ValueNotifier(false);
    addTearDown(more.dispose);
    final shown = host.wizard(
      tester.element(find.text('page first')),
      title: 'A wizard',
      steps: [
        BlockWizardStep(title: 'One', panel: (_) => const Text('panel one'), check: () => null, summary: () => ['one']),
        BlockWizardStep(
          title: 'Two',
          panel: (_) => const Text('panel two'),
          check: () => null,
          summary: () => ['two'],
          shown: () => more.value,
        ),
      ],
      changes: more,
      startLabel: () => 'Start',
      start: () async => true,
      canCancel: () => true,
    );
    await World.settle(tester);
    Finder says(String words) => find.descendant(of: find.byKey(const Key('wizard-next')), matching: find.text(words));
    expect(says('Check and start'), findsOneWidget);
    more.value = true;
    await World.settle(tester);
    expect(says('Next'), findsOneWidget);
    await tester.tap(find.byKey(const Key('wizard-leave')));
    await World.settle(tester);
    expect(await shown, isFalse);
  });

  // Harm: an answer stands on the last page and is started with, though its check never ran.
  testWidgets('a step a block adds to its list later is neither asked nor shown as answered', (tester) async {
    await start(tester, width: 1280);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    final changes = ValueNotifier(0);
    addTearDown(changes.dispose);
    BlockWizardStep step(String name, {String? wrong}) => BlockWizardStep(
      title: name,
      panel: (_) => Text('panel $name'),
      check: () => wrong,
      summary: () => ['is $name'],
    );
    final steps = [step('One')];
    final shown = host.wizard(
      tester.element(find.text('page first')),
      title: 'A wizard',
      steps: steps,
      changes: changes,
      startLabel: () => 'Start',
      start: () async => true,
      canCancel: () => true,
    );
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);
    steps.add(step('Two', wrong: 'Two does not hold.'));
    changes.value++;
    await World.settle(tester);
    expect(find.text('is One'), findsOneWidget);
    expect(find.text('is Two'), findsNothing);
    await tester.tap(find.byKey(const Key('wizard-leave')));
    await World.settle(tester);
    expect(await shown, isFalse);
  });

  // Harm: on a narrow window a long title or line is cut, or the way out scrolls away.
  testWidgets("at 390 a block's wizard cuts nothing and keeps its buttons in sight", (tester) async {
    await start(tester, width: 390, height: 844);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    final long = 'a long line ' * 12;
    final shown = host.wizard(
      tester.element(find.text('page first')),
      title: 'Start work on a story with a long name',
      steps: [
        for (final name in ['Where', 'How', 'Who', 'Reading', 'Limits'])
          BlockWizardStep(
            title: name,
            panel: (_) => Column(children: [for (var i = 0; i < 30; i++) Text('$name $i')]),
            check: () => null,
            summary: () => [long, long],
          ),
      ],
      changes: ChangeNotifier(),
      startLabel: () => 'Start 7 tasks',
      start: () async => true,
      canCancel: () => true,
      head: () => long,
    );
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Material)).first).width,
      lessThanOrEqualTo(390 - 2 * Space.wide),
    );
    bool inSight(Finder finder) => tester.getRect(finder).bottom <= 844 && tester.getRect(finder).top >= 0;
    expect(inSight(find.byKey(const Key('wizard-next'))), isTrue);
    expect(inSight(find.byKey(const Key('wizard-leave'))), isTrue);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const Key('wizard-next')));
      await World.settle(tester);
    }
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel(RegExp('^Step 6 of 6: Check and start')), findsOneWidget);
    for (final name in ['Where', 'How', 'Who', 'Reading', 'Limits']) {
      final answer = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byKey(ValueKey<String>('start-answer $name')), matching: find.byType(RichText)),
      );
      expect(answer.didExceedMaxLines, isFalse, reason: 'the answer to $name stands whole');
    }
    expect(inSight(find.byKey(const Key('wizard-start'))), isTrue);
    await tester.tap(find.byKey(const Key('wizard-leave')));
    await World.settle(tester);
    expect(await shown, isFalse);
  });

  // Harm: what the person typed into a block's page is gone once they look at the start they pressed for.
  testWidgets('a page stays built beneath the operation of a start pressed on it', (tester) async {
    await start(tester);
    block.pages = (place, frame) => const _Counted();
    await tester.tap(row('one', null, 'first'));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('count-up')));
    await World.settle(tester);
    expect(find.text('counted 1'), findsOneWidget);
    final says = StreamController<Object>();
    addTearDown(says.close);
    final operation = World.operations.run(title: 'A start', output: says.stream);
    World.shell.openOperation(operation.id);
    await World.settle(tester);
    expect(find.text('counted 1'), findsNothing, reason: 'the operation is over the page');
    World.shell.close();
    await World.settle(tester);
    expect(find.text('counted 1'), findsOneWidget);
  });

  // Harm: a block's number beside Needs you reads as things waiting on a Needs you page that says nothing waits.
  testWidgets('a block counts on its own row with its words, and nothing of it stands beside Needs you', (
    tester,
  ) async {
    await start(tester);
    block.entries(null).value = const [
      BlockEntry(
        id: 'first',
        place: 'first',
        label: 'First row',
        icon: Icons.extension,
        count: 2,
        countWords: '2 wait',
      ),
    ];
    await World.settle(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('rail attention')), matching: find.text('2')), findsNothing);
    expect(find.descendant(of: row('one', null, 'first'), matching: find.byTooltip('2 wait')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^First row, 2 wait')), findsOneWidget);
    await tester.tap(find.byTooltip('2 wait'));
    await World.settle(tester);
    expect(host.place, const BlockPlace(place: 'first'));
  });

  testWidgets('a level a block refuses at start is said once and shown in the log level menu until one is taken', (
    tester,
  ) async {
    var refuse = true;
    await start(
      tester,
      leveling: (level) =>
          refuse ? const BlockLevelAnswer(null, whyNot: 'one of another window set it') : BlockLevelAnswer(level),
    );
    const line = 'One keeps its own log level: one of another window set it';
    expect(block.levels, hasLength(1));
    expect(
      find.descendant(of: find.byKey(const Key('log-said')), matching: find.textContaining(line)),
      findsNothing,
      reason: 'at the start the menu says it, no bar over the window',
    );
    await tester.tap(find.byKey(const Key('options-menu')));
    await World.settle(tester);
    await tester.tap(find.widgetWithText(SubmenuButton, 'Log level'));
    await World.settle(tester);
    expect(find.widgetWithText(MenuItemButton, line), findsOneWidget);
    refuse = false;
    await tester.tap(find.byKey(const Key('log.level.debug')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('options-menu')));
    await World.settle(tester);
    await tester.tap(find.widgetWithText(SubmenuButton, 'Log level'));
    await World.settle(tester);
    expect(find.widgetWithText(MenuItemButton, line), findsNothing);
    expect(find.byKey(const Key('log.level.debug')), findsOneWidget);
  });

  // Harm: a long reason makes the submenu cover the window, and its end is cut off, so nobody reads why.
  testWidgets('a long reason why a block keeps its level wraps in the submenu, no wider than its levels', (
    tester,
  ) async {
    var whyNot = 'x';
    await start(tester, leveling: (level) => BlockLevelAnswer(null, whyNot: whyNot));
    Future<double> submenuWidth() async {
      await tester.tap(find.byKey(const Key('options-menu')));
      await World.settle(tester);
      await tester.tap(find.widgetWithText(SubmenuButton, 'Log level'));
      await World.settle(tester);
      return tester.getSize(find.byKey(const Key('log.level.info'))).width;
    }

    final usual = await submenuWidth();
    whyNot =
        'the planner on this computer was started by another account with a level of its own, which only that account '
        'changes, and it takes no other until it is started again with the settings of this window, or until that '
        'account gives the level up, after which the next choice here is taken as usual';
    await tester.tap(find.byKey(const Key('log.level.warn')));
    await World.settle(tester);
    expect(await submenuWidth(), usual);
    final line = find.text('One keeps its own log level: $whyNot');
    final entry = find.ancestor(of: line, matching: find.byType(MenuItemButton));
    expect(tester.getSize(entry).width, usual);
    expect(line, findsOneWidget, reason: 'none of it is cut');
    final oneLine = tester.getSize(find.text('WARN')).height;
    expect(tester.getSize(line).height, greaterThan(5 * oneLine), reason: 'it wraps');
    expect(tester.getRect(entry).contains(tester.getRect(line).bottomRight - const Offset(1, 1)), isTrue);
    expect(tester.getRect(line).bottom, lessThanOrEqualTo(800));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a block says its lines in About, its logs in the finder and its level', (tester) async {
    await start(tester, second: 'two');
    block
      ..about.value = ['One 1.2.3']
      ..logFiles = ['/var/one.log']
      ..leveling = (level) => const BlockLevelAnswer(null, whyNot: 'one of another window set it');
    Future<void> runFound(String words) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await World.settle(tester);
      await tester.enterText(find.byKey(const Key('command-query')), words);
      await World.settle(tester);
    }

    await runFound('/var/one.log');
    expect(find.text('Open the log of One: /var/one.log'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await World.settle(tester);
    await runFound('Log level: debug');
    await tester.tap(find.byType(ListTile).first);
    await World.settle(tester);
    expect(block.levels, hasLength(2), reason: 'the start and the choice');
    expect(other.levels, hasLength(2));
    expect(find.textContaining('One keeps its own log level: one of another window set it'), findsWidgets);
    await tester.tap(find.byTooltip('About Porelo').first);
    await World.settle(tester);
    expect(find.text('One 1.2.3'), findsOneWidget);
  });

  testWidgets('a page draws at 390 wide with nothing clipped, and the keyboard reaches it and leaves it', (
    tester,
  ) async {
    await start(tester, width: 390);
    block.pages = (place, frame) => Center(
      child: TextButton(key: const Key('in-block'), onPressed: () {}, child: const Text('Press')),
    );
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    bool inBlock() {
      final focused = FocusManager.instance.primaryFocus?.context;
      return focused != null &&
          find.byKey(const Key('in-block')).evaluate().any((each) {
            var found = false;
            focused.visitAncestorElements((above) {
              if (above == each) found = true;
              return !found;
            });
            return found;
          });
    }

    var reached = false, left = false;
    for (var n = 0; n < 40 && !left; n++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (inBlock()) reached = true;
      if (reached && !inBlock()) left = true;
    }
    expect(reached, isTrue);
    expect(left, isTrue);
  });
}

class _Broken extends FakeBlock {
  _Broken() : super(id: 'one', name: 'One');

  @override
  ValueNotifier<List<BlockEntry>> entries(String? machine) => throw StateError('no rows');
}

class _Counted extends StatefulWidget {
  const _Counted();

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  int _count = 0;

  @override
  Widget build(BuildContext context) =>
      TextButton(key: const Key('count-up'), onPressed: () => setState(() => _count++), child: Text('counted $_count'));
}
