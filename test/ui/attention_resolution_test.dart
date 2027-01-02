import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/messaging.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/attention.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/ui/attention_view.dart';

import '../features/support/world.dart';
import '../support/expand_list_rows.dart';
import '../support/said.dart';
import '../support/sent_semantics.dart';

const _openStore = VaultState(vault: '/v/vault.bin', exists: true, credentials: <Credential>[], readable: true);

void main() {
  final conversing = [World.aConversingTask('porelo-demo-write', 'demo', 'talk')];

  Future<({Machines machines, Attention attention, Map<String, FakeBackend> backends, Future<void> Function() dispose})>
  prepare(
    WidgetTester tester, {
    bool locked = true,
    List<Task>? tasks,
    int minutes = 60,
    DateTime Function()? clock,
    List<String>? unlocked,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = Settings(MemorySettingsStore());
    await settings.setKeepResolvedMinutes(minutes);
    final backends = <String, FakeBackend>{};
    final machines = Machines(
      settings,
      reach: (machine) => backends.putIfAbsent(
        machine.name,
        () => FakeBackend(tasks ?? conversing)
          ..nodeId = machine.name
          ..theStoreIs = locked ? World.lockedStore : _openStore
          ..theProjectsItHas = [
            Project.from(said(contract.Project.fromJson, const {'name': 'demo'})),
          ],
      ),
      tunnels: FakeTunnels(),
    );
    await machines.of(machines.current).untilAsked();
    await machines.add(const Machine(name: 'other', socketPath: '/tmp/other.sock'));
    await machines.of(machines.all.last).untilAsked();
    final attention = Attention(machines, settings, null, clock);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AttentionView(
            attention: attention,
            onDecide: (_, _, {required allow}) {},
            onReview: (_) {},
            actionsFor: (_) => [],
            unlockFor: (machine) =>
                () => unlocked?.add(machine.name),
          ),
        ),
      ),
    );
    await World.settle(tester);
    var disposed = false;
    Future<void> dispose() async {
      if (disposed) return;
      disposed = true;
      try {
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        attention.dispose();
        machines.dispose();
        settings.dispose();
      }
    }

    addTearDown(dispose);
    return (machines: machines, attention: attention, backends: backends, dispose: dispose);
  }

  // Harm: unlocking another machine leaves the blocked conversation unresolved and exposes the wrong vault.
  testWidgets('each waiting row unlocks only its own machine', (tester) async {
    final unlocked = <String>[];
    final state = await prepare(tester, unlocked: unlocked);
    try {
      await expandListRows(tester);
      for (final machine in state.machines.all) {
        final row = find.byKey(ValueKey('messages-wait ${machine.name}'));
        expect(
          find.descendant(of: row, matching: find.text('Chat paused · ${machine.name}')),
          findsOneWidget,
          reason: 'the recovery action must name the machine whose vault is blocked',
        );
        final button = find.descendant(
          of: row,
          matching: find.widgetWithText(TextButton, 'Unlock the vault on ${machine.name}'),
        );
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pump();
        expect(unlocked, [machine.name], reason: 'unlock must reach only the machine on this row');
        unlocked.clear();
      }
    } finally {
      await state.dispose();
    }
  });

  // Harm: a person is sent to unlock a vault that holds up nobody's messages, or one that is open.
  testWidgets('an open vault, or a locked one no conversation needs, says nothing of messages', (tester) async {
    for (final (locked, tasks) in [
      (false, conversing),
      (true, [World.aTask('porelo-demo-alone', 'demo')]),
    ]) {
      final state = await prepare(tester, locked: locked, tasks: tasks);
      try {
        expect(find.textContaining('Unlock the vault on'), findsNothing, reason: 'locked: $locked');
        expect(state.attention.messagesWaiting, isEmpty, reason: 'locked: $locked');
      } finally {
        await state.dispose();
      }
    }
  });

  // Harm: an answer that failed is taken for an open vault, and the messages that wait are said nowhere.
  testWidgets('a vault that cannot be asked keeps the row it had', (tester) async {
    final state = await prepare(tester);
    try {
      final machine = state.machines.current;
      state.backends[machine.name]!.credentialsFail = const UnreadableAnswer('cut off');
      await state.machines.of(machine).refresh();
      await World.settle(tester);
      expect(state.attention.messagesWaiting.map((each) => each.machine.name), contains(machine.name));
    } finally {
      await state.dispose();
    }
  });

  // Harm: a resolved question can vanish without a trace, or remain actionable after it was resolved.
  testWidgets('resolved rows disable actions and expire on the supplied clock', (tester) async {
    var now = DateTime.utc(2000);
    final state = await prepare(tester, minutes: 2, clock: () => now);
    try {
      final machine = state.machines.current;
      state.backends[machine.name]!.theStoreIs = _openStore;
      await state.machines.of(machine).refresh();
      await World.settle(tester);
      expect(
        find.text('Recently resolved'),
        findsOneWidget,
        reason: 'resolved conditions must retain a readable trace',
      );
      await expandListRows(tester, within: find.byKey(const Key('recently-resolved')));
      final resolved = find.byKey(const Key('recently-resolved'));
      expect(
        find.descendant(of: resolved, matching: find.text('Chat paused · ${machine.name}')),
        findsWidgets,
        reason: 'the retained condition must still identify its machine',
      );
      final buttons = tester
          .widgetList<TextButton>(find.descendant(of: resolved, matching: find.byType(TextButton)))
          .toList();
      expect(buttons, hasLength(1), reason: 'the resolved details must retain unlock');
      for (final button in buttons) {
        expect(button.onPressed, isNull, reason: 'resolved rows must disable every recovery action');
      }
      now = now.add(const Duration(minutes: 1, seconds: 59));
      await tester.pump(const Duration(minutes: 1, seconds: 59));
      expect(
        find.byKey(const Key('recently-resolved')),
        findsOneWidget,
        reason: 'retention must last until its deadline',
      );
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.byKey(const Key('recently-resolved')),
        findsNothing,
        reason: 'expired conditions must leave no retained content',
      );
    } finally {
      await state.dispose();
    }
  });

  // Harm: retaining resolved rows despite zero ignores the choice to remove their contents immediately.
  testWidgets('zero retention removes a resolved row immediately', (tester) async {
    final state = await prepare(tester, minutes: 0);
    try {
      final machine = state.machines.current;
      state.backends[machine.name]!.theStoreIs = _openStore;
      await state.machines.of(machine).refresh();
      await World.settle(tester);
      expect(
        find.byKey(ValueKey('messages-wait ${machine.name}')),
        findsNothing,
        reason: 'zero retention must discard the resolved condition immediately',
      );
      expect(find.text('Recently resolved'), findsNothing, reason: 'zero retention must leave no resolved content');
    } finally {
      await state.dispose();
    }
  });

  // Harm: a row that reopens must offer a fresh decision rather than stay disabled as resolved.
  testWidgets('a returning condition leaves the resolved list', (tester) async {
    final state = await prepare(tester);
    try {
      final machine = state.machines.current;
      final backend = state.backends[machine.name]!;
      backend.theStoreIs = _openStore;
      await state.machines.of(machine).refresh();
      await World.settle(tester);
      expect(
        find.text('Recently resolved'),
        findsOneWidget,
        reason: 'resolved conditions must retain a readable trace',
      );
      backend.theStoreIs = World.lockedStore;
      await state.machines.of(machine).refresh();
      await World.settle(tester);
      await expandListRows(tester);
      expect(
        find.text('Recently resolved'),
        findsNothing,
        reason: 'the returning condition must leave the resolved list',
      );
      expect(
        find.byKey(ValueKey('messages-wait ${machine.name}')),
        findsOneWidget,
        reason: 'the returning condition must offer a fresh decision',
      );
    } finally {
      await state.dispose();
    }
  });

  // Harm: a message nobody decided on is taken for settled, and its sender waits for ever.
  testWidgets('a message that was read waits until it is decided, then keeps its text openable', (tester) async {
    final state = await prepare(tester, locked: false);
    try {
      final machine = state.machines.current;
      final backend = state.backends[machine.name]!;
      final message = HeldMessage.from(
        said(contract.HeldMessage.fromJson, {
          'task': 'alpha',
          'message': 'held.json',
          'standing': 'held',
          'direction': 'out',
        }),
      );
      backend.heldForAPerson.add(message);
      backend.readable[message.handle] = HeldMessageRead.from(
        said(contract.ReadHeldAnswer.fromJson, {
          'outcome': 'FOUND',
          'message': message.handle,
          'standing': 'held',
          'text': ['Please review this work.'],
        }),
      );
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);
      expect(find.text('Recently resolved'), findsNothing, reason: 'listing is not an explicit read');
      await expandListRows(tester);
      await World.settle(tester);
      final read = find.byKey(const ValueKey('read-message alpha/held.json'));
      await tester.ensureVisible(read);
      await tester.tap(read);
      await World.settle(tester);
      expect(
        find.byKey(const Key('held-message-dialog')),
        findsOneWidget,
        reason: 'an explicit read must open the full message before any decision',
      );
      await tester.tap(find.byKey(const Key('held-message-close')));
      await World.settle(tester);
      expect(find.text('Recently resolved'), findsNothing, reason: 'reading it and leaving it for now decides nothing');
      expect(find.descendant(of: find.byKey(const Key('open-attention')), matching: read), findsOneWidget);
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);
      expect(find.text('Recently resolved'), findsNothing, reason: 'the machine still lists it as waiting');
      // Decided, here or elsewhere, it no longer waits on the machine.
      backend.heldForAPerson.clear();
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);
      await expandListRows(tester, within: find.byKey(const Key('recently-resolved')));
      final resolved = find.byKey(const Key('recently-resolved'));
      expect(resolved, findsOneWidget, reason: 'a decided message must remain available in the resolved list');
      expect(
        find.descendant(of: find.byKey(const Key('open-attention')), matching: read),
        findsNothing,
        reason: 'a decided message must not remain an open decision',
      );
      expect(
        find.descendant(of: resolved, matching: read),
        findsNothing,
        reason: 'retained messages must not offer another decision action',
      );
      expect(tester.namelessButtons, isEmpty, reason: 'a screen reader says which message the row opens');
      // The machine no longer answers for it, so only what the window kept can be shown.
      backend.readable.clear();
      final row = find.descendant(
        of: resolved,
        matching: find.byKey(ValueKey('held-message ${machine.name}/alpha/held.json')),
      );
      await tester.ensureVisible(row);
      await tester.tap(row);
      await World.settle(tester);
      expect(
        find.text('Please review this work.'),
        findsWidgets,
        reason: 'the explicitly read text must remain readable',
      );
      expect(
        find.byKey(const Key('release-message')),
        findsNothing,
        reason: 'a retained read must not offer another release',
      );
      expect(
        find.byKey(const Key('refuse-message')),
        findsNothing,
        reason: 'a retained read must not offer another refusal',
      );
      expect(backend.released, isEmpty, reason: 'reading retained text must never deliver the message');
    } finally {
      await state.dispose();
    }
  });

  // Harm: while its machine is away, a message of a weaker task reads as one that came through every protection.
  testWidgets('a resolved message keeps the mark of its sender while its machine is not watched', (tester) async {
    final state = await prepare(tester, locked: false);
    try {
      final machine = state.machines.all.last;
      final backend = state.backends[machine.name]!;
      backend.heldForAPerson.add(
        HeldMessage.from(
          said(contract.HeldMessage.fromJson, {
            'task': 'alpha',
            'message': 'held.json',
            'standing': 'held',
            'direction': 'out',
            'weaker': true,
            'runtime': 'microsandbox',
            'lacks': ['gate'],
          }),
        ),
      );
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);
      backend.heldForAPerson.clear();
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);
      final mark = find.descendant(
        of: find.byKey(const Key('recently-resolved')),
        matching: find.byIcon(Icons.gpp_maybe_outlined),
      );
      expect(mark, findsOneWidget, reason: 'the message says itself what its sender lacked');
      // Listed and not watched, as while it reconnects.
      final away = Completer<void>();
      final back = state.machines.whileTakenOff([machine], () => away.future);
      await World.settle(tester);
      expect(state.machines.watching(machine), isNull);
      expect(mark, findsOneWidget, reason: 'what was recorded does not depend on the machine');
      away.complete();
      await World.settle(tester);
      await back;
    } finally {
      await state.dispose();
    }
  });

  // Harm: a narrow row can hide who writes or target another machine when the person decides.
  testWidgets('a message row at 390 keeps its own machine names and one reachable decision action', (tester) async {
    const taskName = 'porelo-example-a-task-with-a-long-name';
    final task = Task.from(
      said(contract.Task.fromJson, const {
        'name': taskName,
        'task': 'a-task-with-a-long-name',
        'project': 'example',
        'agent': 'writer',
      }),
    );
    final state = await prepare(tester, locked: false, tasks: [task]);
    try {
      tester.view.physicalSize = const Size(390, 800);
      final machine = state.machines.all.last;
      state.attention.agentsFor = (on) => [
        Agent(
          name: 'writer',
          label: 'Writer on ${on.name}',
          binary: '',
          version: '',
          from: '',
          allowedDomains: const [],
        ),
      ];
      final backend = state.backends[machine.name]!;
      final message = HeldMessage.from(
        said(contract.HeldMessage.fromJson, const {
          'task': taskName,
          'message': 'held.json',
          'standing': 'refused-by-filter',
          'direction': 'out',
          'peer': 'reviewer',
        }),
      );
      backend.heldForAPerson.add(message);
      backend.readable[message.handle] = HeldMessageRead.from(
        said(contract.ReadHeldAnswer.fromJson, {
          'outcome': 'FOUND',
          'message': message.handle,
          'standing': 'refused-by-filter',
          'direction': 'out',
          'peer': 'reviewer',
          'text': ['Please review this work.'],
        }),
      );
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);
      await expandListRows(tester);
      final read = find.byKey(const ValueKey('read-message $taskName/held.json'));
      expect(read, findsOneWidget, reason: 'expanding a message must not duplicate its decision action');
      expect(
        find.textContaining('Writer on ${machine.name}'),
        findsOneWidget,
        reason: 'a message must use its own machines agent inventory',
      );
      expect(tester.takeException(), isNull, reason: 'long participant names must wrap at the supported narrow width');
      await tester.ensureVisible(read);
      await tester.tap(read);
      await World.settle(tester);
      await tester.tap(find.byKey(const Key('refuse-message')));
      await World.settle(tester);
      expect(backend.released.single, (
        task: taskName,
        id: 'held.json',
        refuse: true,
      ), reason: 'the reachable safe action must decide only the message on this machine');
      expect(
        state.backends[state.machines.current.name]!.released,
        isEmpty,
        reason: 'the selected machine must never replace the messages own machine',
      );
    } finally {
      await state.dispose();
    }
  });

  /// A message of the machine *other*, which can be disconnected.
  HeldMessage waitingOnOther(FakeBackend backend) {
    final message = HeldMessage.from(
      said(contract.HeldMessage.fromJson, {
        'task': 'alpha',
        'message': 'held.json',
        'standing': 'held',
        'direction': 'out',
      }),
    );
    backend.heldForAPerson.add(message);
    return message;
  }

  // Harm: a message nobody decided on is said to be settled, since its machine was not asked yet after connecting anew.
  testWidgets('a message is not settled by a new connection that has not listed the messages', (tester) async {
    final state = await prepare(tester, locked: false);
    try {
      final machine = state.machines.all.last;
      final backend = state.backends[machine.name]!;
      final message = waitingOnOther(backend);
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);
      final id = 'message ${machine.name}/alpha/${message.handle}';
      Iterable<String> open() => state.attention.openRows.map((row) => row.id);
      Iterable<String> resolved() => state.attention.recentlyResolved.map((each) => each.row.id);
      expect(open(), contains(id));

      await state.machines.disconnect(machine);
      await World.settle(tester);
      expect(resolved(), isNot(contains(id)), reason: 'a machine disconnected here decides nothing');

      final answer = backend.heldAnswers = Completer<void>();
      await state.machines.reconnect(state.machines.all.last);
      await state.machines.of(state.machines.all.last).untilAsked();
      await World.settle(tester);
      expect(state.machines.of(state.machines.all.last).reachability, Reachability.connected);
      expect(resolved(), isNot(contains(id)), reason: 'the machine has not said yet what waits');

      answer.complete();
      await World.settle(tester);
      expect(open(), contains(id), reason: 'the machine still lists it as waiting');
      expect(resolved(), isNot(contains(id)));
    } finally {
      await state.dispose();
    }
  });

  // Harm: the text a person has just read is gone, since somebody else decided while it was being read.
  testWidgets('a text that arrives after the message was decided stays with its row', (tester) async {
    final state = await prepare(tester, locked: false);
    try {
      final machine = state.machines.current;
      final backend = state.backends[machine.name]!;
      final message = waitingOnOther(backend);
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);
      backend.heldForAPerson.clear();
      await state.machines.of(machine).mailboxes.refresh();
      await World.settle(tester);

      state.attention.messageRead(
        machine,
        message,
        HeldMessageRead.from(
          said(contract.ReadHeldAnswer.fromJson, {
            'outcome': 'FOUND',
            'message': message.handle,
            'standing': 'held',
            'text': ['Please review this work.'],
          }),
        ),
      );
      final row = state.attention.recentlyResolved.single.row;
      expect(row.id, 'message ${machine.name}/alpha/${message.handle}');
      expect(row.read?.text, ['Please review this work.']);
    } finally {
      await state.dispose();
    }
  });
}
