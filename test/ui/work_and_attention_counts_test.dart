import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/expandable_list_row.dart';

import '../features/step/i_search_the_work_for.dart';
import '../features/step/i_switch_to_the_machine.dart';
import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/said.dart';

String _text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

void _workCount(WidgetTester tester, int? count) {
  expect(_text(tester, 'rail-work-count'), count == null ? '?' : '$count');
  final subtitle = _text(tester, 'work-list-subtitle');
  if (count == null) {
    expect(subtitle.toLowerCase(), contains('not read'));
  } else {
    final total = RegExp(r'^(\d+) pieces? of work\b').firstMatch(subtitle);
    expect(total, isNotNull, reason: 'the subtitle must say how much work is counted');
    expect(int.parse(total!.group(1)!), count);
  }
}

void _needsCount(WidgetTester tester, int? count, {bool incomplete = false}) {
  final subtitle = _text(tester, 'needs-you-subtitle');
  final badge = find.byKey(const Key('needing-count-badge'));
  if (count == null) {
    expect(badge, findsNothing);
    expect(find.descendant(of: find.byKey(const Key('rail attention')), matching: find.text('?')), findsOneWidget);
    expect(subtitle.toLowerCase(), contains('not read'));
  } else {
    expect(badge, findsOneWidget);
    final shown = tester.widget<Badge>(badge);
    expect(shown.isLabelVisible, count > 0);
    expect((shown.label! as Text).data, count > 99 ? '99+' : '$count');
    expect(subtitle, count == 0 ? 'Nothing waits on you' : startsWith('$count need you'));
    if (incomplete) expect(subtitle.toLowerCase(), contains('not read'));
  }
  expect(
    find.descendant(of: find.byKey(const Key('open-attention')), matching: find.byType(ExpandableListRow)),
    findsNWidgets(count ?? 0),
    reason: 'the badge and subtitle count exactly the waiting rows, including notices',
  );
}

Future<void> _needs(WidgetTester tester) async {
  World.shell.goTo(Section.attention);
  await World.settle(tester);
}

class _WaitingTasks extends FakeBackend {
  _WaitingTasks() : super(const []) {
    nodeId = 'unread-node';
  }

  final reply = Completer<List<Task>>();

  @override
  Future<List<Task>> tasks() => reply.future;
}

Future<_WaitingTasks> _secondNotRead(WidgetTester tester) async {
  final backend = _WaitingTasks();
  World.elsewhere = backend;
  addTearDown(() async {
    if (!backend.reply.isCompleted) backend.reply.complete(const []);
    await World.settle(tester);
    await backend.stop();
  });
  await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
  await World.settle(tester);
  return backend;
}

void main() {
  // Harm: a filter's smaller number hides work that still exists on the watched machines.
  testWidgets('Work filters rows without narrowing either total', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    _workCount(tester, 4);
    for (final (query, rows) in [('billing', 2), ('nothing-like-this', 0), ('', 4)]) {
      await iSearchTheWorkFor(tester, query);
      expect(workRows(), findsNWidgets(rows));
      _workCount(tester, 4);
    }
  });

  // Harm: the menu and the page say two numbers of one machine's work, so a person looks for a task that is none.
  testWidgets('the menu counts what the pages list, also while a start becomes a task', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final here = World.machines.current;
    final tasks = find.byKey(Key('rail-tasks-count ${here.name}'));
    await openNavigationTree(tester);
    void both(int count) {
      _workCount(tester, count);
      expect(tester.widget<Text>(tasks).data, '$count');
    }

    both(4);
    const start = RunningStart(id: 's1', project: 'checkout', task: 'login', agent: 'an-agent', mode: 'AGENT');
    World.backend.sayStarts(const [start]);
    await World.settle(tester);
    both(5);
    // Its container stands, and its row is still the start's.
    final all = [...World.work, World.aTask('porelo-checkout-login', 'checkout')];
    const standing = RunningStart(
      id: 's1',
      project: 'checkout',
      task: 'login',
      agent: 'an-agent',
      mode: 'AGENT',
      container: 'porelo-checkout-login',
    );
    World.backend.sayStarts(const [standing], tasks: all);
    await World.settle(tester);
    both(5);
    World.backend.sayStarts(const [], tasks: all);
    await World.settle(tester);
    both(5);
    await World.tapInView(tester, 'rail ${ShellPlace.machineKey(here.name)} ${MachineSection.tasks.name}');
    await World.settle(tester);
    expect(_text(tester, 'work-list-subtitle'), startsWith('5 tasks'));
    expect(tester.widget<Text>(tasks).data, '5');
    World.fleet.pauseAutomaticRetry();
    World.backend.absent = const Disconnected('gone');
    World.backend.lose();
    await World.settle(tester);
    expect(tasks, findsNothing);
  });

  // Harm: a second entry of the same machine says in the menu that it has work, and its page that it has none.
  testWidgets("another entry of the same machine counts and lists that machine's work", (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final again = FakeBackend(World.work)..nodeId = World.backend.nodeId;
    addTearDown(again.stop);
    World.elsewhere = again;
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    await World.settle(tester);
    _workCount(tester, 4);
    await iSwitchToTheMachine(tester, 'elsewhere');
    await World.tapInView(tester, 'rail ${ShellPlace.machineKey('elsewhere')} ${MachineSection.tasks.name}');
    await World.settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('rail-tasks-count elsewhere'))).data, '4');
    expect(_text(tester, 'work-list-subtitle'), startsWith('4 tasks'));
  });

  // Harm: a machine forgotten while it still says what its agents are called breaks the window.
  testWidgets('a machine forgotten while it is asked for its agents breaks nothing', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final leaving = FakeBackend(World.work)
      ..nodeId = 'leaving-node'
      ..agentsTake = const Duration(seconds: 5);
    addTearDown(leaving.stop);
    World.elsewhere = leaving;
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    await World.settle(tester);
    expect(leaving.agentsAsked, 1);
    await World.machines.forget(World.machines.all.last);
    await tester.pump(const Duration(seconds: 6));
    expect(tester.takeException(), isNull);
  });

  // Harm: a machine is asked for its agents at every change, or a refusal leaves the bare word for good.
  testWidgets('a machine is asked once for each connection what its agents are called', (tester) async {
    await World.startBackend(World.work);
    World.backend
      ..theAgentsItHas = [
        Agent.from(said(contract.Agent.fromJson, const {'name': 'an-agent', 'label': 'Readable Agent'})),
      ]
      ..agentsRefusal = const DaemonRefusal('Failed', {});
    await World.startApp(tester);
    expect(World.backend.agentsAsked, 1);
    expect(find.textContaining('· an-agent'), findsWidgets);
    for (var again = 0; again < 3; again++) {
      World.backend.sayStarts(null, tasks: [...World.work]);
      await World.settle(tester);
    }
    expect(World.backend.agentsAsked, 1);
    World.backend.agentsRefusal = null;
    World.fleet.pauseAutomaticRetry();
    World.backend.lose();
    await World.settle(tester);
    await World.fleet.connect();
    await World.settle(tester);
    expect(World.backend.agentsAsked, 2);
    expect(find.textContaining('· Readable Agent'), findsWidgets);
    expect(find.textContaining('· an-agent'), findsNothing);
  });

  // Harm: narrowing Needs you hides the count of waiting rows outside the filter.
  testWidgets('Needs you filters rows without narrowing either total', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _needs(tester);
    _needsCount(tester, 1);
    await tester.enterText(find.byKey(const Key('needs-you-filter')), 'nothing-like-this');
    await World.settle(tester);
    expect(_text(tester, 'needs-you-subtitle'), '1 need you');
    final badge = tester.widget<Badge>(find.byKey(const Key('needing-count-badge')));
    expect(badge.isLabelVisible, isTrue);
    expect((badge.label! as Text).data, '1');
    expect(
      find.descendant(of: find.byKey(const Key('open-attention')), matching: find.byType(ExpandableListRow)),
      findsNothing,
    );
    await tester.enterText(find.byKey(const Key('needs-you-filter')), '');
    await World.settle(tester);
    _needsCount(tester, 1);
  });

  // Harm: an initial connection still being read is reported as an empty system or as a settled refusal.
  testWidgets('an initial connection in progress has unknown totals and no refusal row', (tester) async {
    await World.startBackend([]);
    final opening = Completer<void>();
    World.backend.answersLater = opening;
    try {
      await World.startApp(tester);
      _workCount(tester, null);
      await _needs(tester);
      _needsCount(tester, null);
    } finally {
      if (!opening.isCompleted) opening.complete();
      await World.settle(tester);
    }
  });

  // Harm: a refused connection hides the notice that needs a person behind an unknown badge.
  testWidgets('a refused initial connection counts its waiting notice', (tester) async {
    await World.startBackend([]);
    World.backend.absent = const Disconnected('refused');
    await World.startApp(tester);
    World.fleet.pauseAutomaticRetry();
    _workCount(tester, null);
    await _needs(tester);
    _needsCount(tester, 1);
  });

  // Harm: a failed retry hides a notice, or treats a retained list as a current total.
  testWidgets('a failed reconnect keeps its notice counted and Work unknown', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    World.fleet.pauseAutomaticRetry();
    World.backend.absent = const Disconnected('gone');
    World.backend.lose();
    await World.settle(tester);
    await World.fleet.connect();
    await World.settle(tester);
    _workCount(tester, null);
    expect(workRows(), findsNWidgets(4), reason: 'the last list stays visible');
    await _needs(tester);
    _needsCount(tester, 1);
  });

  // Harm: an unread second machine is reported as no work and nothing waiting anywhere.
  testWidgets('one empty machine and one unread machine have unknown totals', (tester) async {
    await World.startBackend([]);
    await World.startApp(tester);
    final pending = await _secondNotRead(tester);
    _workCount(tester, null);
    await _needs(tester);
    _needsCount(tester, null);
    pending.reply.complete(const []);
    await World.settle(tester);
    _needsCount(tester, 0);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    _workCount(tester, 0);
  });

  // Harm: a known review disappears while another machine is read, or the partial count claims completeness.
  testWidgets('waiting rows stay counted while another machine is unread', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _secondNotRead(tester);
    _workCount(tester, null);
    await _needs(tester);
    _needsCount(tester, 1, incomplete: true);
  });

  // Harm: losing one connection leaves a current-looking total on the page or in the side bar.
  for (final another in [false, true]) {
    testWidgets('lost contact keeps Work unknown with another machine $another', (tester) async {
      await World.startBackend(World.work);
      await World.startApp(tester);
      if (another) {
        await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
        await World.settle(tester);
      }
      World.fleet.pauseAutomaticRetry();
      World.backend.absent = const Disconnected('gone');
      World.backend.lose();
      await World.settle(tester);
      _workCount(tester, null);
      expect(workRows(), findsNWidgets(another ? 5 : 4));
      await _needs(tester);
      _needsCount(tester, 1);
    });
  }

  // Harm: a completed empty read remains unknown, making an empty system indistinguishable from an unread one.
  testWidgets('empty completed reads have zero work and nothing waiting', (tester) async {
    await World.startBackend([]);
    await World.startApp(tester);
    _workCount(tester, 0);
    await _needs(tester);
    _needsCount(tester, 0);
  });

  // Harm: contact with the machine was lost during a refresh, and the footer then counts its old tasks as just read.
  testWidgets('a refresh that lost contact says so, not a count', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.fleet.refresh(quietly: true);
    World.backend.listingProjectsFails = const Disconnected('Connection reset');
    await World.fleet.refresh();
    await World.settle(tester);
    World.backend.listingProjectsFails = null;
    expect(World.fleet.status, 'mock stopped answering: the connection closed.');
  });
}
