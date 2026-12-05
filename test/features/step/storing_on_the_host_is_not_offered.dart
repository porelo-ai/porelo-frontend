import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';
import 'starting_says_the_host_lacks_for_builds_stored_by.dart';

/// Usage: storing {'https://ci.example.org/'} on the host is not offered
Future<void> storingOnTheHostIsNotOffered(WidgetTester tester, String address) async {
  expect(find.byKey(ValueKey<String>(storeMissingKey(address))), findsNothing);
  expect(World.terminals, isEmpty, reason: 'nothing ran on this computer');
}
