import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I do not give it the entry {'a-provider'}
Future<void> iDoNotGiveItTheEntry(WidgetTester tester, String entry) async {
  await World.openMoreOptions(tester);
  await World.tapInView(tester, 'start-credential-remove $entry');
}
