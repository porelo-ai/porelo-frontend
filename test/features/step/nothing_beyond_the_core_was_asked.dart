import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: nothing beyond the core was asked
Future<void> nothingBeyondTheCoreWasAsked(WidgetTester tester) async {
  expect(World.backend.askedBeyond, isEmpty);
  expect(World.backend.sources.asked, isEmpty);
}
