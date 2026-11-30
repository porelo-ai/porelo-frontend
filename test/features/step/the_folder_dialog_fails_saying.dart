import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the folder dialog fails saying {'No desktop portal answered'}
Future<void> theFolderDialogFailsSaying(WidgetTester tester, String words) async {
  World.pickFolderFails = words;
}
