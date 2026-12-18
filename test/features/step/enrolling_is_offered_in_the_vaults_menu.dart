import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/menu_entries.dart';
import '../support/world.dart';
import 'i_show_the_vault.dart';

/// Usage: enrolling is offered in the vault's menu
Future<void> enrollingIsOfferedInTheVaultsMenu(WidgetTester tester) async {
  await iShowTheVault(tester);
  await World.tapInView(tester, 'vault-actions');
  final item = menuEntry('Enroll this device on this machine');
  expect(item, findsOneWidget);
  expect(menuEntryEnabled(tester, item), isTrue);
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await World.settle(tester);
}
