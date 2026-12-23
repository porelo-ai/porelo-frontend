import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: no token is asked for
Future<void> noTokenIsAskedFor(WidgetTester tester) async {
  expect(World.terminals, isEmpty, reason: 'a token is typed, and a sign-in made, only in a terminal');
}
