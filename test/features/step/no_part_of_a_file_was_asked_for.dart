import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: no part of a file was asked for
Future<void> noPartOfAFileWasAskedFor(WidgetTester tester) async {
  expect(World.backend.pagesOfATask, greaterThan(0), reason: 'the folder was listed');
  expect(World.backend.partsOut, isEmpty);
}
