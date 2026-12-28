import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I pick the pull request {128} for its review
Future<void> iPickThePullRequestForItsReview(WidgetTester tester, int number) async {
  await World.tapInView(tester, 'review-pull-request');
  await World.tapInView(tester, 'review-pull-request $number');
}
