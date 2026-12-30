import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/rehearsal.dart';

/// Usage: the key it shows is the one read from the server as root
Future<void> theKeyItShowsIsTheOneReadFromTheServerAsRoot(WidgetTester tester) => pictured(tester, () async {
  // The window trusts the key the organization's card holds, and says it on the host's page; the rehearsal read the
  // server's own over its root ssh when it was rented. The key itself is compared, never its comment.
  final read = Rehearsal.hostKey.split(' ').take(2).join(' ');
  final page = find.byKey(ValueKey('machine-page ${Rehearsal.hostName}'));
  await tester.tap(find.descendant(of: page, matching: find.byKey(const Key('machine-details-open'))));
  final line = find.byKey(const ValueKey('machine-detail SSH host key'));
  await pumpUntil(tester, () => line.evaluate().isNotEmpty, what: 'the host page to say its key');
  final said = tester.widget<SelectableText>(line).data!.split(' ').take(2).join(' ');
  expect(said, read, reason: 'the key read from the server as root');
  await tester.tap(find.byKey(const Key('machine-details-close')));
  await pumpFor(tester);
});
