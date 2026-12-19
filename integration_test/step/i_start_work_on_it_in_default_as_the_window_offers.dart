import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';
import 'i_start_work_on_the_repository_in_default_from_the_interface.dart';
import '../support/new_person.dart';

/// Usage: I start work on it in default, as the window offers
///
/// New work, Default, the repository's address, and on to the task: the repository goes into default on the way.
Future<void> iStartWorkOnItInDefaultAsTheWindowOffers(WidgetTester tester) async {
  if (!walkingAsANewPerson) return;
  // Work in the Default project starts under Work (walk 10: Default left Projects).
  await openTheDefaultFromWork(tester);
  noteTheWindow(tester, 'default, which repository');
  await goOnWithItsAddress(tester, 'the repository');
  await pumpFor(tester, const Duration(seconds: 3));
  noteTheWindow(tester, 'starting work, as it opens');
}
