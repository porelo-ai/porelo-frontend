import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/session.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/tokens.dart';

import '../features/support/world.dart';

BlockEntry _entry(String place, String label) =>
    BlockEntry(id: place, place: place, label: label, icon: Icons.extension);

/// What a terminal is sent for F6.
const _f6 = '\x1b[17~';

void main() {
  late FakeBlock block;
  late BlockHost host;

  // Wide enough that the page keeps 560 beside the tree and a panel of 560: at 1280 the panel covers the page.
  Future<void> start(WidgetTester tester, {double width = 1500}) async {
    await World.startBackend(World.work);
    World.makeBlocks = (hostOf) {
      host = hostOf('one');
      block = FakeBlock(id: 'one', name: 'One')
        ..entries(null).value = [_entry('first', 'First row')]
        ..pages = (place, frame) => const Column(
          children: <Widget>[
            Text('page first'),
            TextField(key: Key('page-field')),
          ],
        );
      return [block];
    };
    await World.startApp(tester);
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.settle(tester);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
  }

  BlockTask taskOf(String name) {
    final machine = World.machines.current;
    final task = World.machines.of(machine).tasks.firstWhere((each) => each.name == name);
    return BlockTask(machine: machine.name, project: task.project, name: task.name);
  }

  final panel = find.byKey(const Key('console-panel'));
  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
  bool fieldFocused(WidgetTester tester) => tester
      .widget<EditableText>(
        find.descendant(of: find.byKey(const Key('page-field')), matching: find.byType(EditableText)),
      )
      .focusNode
      .hasFocus;
  final pageArea = find.byWidgetPredicate(
    (widget) => widget is Focus && widget.focusNode?.debugLabel == 'page beside the console',
  );

  Future<void> show(WidgetTester tester, String task, {String agent = 'Agent Planner'}) async {
    host.showConsole(taskOf(task), agent);
    await World.settle(tester);
  }

  // Harm: a block's console opens over its page, or as a second way into the task beside one already open.
  testWidgets('a console opens beside the block page with its head, and the window holds one session', (tester) async {
    await start(tester);
    expect(host.canShowConsole, isTrue);
    World.terminals.clear();

    await show(tester, 'porelo-billing-shell');

    expect(panel, findsOneWidget);
    expect(find.text('Console · Agent Planner'), findsOneWidget);
    expect(find.text('task porelo-billing-shell · live'), findsOneWidget);
    expect(find.byKey(const Key('console-panel-task-page')), findsOneWidget);
    expect(find.byKey(const Key('console-panel-close')), findsOneWidget);
    // On the right, the page beside it to the left, still there and usable.
    expect(tester.getTopRight(panel).dx, 1500);
    expect(tester.getRect(find.text('page first')).right, lessThanOrEqualTo(tester.getTopLeft(panel).dx));
    expect(tester.getSize(panel).width, Sizes.consolePanelNarrowest);
    expect(World.sessions.home, SessionHome.panel);
    expect(World.sessions.current?.task, 'porelo-billing-shell');
    expect(World.terminals.single.command.join(' '), contains('porelo-billing-shell'));
    await tester.enterText(find.byKey(const Key('page-field')), 'typed on the page');
    expect(find.text('typed on the page'), findsOneWidget);
  });

  // Harm: a second console opens beside the first, or the session that was open is ended with its work.
  testWidgets('another task replaces the one shown, and the same task again only takes the keyboard', (tester) async {
    await start(tester);
    await show(tester, 'porelo-billing-shell');
    final first = World.sessions.current;
    final firstTerminal = World.terminals.last;
    await tester.tap(find.byKey(const Key('page-field')));
    await World.settle(tester);
    expect(focused(), isNot('console panel'));

    await show(tester, 'porelo-billing-shell');
    expect(identical(World.sessions.current, first), isTrue);
    expect(focused(), 'console panel');

    await show(tester, 'porelo-billing-audit', agent: 'Agent MCP');
    expect(panel, findsOneWidget);
    expect(find.text('Console · Agent MCP'), findsOneWidget);
    expect(find.text('task porelo-billing-audit · live'), findsOneWidget);
    expect(World.sessions.current?.task, 'porelo-billing-audit');
    expect(firstTerminal.closed, isTrue, reason: 'the way into the first was left, its work carries on');
  });

  // Harm: the panel closes for a task it does not show, or stays after X with the keyboard lost.
  testWidgets('X and closeConsole of the task shown close it, the keyboard back where it was', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('page-field')));
    await World.settle(tester);
    final before = focused();
    await show(tester, 'porelo-billing-shell');

    host.closeConsole(taskOf('porelo-billing-audit'));
    await World.settle(tester);
    expect(panel, findsOneWidget);

    host.closeConsole(taskOf('porelo-billing-shell'));
    await World.settle(tester);
    expect(panel, findsNothing);
    expect(World.sessions.any, isFalse);
    expect(focused(), before);

    host.closeConsole(taskOf('porelo-billing-shell'));
    await World.settle(tester);
    expect(tester.takeException(), isNull);

    await show(tester, 'porelo-billing-shell');
    await tester.tap(find.byKey(const Key('console-panel-close')));
    await World.settle(tester);
    expect(panel, findsNothing);
    expect(World.sessions.any, isFalse);
  });

  // Harm: F6 reaches the agent as an escape sequence, or the keyboard cannot leave the terminal.
  testWidgets('F6 moves the keyboard between the panel and the page both ways, never to the agent', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('page-field')));
    await World.settle(tester);
    await show(tester, 'porelo-billing-shell');
    expect(focused(), 'console panel');
    final terminal = World.terminals.last;

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(terminal.typed.join(), contains('\r'), reason: 'the terminal is typed into');

    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await World.settle(tester);
    expect(fieldFocused(tester), isTrue, reason: 'back in the field it came from');
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await World.settle(tester);
    expect(focused(), 'console panel');
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await World.settle(tester);
    expect(fieldFocused(tester), isTrue);
    expect(terminal.typed.join(), isNot(contains(_f6)));
  });

  // Harm: the panel is dragged so narrow its terminal breaks lines, or so wide the page is gone.
  testWidgets('the edge moves between 560 and 900 by the pointer and the arrow keys, and no further', (tester) async {
    await start(tester, width: 1800);
    await show(tester, 'porelo-billing-shell');
    final edge = find.byKey(const Key('console-panel-edge'));

    await tester.drag(edge, const Offset(-200, 0));
    await World.settle(tester);
    expect(tester.getSize(panel).width, closeTo(760, 1));
    await tester.drag(edge, const Offset(-600, 0));
    await World.settle(tester);
    expect(tester.getSize(panel).width, Sizes.consolePanelWidest);
    await tester.drag(edge, const Offset(900, 0));
    await World.settle(tester);
    expect(tester.getSize(panel).width, Sizes.consolePanelNarrowest);

    Focus.of(tester.element(find.descendant(of: edge, matching: find.byType(MouseRegion)))).requestFocus();
    await World.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await World.settle(tester);
    expect(tester.getSize(panel).width, Sizes.consolePanelNarrowest + Sizes.consolePanelStep);
    // A key comes after the panel was drawn again, as a person's presses do.
    for (var i = 0; i < 20; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await World.settle(tester);
    }
    expect(tester.getSize(panel).width, Sizes.consolePanelWidest);
  });

  // Harm: the panel goes with the page the person leaves, and its terminal with it.
  testWidgets('the panel stays open with its terminal while the person moves to other pages', (tester) async {
    await start(tester);
    await show(tester, 'porelo-billing-shell');
    final session = World.sessions.current;

    World.shell.goTo(Section.attention);
    await World.settle(tester);
    expect(panel, findsOneWidget);
    expect(identical(World.sessions.current, session), isTrue);
    expect(session?.state, isNot(SessionState.over));

    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    expect(panel, findsOneWidget);
    expect(identical(World.sessions.current, session), isTrue);
    expect(focused(), 'console panel', reason: 'the keyboard stays in the panel across pages');
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await World.settle(tester);
    expect(focused(), isNot('console panel'));
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await World.settle(tester);
    expect(focused(), 'console panel');
  });

  // Harm: Running draws a second terminal of the panel's task, or the panel holds a session Running took.
  testWidgets("a visit to Running opens the tab's terminal there and closes the panel, the same task's too", (
    tester,
  ) async {
    await start(tester);
    await show(tester, 'porelo-billing-shell');
    final session = World.sessions.current;
    host.openTerminal(taskOf('porelo-billing-shell'));
    await World.settle(tester);
    expect(panel, findsNothing);
    expect(World.sessions.home, SessionHome.running);
    expect(identical(World.sessions.current, session), isTrue, reason: 'the same session, moved, never a second');
    expect(find.byKey(const Key('terminal')), findsOneWidget);

    await show(tester, 'porelo-billing-shell');
    host.openTerminal(taskOf('porelo-billing-audit'));
    await World.settle(tester);
    expect(panel, findsNothing);
    expect(World.sessions.home, SessionHome.running);
    expect(World.sessions.current?.task, 'porelo-billing-audit');
  });

  // Harm: the panel opens the task's page somewhere the person did not ask for, or closes doing it.
  testWidgets('Open on the Task page opens the task in the window, the panel staying', (tester) async {
    await start(tester);
    await show(tester, 'porelo-billing-shell');
    await tester.tap(find.byKey(const Key('console-panel-task-page')));
    await World.settle(tester);
    expect(World.shell.section, Section.work);
    expect(World.machines.of(World.machines.current).selectedTask?.name, 'porelo-billing-shell');
    expect(panel, findsOneWidget);
  });

  // Harm: a console that cannot open opens empty, or says nothing on the block page, which has no status line.
  testWidgets('a task that is not running opens no panel and says why where the block page shows it', (tester) async {
    await start(tester);
    await show(tester, 'porelo-checkout-migrate');
    expect(panel, findsNothing);
    expect(World.sessions.any, isFalse);
    expect(find.textContaining('The console of porelo-checkout-migrate was not opened'), findsOneWidget);
  });

  // Harm: on a narrow window the panel squeezes the page below what a block draws, or overflows it.
  testWidgets('where the page cannot keep 560 beside the panel, the panel covers it and X returns to it', (
    tester,
  ) async {
    await start(tester, width: 1280);
    await tester.tap(find.byKey(const Key('page-field')));
    await World.settle(tester);
    await show(tester, 'porelo-billing-shell');
    final area = tester.getRect(pageArea);
    expect(tester.getRect(panel).left, area.left, reason: 'over the whole page area');
    expect(tester.getRect(panel).right, 1280);
    expect(find.byKey(const Key('console-panel-edge')), findsNothing, reason: 'nothing to move while it covers');
    expect(fieldFocused(tester), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await World.settle(tester);
    expect(fieldFocused(tester), isFalse, reason: 'the covered page takes no keyboard');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('console-panel-close')));
    await World.settle(tester);
    expect(find.text('page first'), findsOneWidget);
    expect(fieldFocused(tester), isTrue, reason: 'the keyboard back where it was');
  });

  // Harm: on a window wide enough, a panel dragged wide leaves the page less than a block's narrowest page.
  testWidgets('beside the page the panel is capped so the page keeps 560', (tester) async {
    await start(tester, width: 1500);
    await show(tester, 'porelo-billing-shell');
    await tester.drag(find.byKey(const Key('console-panel-edge')), const Offset(-400, 0));
    await World.settle(tester);
    expect(tester.getRect(pageArea).width, Sizes.pageBesideConsole);
    expect(tester.getRect(pageArea).right, tester.getRect(panel).left);
    expect(tester.takeException(), isNull);
  });

  // Harm: at a capped width the edge does not follow the pointer or the keys, so the person drags at nothing.
  testWidgets('at a capped width the edge moves from the width shown', (tester) async {
    await start(tester, width: 1500);
    await show(tester, 'porelo-billing-shell');
    final edge = find.byKey(const Key('console-panel-edge'));
    await tester.drag(edge, const Offset(-600, 0));
    await World.settle(tester);
    final capped = tester.getSize(panel).width;
    expect(capped, lessThan(Sizes.consolePanelWidest));
    await tester.drag(edge, const Offset(40, 0));
    await World.settle(tester);
    expect(tester.getSize(panel).width, closeTo(capped - 40, 1));
  });

  // Harm: a console opened beside a block page leaves a second way into another task open under Running.
  testWidgets('a console opened after Running holds the one session, the Running one closed', (tester) async {
    await start(tester);
    host.openTerminal(taskOf('porelo-billing-audit'));
    await World.settle(tester);
    final running = World.terminals.last;
    expect(World.sessions.home, SessionHome.running);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);

    await show(tester, 'porelo-billing-shell');
    expect(panel, findsOneWidget);
    expect(running.closed, isTrue);
    expect(World.sessions.current?.task, 'porelo-billing-shell');
    expect(World.sessions.home, SessionHome.panel);
  });

  // Harm: a window that cannot show a console says it can, or a block's ask of it throws.
  testWidgets('a window host with no frame shows no console, and asking for one throws nothing', (tester) async {
    await start(tester);
    final bare = WindowBlockHost('bare', machines: World.machines, shell: ShellModel(), settings: World.settings);
    addTearDown(bare.dispose);
    expect(bare.canShowConsole, isFalse);
    bare
      ..showConsole(taskOf('porelo-billing-shell'), 'Agent Planner')
      ..closeConsole(taskOf('porelo-billing-shell'));
    await World.settle(tester);
    expect(panel, findsNothing);
    expect(World.sessions.any, isFalse);
  });

  // Harm: a task on a machine no longer listed opens a console of another, or opens empty.
  testWidgets('a task of a machine not listed, or not listed on its machine, opens nothing and says why', (
    tester,
  ) async {
    await start(tester);
    host.showConsole(const BlockTask(machine: 'gone', project: 'billing', name: 'porelo-billing-shell'), 'Agent');
    await World.settle(tester);
    expect(panel, findsNothing);
    host.showConsole(
      BlockTask(machine: World.machines.current.name, project: 'billing', name: 'porelo-billing-nothing'),
      'Agent',
    );
    await World.settle(tester);
    expect(panel, findsNothing);
    expect(World.sessions.any, isFalse);
    expect(find.textContaining('was not opened'), findsWidgets);
  });

  // Harm: a block's own tests cannot see what it asked of the window.
  test('the stand-in host records the consoles shown and closed, and can say it shows none', () {
    final fake = FakeBlockHost();
    addTearDown(fake.dispose);
    const task = BlockTask(machine: 'box', project: 'demo', name: 'analysis-1');
    expect(fake.canShowConsole, isTrue);
    fake
      ..showConsole(task, 'Agent Planner')
      ..closeConsole(task)
      ..canShowConsole = false;
    expect(fake.shownConsoles, [(task, 'Agent Planner')]);
    expect(fake.closedConsoles, [task]);
    expect(fake.canShowConsole, isFalse);
  });
}
