import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the pull request {128} into {'main'} is open from {'feature/x'} on {'elsewhere'}
Future<void> thePullRequestIntoIsOpenFromOn(
  WidgetTester tester,
  int number,
  String target,
  String branch,
  String machine,
) async {
  expect(machine, 'elsewhere', reason: 'the other machine of this world');
  World.elsewhere.sources.openPages[branch] = [
    [OpenPullRequest(number, url: World.pullRequestAt(number), title: 'Keep the cart', target: target)],
  ];
}
