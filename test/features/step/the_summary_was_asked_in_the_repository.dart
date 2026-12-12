import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the summary was asked in the repository {'checkout'}
///
/// The machine takes the repository as required and has no default for it: every summary names it.
Future<void> theSummaryWasAskedInTheRepository(WidgetTester tester, String repository) async {
  expect(World.backend.summariesAsked, isNotEmpty, reason: 'no summary was asked');
  expect({for (final asked in World.backend.summariesAsked) asked.repository}, <String>{repository});
}
