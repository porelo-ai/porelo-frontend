import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the message reads exactly {'please look at the diff'}
Future<void> theMessageReadsExactly(WidgetTester tester, String text) async {
  expect(tester.widget<SelectableText>(find.byKey(const Key('held-message-part 0'))).data, text);
}
