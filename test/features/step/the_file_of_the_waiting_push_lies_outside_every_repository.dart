import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the file {'README.md'} of the waiting push lies outside every repository
Future<void> theFileOfTheWaitingPushLiesOutsideEveryRepository(WidgetTester tester, String file) async {
  World.backend.outsideSources = <String>[file];
}
