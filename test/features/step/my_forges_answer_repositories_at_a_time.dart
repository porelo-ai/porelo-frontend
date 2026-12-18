import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: my forges answer {'2'} repositories at a time
Future<void> myForgesAnswerRepositoriesAtATime(WidgetTester tester, String count) async {
  World.backend.sources.rows = int.parse(count);
}
