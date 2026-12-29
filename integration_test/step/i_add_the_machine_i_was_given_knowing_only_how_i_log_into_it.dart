import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';
import '../support/new_person.dart';

/// Usage: I add the machine I was given, knowing only how I log into it
///
/// What a new person knows: the address and their login. Not a socket and not a uid: the wizard finds the Porelo there.
Future<void> iAddTheMachineIWasGivenKnowingOnlyHowILogIntoIt(WidgetTester tester) async {
  if (!walkingAsANewPerson) return;
  await addTheTestMachine(tester, note: (step) => noteTheWindow(tester, step));
}
