import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show defaultProject;

import '../support/e2e.dart';
import '../support/rehearsal.dart' show untilTheFormGoesOn;
import 'the_test_machine_has_a_repository_to_work_on.dart';

/// Opens the start in default as the window offers it: Work, "New work", then the test machine and "Default" on the
/// start's first step.
Future<void> openTheDefaultFromWork(WidgetTester tester) async {
  await toThePlace(tester, 'work');
  // Stands on the list's own head. A machine with no work has only the first steps, whose third
  // opens once the second is skipped for Default.
  final list = find.byKey(const Key('work-view-list'));
  if (list.evaluate().isNotEmpty) {
    await tester.tap(list);
    await pumpFor(tester);
  }
  final newWork = find.byKey(const Key('new-work'));
  final first = find.byKey(const Key('first-new-work'));
  final skip = find.byKey(const Key('first-no-project'));
  await pumpUntil(
    tester,
    () => newWork.evaluate().isNotEmpty || first.evaluate().isNotEmpty || skip.evaluate().isNotEmpty,
    timeout: const Duration(seconds: 30),
    what: 'the way to new work',
  );
  if (newWork.evaluate().isEmpty && first.evaluate().isEmpty) {
    await tester.tap(skip);
    await pumpFor(tester);
  }
  await tester.tap(newWork.evaluate().isNotEmpty ? newWork : first);
  await pumpFor(tester);
  await pumpUntil(
    tester,
    () => find.byKey(const Key('place-field start-machine')).evaluate().isNotEmpty,
    what: 'the start to open on its machine and its project',
  );
  await _choose(tester, 'start-machine', E2e.name);
  await _choose(tester, 'start-project', defaultProject);
  await untilTheFormGoesOn(tester);
  await tester.tap(find.byKey(const Key('wizard-next')));
  await pumpUntil(
    tester,
    () => find.byKey(const Key('start-way address')).evaluate().isNotEmpty,
    what: 'the ways to name a repository of default',
  );
}

/// Chooses [name] in the list [id] of the start's first step, once it can be opened.
Future<void> _choose(WidgetTester tester, String id, String name) async {
  final field = find.byKey(Key('place-field $id'));
  await pumpUntil(
    tester,
    () => field.evaluate().isNotEmpty && tester.widget<InkWell>(field).onTap != null,
    what: 'the list $id to be offered',
  );
  await tester.tap(field);
  await pumpFor(tester);
  await tester.tap(find.byKey(ValueKey<String>('place-choice $id $name')));
  await pumpFor(tester);
}

/// Names the repository of the test machine by its address, and goes on to the task.
Future<void> goOnWithItsAddress(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const Key('start-way address')));
  await pumpFor(tester);
  await tester.enterText(find.byKey(const Key('default-address')), theRepositoryThere!);
  await pumpFor(tester);
  await tester.tap(find.byKey(const Key('wizard-next')));
  await pumpUntil(
    tester,
    () =>
        find.byKey(const ValueKey<String>('wizard-at 3')).evaluate().isNotEmpty ||
        find.byKey(const Key('default-problem')).evaluate().isNotEmpty,
    timeout: const Duration(seconds: 60),
    what: 'the machine to put $name into default and the start to go on',
  );
  expect(find.byKey(const Key('default-problem')), findsNothing);
}

/// Usage: I start work on the repository {'e2e-default'} in default from the interface
///
/// New work under Work, the machine, Default, the repository's address, and on to the task.
Future<void> iStartWorkOnTheRepositoryInDefaultFromTheInterface(WidgetTester tester, String name) async {
  await openTheDefaultFromWork(tester);
  await goOnWithItsAddress(tester, name);
}
