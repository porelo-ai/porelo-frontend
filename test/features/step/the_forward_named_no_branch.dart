import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the forward named no branch
Future<void> theForwardNamedNoBranch(WidgetTester tester) async {
  expect(World.backend.approvalsAsked.single.branch, isNull);
}
