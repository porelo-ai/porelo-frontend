import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/new_person.dart';
import '../support/remote.dart';

/// Usage: the work starts on {'my-first'}, which is in default now
Future<void> theWorkStartsOnWhichIsInDefaultNow(WidgetTester tester, String name) async {
  if (!walkingAsANewPerson) return;
  // The form went on to the task only once the machine held the repository.
  expect(find.byKey(const ValueKey<String>('wizard-at 2')), findsOneWidget);
  final listed = await onTheTestMachine(r'PATH="$HOME/.local/bin:$PATH"; porelo project default list --json');
  expect(defaultListed(listed), contains(name), reason: listed);
}
