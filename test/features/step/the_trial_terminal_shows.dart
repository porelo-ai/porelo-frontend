import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

/// Usage: the trial terminal shows {'All 12 tests passed'}
Future<void> theTrialTerminalShows(WidgetTester tester, String words) async {
  final view = tester.widget<TerminalView>(find.byKey(const Key('unlock-terminal')));
  expect(view.terminal.buffer.getText(), contains(words));
}
