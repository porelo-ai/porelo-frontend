import 'package:flutter_test/flutter_test.dart';

import '../support/connections_menu.dart';
import 'i_choose_the_command.dart';

/// Usage: I show the vault
Future<void> iShowTheVault(WidgetTester tester) async {
  await iChooseTheCommand(tester, 'Show the vault');
  await openTheDevices(tester);
}
