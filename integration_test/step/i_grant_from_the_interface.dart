import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';

/// Usage: I grant {'e2e-grant'} from the interface
Future<void> iGrantFromTheInterface(WidgetTester tester, String entry) async {
  await switchTo(tester, E2e.name);
  await chooseInTheFinder(tester, 'Show the vault');
  await tapInTheMenuOf(tester, entry, 'grant $entry');
  await pumpUntilShown(tester, const Key('grant-dialog'));
}
