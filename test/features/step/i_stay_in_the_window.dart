import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I stay in the window
Future<void> iStayInTheWindow(WidgetTester tester) async {
  await tester.tap(find.text('Stay'));
  await World.settle(tester);
}
