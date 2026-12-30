import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/remote.dart';

/// Usage: the machine lists that message as refused by a person
Future<void> theMachineListsThatMessageAsRefusedByAPerson(WidgetTester tester) async {
  final listed = await onTheTestMachine(
    'PATH="\$HOME/.local/bin:\$PATH"; porelo talk held ${containerOf('e2e-talk', 'e2e-talk')} --json',
  );
  final held = listedAsJson(listed, const <String>[
    'message',
    'standing',
  ]).where((each) => textOf(each, 'message') == theHeldMessage).toList();
  expect(held, hasLength(1), reason: 'the machine does not list $theHeldMessage as held: $listed');
  expect(textOf(held.single, 'standing'), contains('refused'), reason: listed);
  // The dialog closed itself once decided; closed here only where it stayed.
  if (find.byKey(const Key('held-message-close')).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(const Key('held-message-close')));
    await pumpFor(tester);
  }
}
