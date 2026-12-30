import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/gate_view.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: I approve each author's work at the gate
///
/// Under Needs you, the gate's row of each author in turn; its review, the push, and Forward it onto the task's own
/// branch, which the gate offers first. Done when the row is gone: the host no longer holds that work.
Future<void> iApproveEachAuthorsWorkAtTheGate(WidgetTester tester) =>
    eachStep(tester, 12, "I approve each author's work at the gate", () async {
      for (final author in EachMachine.found['authors']!.split(' ')) {
        await _approve(tester, author);
      }
    });

/// Approves the work of [first] at the gate, as a person does from Needs you.
Future<void> _approve(WidgetTester tester, String first) async {
  // `attention-row gate <machine>/<task>`, the task named as the host names its container, which ends in its name.
  final row = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        RegExp('^attention-row gate .*${RegExp.escape(first)}\$').hasMatch((w.key! as ValueKey<String>).value),
  );
  final review = find.descendant(of: row, matching: find.byKey(const Key('gate-review')));
  await toThePlace(tester, 'attention');
  await pumpUntil(
    tester,
    () => review.evaluate().isNotEmpty && tester.widget<ButtonStyleButton>(review.first).onPressed != null,
    timeout: const Duration(minutes: 3),
    what: "the review of $first's work offered under Needs you",
  );
  await tester.ensureVisible(review.first);
  await tester.tap(review.first);
  await pumpFor(tester);
  final push = find.descendant(of: find.byType(GateView), matching: find.textContaining(' · waiting '));
  await pumpUntil(tester, () => push.evaluate().isNotEmpty, what: 'the push at the gate');
  await tester.tap(push.first);
  await pumpFor(tester);
  final forward = find.ancestor(of: find.textContaining('Forward it'), matching: find.byType(FilledButton));
  await pumpUntil(tester, () => forward.evaluate().isNotEmpty, what: 'the gate to offer forwarding');
  await tester.ensureVisible(forward.first);
  await tester.tap(forward.first);
  await pumpFor(tester);
  // The task's own branch is offered first; it is taken as offered, never typed.
  await pumpUntil(
    tester,
    () => find.textContaining('porelo/').evaluate().isNotEmpty,
    what: "the task's own branch offered",
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Forward it').last);
  await pumpFor(tester);
  await toThePlace(tester, 'attention');
  await pumpUntil(
    tester,
    () => row.evaluate().isEmpty,
    timeout: const Duration(minutes: 3),
    what: "$first's work to leave the gate",
  );
}
