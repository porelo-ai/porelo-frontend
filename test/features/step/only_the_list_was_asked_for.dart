import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: only the list was asked for
Future<void> onlyTheListWasAskedFor(WidgetTester tester) async {
  expect(World.setup.asRootRan, hasLength(1));
  expect(World.setup.asRootRan.single, contains('--list --json'));
}
