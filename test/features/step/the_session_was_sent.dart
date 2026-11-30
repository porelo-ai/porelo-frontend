import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the session was sent {'ls -l'}
///
/// Exactly that, once: no other send holds it, so a second typing or a longer line fails.
Future<void> theSessionWasSent(WidgetTester tester, String input) async {
  expect(World.terminals.last.typed.where((each) => each.contains(input)), <String>[input]);
}
