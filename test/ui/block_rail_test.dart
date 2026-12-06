import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/shell_rail.dart';

const _machine = Machine(name: 'box', socketPath: '/run/box');

BlockEntry _entry(String id, String label, {String? parent, int? count, String? badge}) =>
    BlockEntry(id: id, place: id, label: label, icon: Icons.extension, parent: parent, count: count, badge: badge);

void main() {
  Future<void> show(
    WidgetTester tester, {
    required List<RailBlock> blocks,
    Set<String> folded = const {'machines'},
    void Function(ShellPlace, bool)? onPlace,
    double width = 1280,
  }) async {
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShellRail(
            section: Section.work,
            place: const ShellPlace(Section.work),
            foldedOpen: folded,
            onPlace: onPlace,
            blocks: blocks,
            machineEntries: const [(machine: _machine, state: null)],
            running: 0,
            work: 0,
            needing: 0,
            machines: 1,
            projects: 0,
            width: width < 600 ? width : 280,
            onGo: (_) {},
            onRefresh: () {},
            onStopEverywhere: null,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder row(String? machine, String place) => find.byKey(ValueKey('rail ${ShellPlace.blockKey('b', machine, place)}'));

  // Harm: a block compiled in has no way to be reached, or its row stands under the wrong machine.
  testWidgets('a block has rows at the top and under its machine, each leading to its own place', (tester) async {
    final chosen = <ShellPlace>[];
    await show(
      tester,
      blocks: [
        (block: 'b', machine: null, entries: [_entry('top', 'Top row')]),
        (block: 'b', machine: 'box', entries: [_entry('here', 'On the box')]),
        (block: 'b', machine: 'gone', entries: [_entry('lost', 'On another')]),
      ],
      folded: {'machines', ShellPlace.machineKey('box')},
      onPlace: (place, _) => chosen.add(place),
    );
    expect(find.text('On another'), findsNothing);
    await tester.tap(row(null, 'top'));
    await tester.ensureVisible(row('box', 'here'));
    await tester.pump();
    await tester.tap(row('box', 'here'));
    expect(chosen.map((each) => (each.block, each.blockPlace?.machine, each.blockPlace?.place)), [
      ('b', null, 'top'),
      ('b', 'box', 'here'),
    ]);
  });

  // Harm: a count nobody has read is shown as 0, so a person believes nothing waits.
  testWidgets('an unknown count shows none, a count of 0 shows 0', (tester) async {
    await show(
      tester,
      blocks: [
        (block: 'b', machine: null, entries: [_entry('unknown', 'Unknown'), _entry('none', 'None', count: 0)]),
      ],
    );
    expect(find.descendant(of: row(null, 'unknown'), matching: find.text('0')), findsNothing);
    expect(find.descendant(of: row(null, 'unknown'), matching: find.text('?')), findsNothing);
    expect(find.descendant(of: row(null, 'none'), matching: find.text('0')), findsOneWidget);
  });

  // Harm: a row naming itself as its parent hangs the window while it draws the rail.
  testWidgets('a row under itself or under none of the block is left out, its neighbor stands', (tester) async {
    await show(
      tester,
      blocks: [
        (
          block: 'b',
          machine: null,
          entries: [
            _entry('loop', 'Loop', parent: 'loop'),
            _entry('orphan', 'Orphan', parent: 'x'),
            _entry('ok', 'Fine'),
          ],
        ),
      ],
      folded: {ShellPlace.blockKey('b', null, 'loop')},
    );
    expect(find.text('Loop'), findsNothing);
    expect(find.text('Orphan'), findsNothing);
    expect(find.text('Fine'), findsOneWidget);
  });

  // Harm: a number on a block's row says nothing of what it counts to a person who cannot see it or points at it.
  testWidgets('a count on a row says what it counts and leads to its place, nothing clipped at 390 wide', (
    tester,
  ) async {
    final chosen = <ShellPlace>[];
    await show(
      tester,
      blocks: [
        (
          block: 'b',
          machine: null,
          entries: const [
            BlockEntry(
              id: 'top',
              place: 'review',
              label: 'A row with a rather long label',
              icon: Icons.extension,
              count: 3,
              countWords: '3 wait',
              badge: 'new',
            ),
            BlockEntry(id: 'none', place: 'none', label: 'No count', icon: Icons.extension, countWords: 'unsaid'),
          ],
        ),
      ],
      onPlace: (place, _) => chosen.add(place),
      width: 390,
    );
    expect(find.bySemanticsLabel(RegExp('^A row with a rather long label, 3 wait')), findsOneWidget);
    expect(find.byTooltip('unsaid'), findsNothing, reason: 'words for a count that is not there are said of nothing');
    await tester.tap(find.byTooltip('3 wait'));
    expect(chosen.map((each) => each.blockPlace?.place), ['review']);
    expect(tester.takeException(), isNull);
  });

  group('the saved place', () {
    const place = ShellPlace(
      Section.block,
      block: 'b',
      blockPlace: BlockPlace(machine: 'box', place: 'p/1?x'),
    );

    // Harm: after a restart the person is somewhere else, or on another machine's page.
    test('of a block comes back as it was, its text unread', () {
      final before = ShellModel()..restoreNavigation(const {}, const [_machine], _machine);
      before.choosePlace(place);
      final after = ShellModel()
        ..restoreNavigation(before.navigation, const [_machine], _machine, hasBlock: (id) => id == 'b');
      expect(after.place.key, place.key);
    });

    // Harm: a place of a block this build lacks throws at the start, and the window never opens.
    test('of an unknown block, a machine gone or a wrong shape is dropped', () {
      final saved = (ShellModel()..choosePlace(place)).navigation;
      for (final (kept, knows) in [
        (saved, false),
        ({...saved, 'blockMachine': 'gone'}, true),
        ({...saved, 'blockPlace': 7}, true),
        ({...saved, 'blockMachine': 7}, true),
        ({...saved, 'block': null}, true),
      ]) {
        final shell = ShellModel()..restoreNavigation(kept, const [_machine], _machine, hasBlock: (_) => knows);
        expect(shell.section, Section.work, reason: '$kept');
        expect(shell.place.block, isNull);
      }
    });
  });
}
