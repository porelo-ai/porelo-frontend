import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I start it
Future<void> iStartIt(WidgetTester tester) async {
  await World.pressStart(tester);
}
