import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: the page of that VM is read
///
/// Its figures come from the daemon in the VM: none shows before it answered, and the vault is the one the setup made.
Future<void> thePageOfThatVmIsRead(WidgetTester tester) => played(tester, 'lima-page Its page is read', () async {
  await untilTheVmAnswers(tester, const Duration(minutes: 2));
  String vault() => find
      .descendant(of: find.byKey(const Key('machine-figure credentials')), matching: find.byType(Text))
      .evaluate()
      .map((each) => (each.widget as Text).data)
      .nonNulls
      .join(' ');
  await untilBy(
    tester,
    soon(const Duration(minutes: 2)),
    () => isThere('machine-figure tasks') && (vault().contains('Open') || vault().contains('Shut')),
    asked: () => 'the tasks and the vault of the VM on its page; the vault says "${vault()}"',
  );
  expect(isThere('machine-figures-old'), isFalse, reason: 'the figures are from before');
});
