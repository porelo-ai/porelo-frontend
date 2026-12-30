import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I choose online for it
Future<void> iChooseOnlineForIt(WidgetTester tester) async {
  final online = find.byKey(const Key('class-online'));
  await tester.ensureVisible(online);
  await tester.tap(online);
  await World.settle(tester);
}
