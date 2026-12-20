import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the work starts on {'elsewhere'} from the branch {'feature/x'}
Future<void> theWorkStartsOnFromTheBranch(WidgetTester tester, String machine, String branch) async {
  expect(machine, 'elsewhere', reason: 'the other machine of this world');
  expect(World.elsewhere.starts, hasLength(1));
  expect(World.elsewhere.startedFrom.single, branch);
  expect(World.backend.starts, isEmpty);
}
