import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/remote.dart';

/// Usage: I put away the start of the repository {'e2e-default'}
///
/// The form closes at once and takes the repository out behind it, which is waited for here and judged by the next step.
Future<void> iPutAwayTheStartOfTheRepository(WidgetTester tester, String name) async {
  // Left from its first step alone.
  while (find.byKey(const Key('wizard-back')).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(const Key('wizard-back')));
    await pumpFor(tester);
  }
  await tester.tap(find.byKey(const Key('wizard-leave')));
  await pumpFor(tester);
  final confirm = find.byKey(const Key('wizard-confirm leave'));
  if (confirm.evaluate().isNotEmpty) {
    await tester.tap(confirm);
    await pumpFor(tester);
  }
  for (var again = 0; again < 15; again++) {
    final listed = await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"; porelo project default list --json');
    if (!defaultListed(listed).contains(name)) return;
    await pumpFor(tester, const Duration(seconds: 1));
  }
}
