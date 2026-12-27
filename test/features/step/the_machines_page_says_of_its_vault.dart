import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: the machine's page says of its vault {'Open'}
Future<void> theMachinesPageSaysOfItsVault(WidgetTester tester, String words) async {
  await toTheMachinesPage(tester, World.machines.current.name);
  final vault = find.byKey(const Key('machine-figure credentials'));
  expect(find.descendant(of: vault, matching: find.text(words)), findsOneWidget);
}
