import 'package:flutter_test/flutter_test.dart';

import '../../support/menu_entries.dart';

/// Usage: the menu does not hold {"Open its plan's chat"}
Future<void> theMenuDoesNotHold(WidgetTester tester, String label) async =>
    expect(await revealMenuEntryLabeled(tester, label), findsNothing);
