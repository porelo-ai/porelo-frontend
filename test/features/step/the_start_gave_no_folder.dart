import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the start gave no folder
Future<void> theStartGaveNoFolder(WidgetTester tester) async {
  expect(World.backend.startedHostFolders, [(folder: null, accepted: false)]);
}
