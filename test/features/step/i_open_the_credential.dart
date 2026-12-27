import 'package:flutter_test/flutter_test.dart';

import '../support/connections_menu.dart';

/// Usage: I open the credential {'key-github'}
Future<void> iOpenTheCredential(WidgetTester tester, String id) async {
  await openTheCredential(tester, id);
}
