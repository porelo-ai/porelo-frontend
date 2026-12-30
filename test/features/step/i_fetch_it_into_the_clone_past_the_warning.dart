import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I fetch it into the clone {'/home/me/checkout'} past the warning
Future<void> iFetchItIntoTheClonePastTheWarning(WidgetTester tester, String folder) async {
  World.pickedFolder = folder;
  final button = find.byKey(const Key('review-fetch-here'));
  await tester.ensureVisible(button);
  await World.settle(tester);
  await tester.tap(button);
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('fetch-here-anyway')));
  await World.settle(tester);
}
