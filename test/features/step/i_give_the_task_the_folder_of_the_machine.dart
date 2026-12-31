import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Unfolds the card where it is folded, and chooses the folder in the dialog it opens.
///
/// Usage: I give the task the folder {'/home/me/exchange'} of the machine
Future<void> iGiveTheTaskTheFolderOfTheMachine(WidgetTester tester, String folder) async {
  World.backend.sources.putAFolder(folder);
  await World.openMoreOptions(tester);
  if (find.byKey(const Key('start-host-folder')).evaluate().isEmpty) {
    await World.tapInView(tester, 'start-host-folder-fold');
  }
  await World.tapInView(tester, 'start-host-folder');
  await World.tapInView(tester, 'folder $folder');
  await World.tapInView(tester, 'folder-use');
}
