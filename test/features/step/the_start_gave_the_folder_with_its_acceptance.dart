import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the start gave the folder {'/home/me/exchange'} with its acceptance
Future<void> theStartGaveTheFolderWithItsAcceptance(WidgetTester tester, String folder) async {
  expect(World.backend.startedHostFolders, [(folder: folder, accepted: true)]);
}
