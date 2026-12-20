import 'package:flutter_test/flutter_test.dart';

import '../../support/menu_entries.dart';

/// Usage: the menu holds {"Open its plan's chat"}
Future<void> theMenuHolds(WidgetTester tester, String label) async =>
    expect(await revealMenuEntryLabeled(tester, label), findsOneWidget);
