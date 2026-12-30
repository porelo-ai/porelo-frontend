import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I fetch it into the clone {'/home/me/checkout'}
Future<void> iFetchItIntoTheClone(WidgetTester tester, String folder) async {
  World.pickedFolder = folder;
  final button = find.byKey(const Key('review-fetch-here'));
  await tester.ensureVisible(button);
  await World.settle(tester);
  await tester.tap(button);
  await World.settle(tester);
}
