import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/menu_entries.dart';
import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: the project {'checkout'} is marked as silent
Future<void> theProjectIsMarkedAsSilent(WidgetTester tester, String project) async {
  await lookingAtTheProjects(tester, () async {
    // A switch whose state cannot be seen is one people turn off twice and never back on.
    // Its row's menu says it, by offering to turn them on again.
    await tester.tap(find.byKey(ValueKey<String>('projects-menu ${World.machines.current.name}/$project')));
    await World.settle(tester);
    expect(await revealMenuEntryLabeled(tester, 'Tell me about $project again'), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await World.settle(tester);
  });
}
