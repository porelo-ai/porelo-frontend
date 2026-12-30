import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';

/// Usage: the menu of the vault says {'porelo vault passphrase'}
Future<void> theMenuOfTheVaultSays(WidgetTester tester, String words) async {
  expect(tester.widget<CommandMenu>(find.byKey(const Key('vault-actions'))).tooltip, contains(words));
}
