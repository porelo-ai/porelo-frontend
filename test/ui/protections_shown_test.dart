import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show protectionSentences;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/i_agree_to_stop_everything.dart';
import '../features/step/i_ask_to_stop_everything.dart';
import '../features/step/i_ask_to_stop_everything_on_every_machine.dart';
import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/capabilities.dart';
import '../support/said.dart';

const _shell = 'porelo-checkout-shell';
const _second = Machine(name: 'elsewhere', socketPath: '/unused/elsewhere.sock');

final _gate = protectionSentences['gate']!;
final _memory = protectionSentences['memory_limit']!;

/// A machine that can be asked anew what it protects a task with, as the connected one can.
class _Machine extends FakeBackend implements ReadsCapabilities {
  _Machine(super.tasks);

  int described = 0;

  @override
  Future<ContractCapabilities> capabilities() async {
    described++;
    return whatItIs.capabilities;
  }
}

/// Lets [machine] answer from now on that it keeps every protection but [missing], and names [also] beside them.
void _lacks(FakeBackend machine, Set<String> missing, {Set<String> also = const {}}) {
  final was = machine.whatItIs;
  machine.whatItIs = ServiceInfo(
    product: was.product,
    version: was.version,
    vendor: was.vendor,
    contracts: was.contracts,
    capabilities: ContractCapabilities(
      functions: was.capabilities.functions,
      protections: {...offersEverything.protections.difference(missing), ...also},
    ),
  );
}

Future<_Machine> _start(
  WidgetTester tester, {
  Set<String> missing = const {},
  Set<String> also = const {},
  List<Task>? tasks,
}) async {
  await World.startBackend(const []);
  final machine = _Machine(tasks ?? World.work);
  addTearDown(machine.stop);
  World.backend = machine;
  _lacks(machine, missing, also: also);
  await World.startApp(tester);
  return machine;
}

Future<void> _toThePage(WidgetTester tester) => toTheMachinesPage(tester, World.machines.current.name);

final _part = find.byKey(const Key('machine-protections'));
final _marks = find.byKey(const Key('protection-mark'));
final _signs = find.byKey(const Key('protection-sign'));

Finder _in(Finder where, Finder what) => find.descendant(of: where, matching: what);

/// What the marks and signs inside [where] say, the words as they are drawn and a sign's as its tooltip.
List<String> _said(WidgetTester tester, [Finder? where]) => [
  for (final text in tester.widgetList<Text>(
    where == null ? _in(_marks, find.byType(Text)) : _in(where, _in(_marks, find.byType(Text))),
  ))
    text.data!,
  for (final sign in tester.widgetList<Tooltip>(where == null ? _signs : _in(where, _signs))) sign.message!,
];

Future<void> _toRunning(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('work-view-running')));
  await World.settle(tester);
}

const _notBack = 'porelo-checkout-not-back';

/// Each place a task is shown in, with how it is reached and what holds the task there.
final _places = <String, ({Future<void> Function(WidgetTester tester) go, Finder Function() where})>{
  'its row of Work': (go: (tester) async {}, where: () => tileFor(_shell)),
  "its row of the machine's tasks": (
    go: (tester) async {
      World.shell.choosePlace(
        ShellPlace(Section.machine, machine: World.machines.current, machineSection: MachineSection.tasks),
      );
      await World.settle(tester);
    },
    where: () => tileFor(_shell),
  ),
  'its row of Needs you': (
    go: (tester) async {
      World.backend.asking.add(World.blocked('api.example.test:443'));
      World.shell.goTo(Section.attention);
      await World.settle(tester);
    },
    where: () => find.byWidgetPredicate(
      (widget) => switch (widget.key) {
        ValueKey<String>(:final value) => value.startsWith('attention-row question ') && value.contains(_shell),
        _ => false,
      },
    ),
  ),
  'its row of Needs you after a restart': (
    go: (tester) async {
      World.shell.goTo(Section.attention);
      await World.settle(tester);
    },
    where: () => find.byKey(ValueKey<String>('attention-row after restart ${World.machines.current.name}/$_notBack')),
  ),
  'its tab of Running': (
    go: _toRunning,
    where: () => find.byKey(ValueKey<String>('running-tab ${World.machines.current.name}/$_shell')),
  ),
  'the bar of Running': (go: _toRunning, where: () => find.byKey(const Key('running-protection'))),
  'the card of the tasks held back': (go: _toThePage, where: () => find.byKey(const Key('host-restarted'))),
  'its own page': (
    go: (tester) async {
      await _toThePage(tester);
      await World.tapInView(tester, 'machine-held porelo-checkout-held');
    },
    where: () => find.byKey(const Key('work-protection')),
  ),
  'what the emergency stop would stop': (go: iAskToStopEverything, where: () => find.byType(AlertDialog)),
  'what the emergency stop stopped': (
    go: (tester) async {
      await iAskToStopEverything(tester);
      await iAgreeToStopEverything(tester);
    },
    where: () => find.byType(AlertDialog),
  ),
  'the stop on every machine': (go: iAskToStopEverythingOnEveryMachine, where: () => find.byType(AlertDialog)),
};

/// The world's work and one task a restart holds back.
List<Task> get _workAndHeld => [
  ...World.work,
  Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      ...wire(World.aTask('porelo-checkout-held', 'checkout')),
      'running': false,
      'afterRestart': 'HELD',
    }),
  ),
  Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      ...wire(World.aTask(_notBack, 'checkout')),
      'running': false,
      'afterRestart': 'NOT_BACK',
    }),
  ),
];

HostHolds get _restarted => HostHolds(
  holds: const [StartsHold(kind: 'restart', id: 'r-1', since: '2026-12-07T10:00:00Z')],
  restartedAt: DateTime.utc(2026, 12, 7, 10),
);

void main() {
  group("a machine's page", () {
    // Harm: a person starts work on a machine that cannot hold it at the gate, and nothing ever said so.
    testWidgets('names each protection the machine lacks, in a phone window too', (tester) async {
      await _start(tester, missing: {'gate', 'memory_limit'});
      await _toThePage(tester);
      for (final width in [1280.0, 390.0]) {
        tester.view.physicalSize = Size(width, 1400);
        await World.settle(tester);
        expect(_in(_part, find.text(_gate)), findsOneWidget, reason: '$width');
        expect(_in(_part, find.text(_memory)), findsOneWidget, reason: '$width');
        expect(tester.getRect(_in(_part, find.text(_gate))).right, lessThanOrEqualTo(width));
      }
      expect(_in(_part, find.text(protectionSentences['private_network']!)), findsNothing);
      expect(tester.takeException(), isNull);
    });

    // Harm: a machine that lacks nothing is drawn as if something were wrong with it.
    testWidgets('has no such part where every protection is kept', (tester) async {
      await _start(tester);
      await _toThePage(tester);
      expect(find.byKey(const Key('machine-signal')), findsOneWidget);
      expect(_part, findsNothing);
    });

    // Harm: a protection newer than this window is dropped, or taken for one it knows.
    testWidgets('shows a word it does not know as it is, and lists nothing as missing for it', (tester) async {
      await _start(tester, also: {'moat'});
      await _toThePage(tester);
      expect(_in(_part, find.textContaining('moat')), findsOneWidget);
      expect(_in(_part, find.textContaining('missing')), findsNothing);
    });

    // Harm: a check that took too long once leaves a protection missing on screen for as long as the connection stands.
    testWidgets('asks anew when it is opened and at Check again, and the tasks follow', (tester) async {
      final machine = await _start(tester, missing: {'gate'});
      expect(_said(tester, tileFor(_shell)).single, contains(_gate));
      _lacks(machine, {'memory_limit'});
      final before = machine.described;
      await _toThePage(tester);
      expect(machine.described, greaterThan(before), reason: 'opened');
      expect(_in(_part, find.text(_gate)), findsNothing);
      expect(_in(_part, find.text(_memory)), findsOneWidget);

      _lacks(machine, const {});
      await World.tapInView(tester, 'machine-signal-action');
      expect(_part, findsNothing);
      World.shell.goTo(Section.work);
      await World.settle(tester);
      expect(tileFor(_shell), findsOneWidget);
      expect(_said(tester), isEmpty);
    });

    // Harm: what a machine said before it went away reads as how it stands now.
    testWidgets('says that it is the last known where the machine does not answer', (tester) async {
      await _start(tester, missing: {'gate'});
      await _toThePage(tester);
      expect(_part, findsOneWidget);
      expect(find.byKey(const Key('machine-protections-old')), findsNothing);
      World.backend.absent = const Disconnected('the line went away');
      World.backend.lose();
      await World.settle(tester);
      expect(_in(_part, find.text(_gate)), findsOneWidget);
      expect(find.byKey(const Key('machine-protections-old')), findsOneWidget);
    });

    // Harm: a machine nobody could ask is said to lack protection it may well have.
    testWidgets('claims nothing of a machine that never answered', (tester) async {
      await World.startBackend(World.work);
      World.backend.absent = const Disconnected('nobody there');
      _lacks(World.backend, {'gate'});
      await World.startApp(tester);
      await _toThePage(tester);
      expect(World.fleet.capabilities, isNull);
      expect(_part, findsNothing);
      expect(find.textContaining('Protection'), findsNothing);
    });
  });

  for (final MapEntry(key: place, value: (:go, :where)) in _places.entries) {
    // Harm: a person meets the task only here, and takes it for as protected as any other.
    testWidgets('a task is marked in $place with each protection its machine lacks', (tester) async {
      await _start(tester, missing: {'gate', 'memory_limit'}, tasks: _workAndHeld);
      World.backend.sayHolds(_restarted);
      await World.fleet.refresh();
      await World.settle(tester);
      await go(tester);
      expect(where(), findsOneWidget);
      final words = _said(tester, where());
      expect(words, isNotEmpty);
      for (final each in words) {
        expect(each, allOf(contains(_gate), contains(_memory), contains(World.machines.current.name)));
      }
      expect(tester.takeException(), isNull);
    });

    // Harm: every task of a machine that lacks nothing carries a warning, and the real one is no longer seen.
    testWidgets('a task has no mark in $place where its machine keeps every protection', (tester) async {
      await _start(tester, tasks: _workAndHeld);
      World.backend.sayHolds(_restarted);
      await World.fleet.refresh();
      await World.settle(tester);
      await go(tester);
      expect(_said(tester), isEmpty);
    });
  }

  // Harm: on a machine that lacks everything the words push the console or the task's facts out of a small window.
  for (final (place, go, below) in [
    ('Running', _toRunning, 'running-protection'),
    ('its page', _places['its own page']!.go, 'work-protection'),
  ]) {
    testWidgets('every protection missing leaves room in a small window, in $place', (tester) async {
      await _start(tester, missing: offersEverything.protections, tasks: _workAndHeld);
      World.backend.sayHolds(_restarted);
      await World.fleet.refresh();
      await World.settle(tester);
      await go(tester);
      tester.view.physicalSize = const Size(390, 844);
      await World.settle(tester);
      expect(tester.takeException(), isNull);
      final mark = find.byKey(Key(below));
      expect(_said(tester, mark).join(), allOf(contains(_gate), contains(_memory)));
      if (place == 'Running') expect(tester.getSize(mark).height, lessThan(100));
    });
  }

  // Harm: the sign reads as switched off in one place and as a warning in all others.
  testWidgets('the sign in the bar of Running has the color it has in a tab', (tester) async {
    await _start(tester, missing: {'gate'});
    await _toRunning(tester);
    Color? of(Finder place) => tester.widget<Icon>(_in(place, find.byIcon(Icons.gpp_maybe_outlined)).first).color;
    final inTheBar = of(find.byKey(const Key('running-protection')));
    expect(inTheBar, isNotNull);
    expect(inTheBar, of(find.byKey(ValueKey<String>('running-tab ${World.machines.current.name}/$_shell'))));
  });

  // Harm: the emergency stop marks some of the tasks it names, and the others read as better protected.
  testWidgets('each task the emergency stop names has the sign, and the words stand once', (tester) async {
    await _start(tester, missing: {'gate'});
    await iAskToStopEverything(tester);
    final named = find.byWidgetPredicate(
      (widget) => switch (widget.key) {
        ValueKey<String>(:final value) => value.startsWith('would-stop '),
        _ => false,
      },
    );
    final dialog = find.byType(AlertDialog);
    expect(named, findsAtLeast(2));
    expect(_in(dialog, _signs), findsNWidgets(named.evaluate().length));
    expect(_in(dialog, _marks), findsOneWidget);
  });

  // Harm: a task is marked by the machine looked at last instead of its own.
  testWidgets('of two machines only the tasks of the one that lacks a protection are marked', (tester) async {
    await _start(tester);
    _lacks(World.elsewhere, {'gate'});
    await World.machines.add(_second);
    await World.settle(tester);
    final theirs = find.byKey(ValueKey<String>('tile ${_second.name} porelo-shared-shell'));
    await tester.ensureVisible(theirs);
    expect(_said(tester, theirs).single, allOf(contains(_gate), contains(_second.name)));
    expect(_said(tester, find.byKey(ValueKey<String>('tile ${World.machines.all.first.name} $_shell'))), isEmpty);

    await iAskToStopEverythingOnEveryMachine(tester);
    expect(_said(tester, find.byType(AlertDialog)).single, contains(_second.name));
  });
}
