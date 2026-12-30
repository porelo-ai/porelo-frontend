import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/connections_menu.dart';
import '../support/world.dart';
import 'i_show_the_vault.dart';

/// Usage: I grant {'jira'} from the store
Future<void> iGrantFromTheStore(WidgetTester tester, String name) async {
  await iShowTheVault(tester);
  await openTheMenuOf(tester, name);
  await tester.tap(credentialMenuEntry('grant $name'));
  await World.settle(tester);
  expect(
    find.byKey(const Key('grant-dialog')),
    findsOneWidget,
    reason: 'the grant must start before its reply is sent',
  );
}
