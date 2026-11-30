import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the review was read again after the trial
Future<void> theReviewWasReadAgainAfterTheTrial(WidgetTester tester) async {
  // Once when the push was opened, once after the trial.
  expect(World.backend.reviewedIn, hasLength(2));
}
