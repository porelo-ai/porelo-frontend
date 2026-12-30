import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: I open the terminal of {'porelo-checkout-schema-work'} from its row
Future<void> iOpenTheTerminalOfFromItsRow(WidgetTester tester, String name) async {
  await toThePlace(tester, 'work');
  final button = find.byKey(ValueKey<String>('tile-open-terminal $name'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await World.settle(tester);
}
