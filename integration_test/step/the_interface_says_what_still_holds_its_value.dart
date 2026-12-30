import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the interface says what still holds its value
Future<void> theInterfaceSaysWhatStillHoldsItsValue(WidgetTester tester) async {
  final said = tester.widget<Text>(find.byKey(const Key('connections-removed'))).data ?? '';
  // The key is a file of the machine's own, which a removal never touches.
  expect(said, startsWith('Removed '));
  expect(said, matches(RegExp(r'The file .+ stays\.$')));
}
