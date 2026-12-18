import 'package:flutter_test/flutter_test.dart';

import '../support/tiles.dart';

/// Usage: the machine {'elsewhere'} is shown as the same node as {'this machine'}
///
/// Read off that machine's own page, so it is the machine in question that is marked and not
/// merely the words appearing somewhere on screen.
Future<void> theMachineIsShownAsTheSameNodeAs(WidgetTester tester, String name, String other) async {
  expect(await howItIsReached(tester, name), contains('the same node as $other'));
}
