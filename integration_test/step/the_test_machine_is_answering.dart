import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';

/// Usage: the test machine is answering
Future<void> theTestMachineIsAnswering(WidgetTester tester) async {
  await switchTo(tester, E2e.name);
  // Its own page shows what it holds as read now only while it answers; as last known, or not at all, otherwise.
  await pumpUntil(
    tester,
    () =>
        find.byKey(const Key('machine-figure tasks')).evaluate().isNotEmpty &&
        find.byKey(const Key('machine-figures-old')).evaluate().isEmpty,
    timeout: const Duration(seconds: 45),
    what: '${E2e.name} answering',
  );
}
