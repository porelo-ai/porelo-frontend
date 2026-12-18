import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the machine's own signal is shown {false}
Future<void> theMachinesOwnSignalIsShown(WidgetTester tester, bool shown) async {
  // How the machine stands, which its own page says and a project's never does.
  expect(find.byKey(const Key('machine-signal')).evaluate().isNotEmpty, shown);
}
