import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

BlockEntry _entry(String place, String label, {int? count}) =>
    BlockEntry(id: place, place: place, label: label, icon: Icons.extension, count: count);

void main() {
  late FakeBlock block;
  late FakeBlock other;
  late BlockHost host;

  Future<void> start(WidgetTester tester, {double width = 1280, String? second}) async {
    await World.startBackend(World.work);
    World.makeBlocks = (hostOf) {
      host = hostOf('one');
      block = FakeBlock(id: 'one', name: 'One')..entries(null).value = [_entry('first', 'First row')];
      other = FakeBlock(id: 'two', name: 'Two')..entries(null).value = [_entry('second', 'Second row')];
      return [block, if (second != null) other];
    };
    await World.startApp(tester);
    tester.view
      ..physicalSize = Size(width, 800)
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
      expect(find.byKey(const Key('block-close-anyway')), findsOneWidget);
      await tester.tap(find.text('Stay'));
      await World.settle(tester);
      expect(await second, AppExitResponse.cancel);
    });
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
