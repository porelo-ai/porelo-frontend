import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';
import 'i_choose_the_command.dart';

/// Usage: I shut the store
///
/// From the menu of the vault's page; the answer stays in the dialog until it is closed.
Future<void> iShutTheStore(WidgetTester tester) async {
  await iChooseTheCommand(tester, 'Shut the vault');
  await tester.tap(find.byKey(const Key('vault-confirm')));
  await World.settle(tester);
}
