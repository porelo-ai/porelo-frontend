import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/ui/choice_field.dart';

import '../support/e2e.dart';
import '../support/new_person.dart';
import '../support/remote.dart';

/// Usage: the work starts on {'my-first'}, which is in default now
Future<void> theWorkStartsOnWhichIsInDefaultNow(WidgetTester tester, String name) async {
  if (!walkingAsANewPerson) return;
  // The form opened for this repository stands on the task; its repository is the step before.
  await tester.tap(find.byKey(const Key('wizard-back')));
  await pumpFor(tester);
  final field = tester
      .widgetList<ChoiceField<Object?>>(find.byWidgetPredicate((each) => each is ChoiceField))
      .where((each) => each.id == 'start-repository')
      .single;
  expect(field.value, name);
  await tester.tap(find.byKey(const Key('wizard-next')));
  await pumpFor(tester);
  final listed = await onTheTestMachine(r'PATH="$HOME/.local/bin:$PATH"; porelo project default list --json');
  expect(defaultListed(listed), contains(name), reason: listed);
}
