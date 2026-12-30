import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/shown_text.dart';
import 'package:porelo_frontend/src/ui/held_message_view.dart';
import 'package:porelo_frontend/src/ui/told_parts.dart';

import '../features/support/world.dart';

void main() {
  Future<({FakeBackend backend, FleetModel fleet})> open(
    WidgetTester tester, {
    String standing = 'refused-by-filter',
    String direction = 'out',
    String? listedDirection,
    String reason = '',
    String cause = '',
    List<HeldExplanation> findings = const [],
    List<String> parts = const ['Please review this change.'],
    double width = 1280,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    final message = HeldMessage(
      task: 'porelo-example-a-task-with-a-long-name',
      standing: standing,
      message: 'held.json',
      id: 'm1',
      role: 'ROLE_AGENT',
      peer: 'reviewer',
      kind: '',
      at: '',
      reason: reason,
      direction: listedDirection ?? direction,
    );
    final read = HeldMessageRead(
      outcome: 'FOUND',
      standing: standing,
      message: message.message,
      id: message.id,
      role: message.role,
      peer: message.peer,
      kind: '',
      at: '',
      text: parts,
      reason: reason,
      direction: direction,
      cause: cause,
      explanations: findings,
    );
    final backend = FakeBackend([])
      ..heldForAPerson.add(message)
      ..readable[message.handle] = read;
    final fleet = FleetModel(backend);
    addTearDown(fleet.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => HeldMessageDialog(fleet: fleet, message: message),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await World.settle(tester);
    return (backend: backend, fleet: fleet);
  }

  // Harm: free text could disguise a refusal or manufacture a known cause.
  testWidgets('an unknown cause and raw answer cannot weaken a filter refusal', (tester) async {
    final state = await open(tester, cause: 'new-cause', reason: 'outside every-message filter');
    expect(
      find.byType(ToldWarning),
      findsOneWidget,
      reason: 'the standing must keep its warning despite unknown fields',
    );
    expect(
      find.text('Why it waits was not said.'),
      findsOneWidget,
      reason: 'an empty summary must stay explicitly unknown',
    );
    final safe = find.byKey(const Key('refuse-message'));
    expect(tester.widget(safe), isA<FilledButton>(), reason: 'a refusal must retain its safe highlighted answer');
    await tester.tap(safe);
    await World.settle(tester);
    expect(
      state.backend.released.single.refuse,
      isTrue,
      reason: 'unknown fields must never turn refusal into delivery',
    );
  });

  // Harm: the highlighted answer or Enter could send content the filter refused without a deliberate override.
  testWidgets('the highlighted answer and Enter after a finding never deliver', (tester) async {
    for (final direction in ['in', 'out']) {
      for (final standing in ['held', 'refused-by-filter']) {
        for (final enter in [false, true]) {
          final state = await open(tester, standing: standing, direction: direction, cause: 'filter');
          final safe = find.byKey(const Key('refuse-message'));
          expect(
            tester.widget(find.byType(FilledButton)),
            same(tester.widget(safe)),
            reason: 'the visually prominent action must keep the filter refusal',
          );
          if (enter) {
            expect(
              Focus.of(tester.element(find.descendant(of: safe, matching: find.byType(Text)))).hasFocus,
              isTrue,
              reason: 'the default keyboard answer must be the refusal',
            );
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          } else {
            await tester.tap(safe);
          }
          await World.settle(tester);
          expect(state.backend.released, [
            (task: 'porelo-example-a-task-with-a-long-name', id: 'held.json', refuse: true),
          ], reason: 'both default answers must refuse exactly the message read');
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
    }
  });

  // Harm: dropping or altering the machine summary hides evidence, while unsafe characters can forge its meaning.
  testWidgets('the machine summary stays visible and uses the outside text helpers', (tester) async {
    final state = await open(
      tester,
      cause: 'filter',
      findings: const [HeldExplanation(summary: 'machine supplied \u202e https://example.org/path?private=value END')],
    );
    final warning = find.byKey(const Key('held-message-standing'));
    final words = tester.widget<Text>(find.descendant(of: warning, matching: find.byType(Text)).last).data!;
    expect(words, startsWith('machine supplied'), reason: 'the supplied summary must replace the missing-summary line');
    expect(words, endsWith(' END'), reason: 'the summary must stay whole');
    expect(words, contains(r'\u{202e}'), reason: 'direction characters must not forge the displayed explanation');
    expect(words, isNot(contains('private=value')), reason: 'addresses in machine text must not expose query secrets');
    expect(state.backend.released, isEmpty, reason: 'showing a summary must never decide the message');
  });

  // Harm: a finding left out lets a person release a secret that was found.
  testWidgets('every finding stands in the warning and with its explanation in the part that opens', (tester) async {
    await open(
      tester,
      cause: 'filter',
      reason: 'the whole answer',
      findings: const [
        HeldExplanation(ruleId: 'ENCODED_DATA', summary: 'It looks like encoded data.', reason: 'A run of characters.'),
        HeldExplanation(ruleId: 'ENCODED_DATA', summary: 'It looks like encoded data.', reason: 'It carries base64.'),
        HeldExplanation(ruleId: 'CLOUD_KEY', summary: 'It looks like an access key ID.'),
      ],
    );
    expect(find.text('It looks like encoded data.'), findsOneWidget, reason: 'an equal sentence stands once');
    expect(find.text('It looks like an access key ID.'), findsOneWidget, reason: 'no finding hides another');
    await tester.ensureVisible(find.text('The full answer of the filter'));
    await tester.tap(find.text('The full answer of the filter'));
    await World.settle(tester);
    for (final said in ['A run of characters.', 'It carries base64.', 'CLOUD_KEY']) {
      expect(find.text(said), findsOneWidget, reason: '$said is part of the answer');
    }
    // Without an explanation its sentence stands there too.
    expect(find.text('It looks like an access key ID.'), findsNWidgets(2));
  });

  // Harm: cutting a message or hiding invisible characters conceals content the person is asked to release.
  testWidgets('the message is shown whole with invisible characters written out', (tester) async {
    final whole = '${List.filled(70000, 'x').join()}\u200b\u202e\nTHE END';
    final state = await open(tester, parts: [whole, '**[inert](https://example.org)**\u0000']);
    for (final (index, part) in [whole, '**[inert](https://example.org)**\u0000'].indexed) {
      final shown = tester.widget<SelectableText>(find.byKey(Key('held-message-part $index'))).data;
      expect(shown, writtenOut(part), reason: 'every part must remain complete, inert evidence before delivery');
    }
    expect(state.backend.released, isEmpty, reason: 'rendering the whole evidence must not release it');
  });

  // Harm: a refusal report could mislead the person into believing the outside sender received notice.
  testWidgets('an incoming refusal uses the read direction to report only this tasks agent', (tester) async {
    final state = await open(tester, standing: 'held', direction: 'in', listedDirection: 'out');
    await tester.enterText(find.byKey(const Key('held-message-refuse-reason')), 'Needs review');
    await tester.tap(find.byKey(const Key('refuse-message')));
    await World.settle(tester);
    final report = tester
        .widget<Text>(find.descendant(of: find.byKey(const Key('held-message-decided')), matching: find.byType(Text)))
        .data!;
    expect(
      report,
      contains('Its agent is told that a message was refused'),
      reason: 'only the intended receiver is notified of an incoming refusal',
    );
    expect(
      report,
      contains('The sender is not told'),
      reason: 'the report must not promise a notice that never happens',
    );
    expect(
      report,
      isNot(contains('The task that wrote it is told')),
      reason: 'the stale listing must not turn a receiver refusal into a sender report',
    );
    expect(state.backend.released.single.refuse, isTrue);
    expect(state.backend.refusalReasons, ['Needs review'], reason: 'the refusal must retain the persons explanation');
  });

  // Harm: overflow at a narrow width can hide the evidence or the safe answer and make the wrong action likely.
  testWidgets('at 390 wide the whole message and opened records remain reachable without overflow', (tester) async {
    final state = await open(
      tester,
      width: 390,
      reason: List.filled(400, 'filter answer ').join(),
      parts: [List.filled(2000, 'x').join()],
    );
    expect(tester.takeException(), isNull, reason: 'the initial decision must fit at the supported narrow width');
    for (final title in ['The full answer of the filter', 'What the machine recorded']) {
      final detail = find.widgetWithText(ExpansionTile, title);
      await tester.ensureVisible(detail);
      await tester.tap(find.descendant(of: detail, matching: find.text(title)));
      await World.settle(tester);
      expect(tester.takeException(), isNull, reason: 'opened evidence must scroll instead of overflowing');
    }
    final safe = find.byKey(const Key('refuse-message'));
    await tester.ensureVisible(safe);
    await tester.tap(safe);
    await World.settle(tester);
    expect(
      state.backend.released.single.refuse,
      isTrue,
      reason: 'the safe answer must stay reachable beside the evidence',
    );
  });
}
