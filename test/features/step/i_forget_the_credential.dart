import 'package:flutter_test/flutter_test.dart';

import '../support/connections_menu.dart';
import '../support/world.dart';

/// Usage: I forget the credential {'key-github'}
Future<void> iForgetTheCredential(WidgetTester tester, String id) async {
  await openTheConnectionsMenu(tester);
  await tester.tap(connectionsMenuEntry('forget $id'));
  await World.settle(tester);
}
