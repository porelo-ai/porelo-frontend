import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I take the branch {'develop'}
Future<void> iTakeTheBranch(WidgetTester tester, String name) async {
  await World.tapInView(tester, 'start-branch $name');
}
