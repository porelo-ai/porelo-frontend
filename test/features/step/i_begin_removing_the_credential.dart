import 'package:flutter_test/flutter_test.dart';

import '../support/connections_menu.dart';
import '../support/world.dart';

/// Usage: I begin removing the credential {'key-github'}
Future<void> iBeginRemovingTheCredential(WidgetTester tester, String id) async {
  await openTheMenuOf(tester, id);
  await tester.tap(credentialMenuEntry('remove-credential $id'));
  await World.settle(tester);
}
