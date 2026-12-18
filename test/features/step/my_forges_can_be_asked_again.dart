import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: my forges can be asked again
Future<void> myForgesCanBeAskedAgain(WidgetTester tester) async {
  World.backend.sources.failing.clear();
}
