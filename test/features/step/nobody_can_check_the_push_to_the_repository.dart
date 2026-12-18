import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: nobody can check the push to the repository {'api'}
Future<void> nobodyCanCheckThePushToTheRepository(WidgetTester tester, String directory) async {
  World.backend.pushNotAsked.add(directory);
}
