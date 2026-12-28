import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the review of the pull request {128} starts on {'elsewhere'} from {'/home/me/src/tools'}
Future<void> theReviewOfThePullRequestStartsOnFrom(
  WidgetTester tester,
  int number,
  String machine,
  String checkout,
) async {
  expect(machine, 'elsewhere', reason: 'the other machine of this world');
  final started = World.elsewhere.reviewsStarted.single;
  expect((started.checkout, started.url), (checkout, World.pullRequestAt(number)));
  expect(World.elsewhere.starts, isEmpty);
  expect(World.backend.reviewsStarted, isEmpty);
}
