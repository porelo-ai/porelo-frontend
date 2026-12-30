import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the peer {'reviewer'} is not held
Future<void> thePeerIsNotHeld(WidgetTester tester, String peer) async {
  expect(tester.widget<SwitchListTile>(find.byKey(ValueKey<String>('peer-held $peer'))).value, isFalse);
}
