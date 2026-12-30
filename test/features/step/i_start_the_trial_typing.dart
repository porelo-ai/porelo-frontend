import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I start the trial typing {'make test'}
///
/// Each word is one argument, on a line of its own, as the field takes them.
Future<void> iStartTheTrialTyping(WidgetTester tester, String command) async {
  await tester.enterText(find.byKey(const Key('trial-command')), command.split(' ').join('\n'));
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('trial-start')));
  await World.settle(tester);
}
