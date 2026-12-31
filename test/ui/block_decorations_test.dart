import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart' show Appearance;
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/panes.dart' show WorkDetail;

import '../features/support/world.dart';
import '../support/said.dart';

class _Tasks extends ValueNotifier<int> {
  _Tasks() : super(0);

  bool get listenedTo => hasListeners;
}

class _Panels extends ValueNotifier<List<BlockPanel>> {
  _Panels() : super(const []);

  bool broken = false;

  @override
  List<BlockPanel> get value => broken ? throw StateError('no panels') : super.value;

  void fail() {
    broken = true;
    notifyListeners();
  }
}

/// A block that counts how often it is asked for a task, and can refuse to answer.
class _Block extends FakeBlock {
  _Block(String id) : super(id: id, name: 'Block $id');

  final asked = <BlockTask>[];
  bool throws = false;

  @override
  // ignore: overridden_fields
  final _Panels panels = _Panels();

  @override
  // ignore: overridden_fields
  final _Tasks tasks = _Tasks();

  @override
  Map<BlockSlot, WidgetBuilder> decorate(BlockTask task) {
    asked.add(task);
    if (throws) throw StateError('no decorations');
    return super.decorate(task);
  }

  @override
  BlockTaskFacts? taskFacts(BlockTask task) => throws ? throw StateError('no facts') : super.taskFacts(task);

  @override
  Set<BlockReported> reports(BlockTask task) => throws ? throw StateError('no reports') : super.reports(task);

  void say() => tasks.value++;
}

void main() {
  const name = 'porelo-checkout-shell';
  const otherName = 'porelo-checkout-migrate';
  late _Block block;
  late _Block other;
  late BlockHost host;

  Future<void> start(WidgetTester tester, {double width = 1280, List<Task>? tasks}) async {
    await World.startBackend(tasks ?? World.work);
    World.makeBlocks = (hostOf) {
      host = hostOf('one');
      block = _Block('one');
      other = _Block('two');
      return [block, other];
    };
    await World.startApp(tester);
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> toWork(WidgetTester tester) async {
    World.shell.goTo(Section.work);
    await World.settle(tester);
  }

  BlockTask task(String name, {String? machine}) =>
      BlockTask(machine: machine ?? World.machines.current.name, project: 'checkout', name: name);

  Map<BlockSlot, WidgetBuilder> all(String words) => {
    for (final slot in BlockSlot.values) slot: (_) => TextButton(onPressed: () {}, child: Text('$words ${slot.name}')),
  };

  Finder tile(String name, [String? machine]) =>
      find.byKey(ValueKey('tile ${machine ?? World.machines.current.name} $name'));

  Future<void> addElsewhere(WidgetTester tester) async {
    World.elsewhere.publish(World.work);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/tmp/world-elsewhere.sock'));
    await World.settle(tester);
  }

  // Harm: work on one machine is shown, and acted on, as what a block says of another machine's.
  testWidgets('a decoration of one machine\'s task is never on another\'s of the same name', (tester) async {
    await start(tester);
    final here = World.machines.current.name;
    await addElsewhere(tester);
    block.decorations[task(name, machine: 'elsewhere')] = all('of elsewhere');
    block.decorations[BlockTask(machine: here, project: 'another', name: name)] = all('of another project');
    block.say();
    await toWork(tester);
    expect(find.descendant(of: tile(name, 'elsewhere'), matching: find.text('of elsewhere rowLine')), findsOneWidget);
    expect(find.text('of elsewhere rowLine'), findsOneWidget);
    expect(find.textContaining('of another project'), findsNothing);
  });

  // Harm: what a block changed stays as it was, or a task shows what it no longer has.
  testWidgets('it is drawn anew when its block says so, and goes when it is gone', (tester) async {
    await start(tester);
    await toWork(tester);
    expect(find.text('first rowLine'), findsNothing);
    block.decorations[task(name)] = all('first');
    block.say();
    await World.settle(tester);
    expect(find.text('first rowLine'), findsOneWidget);
    expect(find.text('first rowTrailing'), findsOneWidget);
    block.decorations.clear();
    block.say();
    await World.settle(tester);
    expect(find.textContaining('first row'), findsNothing);
  });

  // Harm: a window without a word of any block moves what people know the place of.
  testWidgets('a task no block decorates looks as without a block, beside a decorated one', (tester) async {
    await start(tester);
    await toWork(tester);
    final bare = tester.getSize(tile(otherName));
    final decorated = tester.getSize(tile(name));
    block.decorations[task(name)] = all('x');
    block.say();
    await World.settle(tester);
    expect(tester.getSize(tile(otherName)), bare);
    expect(tester.getSize(tile(name)).height, greaterThan(decorated.height));
    expect(find.descendant(of: tile(otherName), matching: find.textContaining('x row')), findsNothing);
  });

  testWidgets('a task\'s page carries its head and its fields', (tester) async {
    await start(tester);
    block.decorations[task(name)] = all('page');
    block.say();
    host.openTask(task(name));
    await World.settle(tester);
    expect(find.text('page pageHeader'), findsOneWidget);
    // The page's own: every selectable value on it scrolls too.
    final page = find.descendant(of: find.byType(WorkDetail), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('page detailFields'), 200, scrollable: page);
    expect(find.text('page detailFields'), findsOneWidget);
    expect(find.text('page rowLine'), findsNothing);
    block.decorations.clear();
    block.say();
    await World.settle(tester);
    expect(find.textContaining('page '), findsNothing);
  });

  testWidgets('a row of Needs you carries its task\'s line and end', (tester) async {
    await start(tester);
    block.decorations[task(name)] = all('asked');
    block.say();
    World.backend.asking.add(World.blocked('api.example.test:443'));
    World.shell.goTo(Section.attention);
    await World.settle(tester);
    final row = find.byWidgetPredicate((each) => '${each.key}'.contains('attention-row question '));
    expect(find.descendant(of: row, matching: find.text('asked rowLine')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('asked rowTrailing')), findsOneWidget);
  });

  // Harm: one block's fault takes the tasks, or another block's word on them, off the page.
  testWidgets('a block that throws leaves the tasks and its neighbors, and is logged', (tester) async {
    await start(tester);
    block.throws = true;
    other.decorations[task(name)] = {
      BlockSlot.rowLine: (_) => const Text('beside'),
      BlockSlot.rowTrailing: (_) => throw StateError('broken element'),
    };
    block.say();
    other.say();
    await toWork(tester);
    expect(tile(otherName), findsOneWidget);
    expect(find.text('beside'), findsOneWidget);
    expect(find.byKey(const Key('block-failed')), findsOneWidget);
    expect(World.blockLog.join(), allOf(contains('no decorations'), contains('no facts'), contains('broken element')));
  });

  group('an end', () {
    void ended(WidgetTester tester) => World.theWorkIs(
      name,
      activity: 'ENDED',
      agentEnded: <String, dynamic>{
        'at': '2026-10-03T12:57:30Z',
        'finished': false,
        'error': 'This request requires more credits',
        'source': 'provider',
        'status': 402,
        'unpushed': 0,
      },
    );
    Finder own() => find.byKey(ValueKey('attention-row ended ${World.machines.current.name}/$name'));

    Future<void> reported(WidgetTester tester) async {
      block.reported[task(name)] = {BlockReported.end};
      block.panels.value = [
        FakePanel(
          id: 'end',
          machine: World.machines.current.name,
          since: DateTime.utc(2026),
          title: 'It ended',
          builder: (_) => const Text('it ended'),
        ),
      ];
      block.say();
      await World.settle(tester);
    }

    // Harm: one end stands twice, so a person settles it twice, or believes two pieces of work failed.
    testWidgets('a block reports is one row, and is not said to be resolved', (tester) async {
      await start(tester);
      ended(tester);
      World.shell.goTo(Section.attention);
      await World.settle(tester);
      expect(own(), findsOneWidget);
      await reported(tester);
      expect(own(), findsNothing);
      expect(find.text('it ended'), findsOneWidget);
      expect(find.byKey(const Key('recently-resolved')), findsNothing);
    });

    // Harm: another machine's end goes unseen, since a block reports one of the same name.
    testWidgets('on another machine keeps the window\'s own row', (tester) async {
      await start(tester);
      await addElsewhere(tester);
      ended(tester);
      block.reported[task(name, machine: 'elsewhere')] = {BlockReported.end};
      block.say();
      World.shell.goTo(Section.attention);
      await World.settle(tester);
      expect(own(), findsOneWidget);
    });

    // Harm: work waits on an answer nobody is asked for.
    testWidgets('it reports hides no question of the same task', (tester) async {
      await start(tester);
      ended(tester);
      await reported(tester);
      World.backend.asking.add(World.blocked('api.example.test:443'));
      World.shell.goTo(Section.attention);
      await World.settle(tester);
      expect(find.byWidgetPredicate((each) => '${each.key}'.contains('attention-row question ')), findsOneWidget);
    });

    // Harm: an end is lost, as the block that reports it cannot bring its row.
    testWidgets('a block reports while its panels cannot be read is the window\'s own too', (tester) async {
      await start(tester);
      ended(tester);
      await reported(tester);
      World.shell.goTo(Section.attention);
      block.panels.fail();
      await World.settle(tester);
      expect(own(), findsOneWidget);
    });

    // Harm: an end is lost, as neither the block nor the window says it.
    testWidgets('a block reports and cannot say is the window\'s own again', (tester) async {
      await start(tester);
      ended(tester);
      await reported(tester);
      World.shell.goTo(Section.attention);
      block.throws = true;
      block.say();
      await World.settle(tester);
      expect(own(), findsOneWidget);
    });
  });

  // Harm: work that only reads is said to wait at a gate, or work that pushes loses its gate's line.
  for (final (rights, line) in [
    (['push'], findsOneWidget),
    (<String>[], findsNothing),
  ]) {
    testWidgets('the machine\'s rights $rights hold over what a block knows of the right to push', (tester) async {
      final some = World.work.firstWhere((each) => each.name == name);
      await start(
        tester,
        tasks: [
          Task.from(said(contract.Task.fromJson, <String, dynamic>{...wire(some), 'rights': rights})),
        ],
      );
      block.facts[task(name)] = BlockTaskFacts(mayPush: rights.isEmpty);
      block.say();
      await toWork(tester);
      await tester.tap(find.byKey(const ValueKey('tile-fold $name')));
      await World.settle(tester);
      expect(find.descendant(of: tile(name), matching: find.byKey(const ValueKey('tile-fact gate'))), line);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('decorated and undecorated at 390 wide, nothing clipped, Tab walks every button, '
        '${dark ? 'dark' : 'light'}', (tester) async {
      await start(tester, width: 390);
      await World.settings.setAppearance(dark ? Appearance.dark : Appearance.light);
      block.decorations[task(name)] = {
        BlockSlot.rowLine: (_) => Wrap(
          children: [
            for (final each in ['One', 'Two']) TextButton(onPressed: () {}, child: Text(each)),
          ],
        ),
        BlockSlot.rowTrailing: (_) => TextButton(onPressed: () {}, child: const Text('Three')),
      };
      block.say();
      await toWork(tester);
      expect(tester.takeException(), isNull);
      expect(World.themeInUse(tester).brightness, dark ? Brightness.dark : Brightness.light);
      expect(tester.getRect(tile(name)).right, lessThanOrEqualTo(390));
      for (final each in ['One', 'Two', 'Three']) {
        expect(tester.getRect(find.widgetWithText(TextButton, each)).right, lessThanOrEqualTo(390));
      }
      final reached = <String>{};
      for (var n = 0; n < 80; n++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final button = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextButton>();
        if (button?.child case Text(:final data?)) reached.add(data);
      }
      expect(reached, containsAll(['One', 'Two', 'Three']));
    });
  }

  // Harm: a page opens on a project the person did not choose.
  testWidgets('a block reads the project chosen on the machine shown', (tester) async {
    await start(tester);
    final told = <String?>[];
    host.chosenProject.addListener(() => told.add(host.chosenProject.value));
    World.fleet.selectProject(null);
    World.fleet.selectProject('checkout');
    expect(host.chosenProject.value, 'checkout');
    World.fleet.selectProject(null);
    expect(host.chosenProject.value, isNull);
    World.fleet.selectProject('checkout');
    expect(told.where((each) => each == 'checkout'), hasLength(greaterThanOrEqualTo(2)));
  });

  // Harm: a person runs a line without the words that say what it does, or a block goes on before it ran.
  // Not on Windows: this computer is a WSL distribution there, which this fleet does not list.
  testWidgets('a terminal opens in the block\'s words and ends once it is closed', (tester) async {
    await start(tester);
    var ended = false;
    unawaited(
      host
          .terminal(
            World.machines.current.name,
            typedLine: 'echo marker',
            title: 'Set up a thing',
            explanation: 'It asks nothing.',
          )
          .then((_) => ended = true),
    );
    await World.settle(tester);
    expect(find.text('Set up a thing'), findsOneWidget);
    expect(find.textContaining('It asks nothing.'), findsOneWidget);
    World.terminals.last.endsWith(0);
    await World.settle(tester);
    expect(ended, isFalse, reason: 'what ran ended, and the person still reads it');
    await tester.tap(find.byKey(const Key('unlock-done')));
    await World.settle(tester);
    expect(ended, isTrue);
  }, skip: Platform.isWindows);

  // Harm: a list of many tasks becomes slow, since every row asks its block again on each draw.
  testWidgets('a hundred tasks ask a block once each, and not again until it speaks', (tester) async {
    final some = World.work.first;
    await start(
      tester,
      tasks: [
        for (var n = 0; n < 100; n++)
          Task.from(
            said(contract.Task.fromJson, <String, dynamic>{
              ...wire(some),
              'name': 'porelo-checkout-t$n',
              'task': 't$n',
            }),
          ),
      ],
    );
    block.asked.clear();
    block.say();
    await toWork(tester);
    final first = block.asked.length;
    for (var n = 0; n < 5; n++) {
      await World.rebuild(tester);
    }
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    final again = block.asked.length - first;
    block.say();
    await World.settle(tester);
    // ignore: avoid_print
    print('decorate calls with 100 tasks: first $first, redrawn $again, after it spoke ${block.asked.length - first}');
    expect(first, lessThanOrEqualTo(100));
    expect(again, 0);
    expect(block.asked.length - first, lessThanOrEqualTo(100));
  });

  // Harm: a closed window is told of tasks for ever.
  testWidgets('nothing is left listening once the window is gone', (tester) async {
    await start(tester);
    await toWork(tester);
    expect(block.tasks.listenedTo, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(block.tasks.listenedTo, isFalse);
  });

  // Harm: a running task's tab leaves out what a block says of it, or shows what a block says of another task.
  testWidgets('a running tab shows what a block says of its task and of no other, at 390 wide', (tester) async {
    await start(tester, width: 390);
    block.decorations[task(name)] = all('tab');
    block.say();
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('work-view-running')));
    await World.settle(tester);
    final here = World.machines.current.name;
    Finder inTab(String work) => find.descendant(
      of: find.byKey(ValueKey<String>('running-tab $here/$work')),
      matching: find.text('tab rowTrailing'),
    );
    expect(inTab(name), findsOneWidget);
    expect(inTab('porelo-billing-shell'), findsNothing);
    expect(find.text('tab rowTrailing'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('the line above a terminal', () {
    const inATerminal = 'porelo-billing-shell';
    BlockTask shell({String? machine}) =>
        BlockTask(machine: machine ?? World.machines.current.name, project: 'billing', name: inATerminal);
    Finder inTheLine(String words) =>
        find.descendant(of: find.byKey(const Key('running-bar')), matching: find.text(words));
    Map<BlockSlot, WidgetBuilder> link(String words, [VoidCallback? press]) => {
      BlockSlot.terminalBar: (_) => TextButton(onPressed: press ?? () {}, child: Text(words)),
    };
    Future<void> choose(WidgetTester tester, String work, [String? machine]) async {
      final tab = find.byKey(ValueKey<String>('running-tab ${machine ?? World.machines.current.name}/$work'));
      await tester.ensureVisible(tab);
      await tester.tap(tab);
      await World.settle(tester);
    }

    Future<void> toRunning(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('work-view-running')));
      await World.settle(tester);
    }

    // Harm: the person lands in the wrong analysis and answers there.
    testWidgets('carries the link of its own machine\'s task alone', (tester) async {
      await start(tester);
      await addElsewhere(tester);
      final pressed = <String>[];
      block.decorations[shell()] = link('Here', () => pressed.add('here'));
      block.decorations[shell(machine: 'elsewhere')] = link('There', () => pressed.add('there'));
      block.say();
      await toRunning(tester);
      await choose(tester, inATerminal);
      expect(inTheLine('Here'), findsOneWidget);
      expect(find.text('There'), findsNothing);
      await tester.tap(inTheLine('Here'));
      await choose(tester, inATerminal, 'elsewhere');
      expect(inTheLine('There'), findsOneWidget);
      expect(find.text('Here'), findsNothing);
      await tester.tap(inTheLine('There'));
      expect(pressed, ['here', 'there']);
    });

    // Harm: the link drops below the names while the key hint takes its place.
    testWidgets('keeps the link beside the names, and what is short of room goes below', (tester) async {
      await start(tester, width: 1280);
      block.decorations[shell()] = link('Open the analysis');
      block.say();
      await toRunning(tester);
      await choose(tester, inATerminal);
      final line = tester.getRect(find.byKey(const Key('running-image-settings')));
      final at = tester.getRect(find.widgetWithText(TextButton, 'Open the analysis'));
      expect(at.center.dy, moreOrLessEquals(line.center.dy, epsilon: 1));
      expect(tester.getRect(inTheLine('Ctrl+PgUp / PgDn: next agent')).bottom, greaterThan(at.center.dy));
    });

    // Harm: a link that leads to another task's page, or a terminal closed for a word of a block.
    testWidgets('follows its block and the tab, and the terminal stays open', (tester) async {
      await start(tester);
      await toRunning(tester);
      await choose(tester, inATerminal);
      final session = World.sessions.current;
      final opened = World.terminals.length;
      expect(session, isNotNull);
      block.decorations[shell()] = link('First');
      block.decorations[task(name)] = link('Of the log');
      block.say();
      await World.settle(tester);
      expect(inTheLine('First'), findsOneWidget);
      block.decorations[shell()] = link('Second');
      block.say();
      await World.settle(tester);
      expect(find.text('First'), findsNothing);
      expect(inTheLine('Second'), findsOneWidget);
      block.decorations.remove(shell());
      block.say();
      await World.settle(tester);
      expect(find.text('Second'), findsNothing);
      expect(World.sessions.current, same(session));
      expect(World.terminals.length, opened);
      await choose(tester, name);
      expect(inTheLine('Of the log'), findsOneWidget);
      await choose(tester, inATerminal);
      expect(find.text('Of the log'), findsNothing);
    });

    // Harm: one block's fault takes the terminal, or another block's link, from the person.
    testWidgets('keeps the terminal and the other links where a block throws, at 390 wide', (tester) async {
      await start(tester, width: 390);
      block.decorations[shell()] = {BlockSlot.terminalBar: (_) => throw StateError('broken link')};
      other.decorations[shell()] = link('Beside');
      block.say();
      other.say();
      await toRunning(tester);
      await choose(tester, inATerminal);
      expect(tester.takeException(), isNull);
      expect(inTheLine('Beside'), findsOneWidget);
      expect(tester.getRect(inTheLine('Beside')).right, lessThanOrEqualTo(390));
      expect(World.sessions.current, isNotNull);
      expect(World.blockLog.join(), contains('broken link'));
    });
  });
}
