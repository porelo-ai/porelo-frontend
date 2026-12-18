import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the machine was asked to keep {'shop vendor/lib https://example.org/lib.git main'}
Future<void> theMachineWasAskedToKeep(WidgetTester tester, String what) async {
  expect(World.backend.sources.asked.where((each) => each.startsWith('KeepSubtreeSource ')), <String>[
    'KeepSubtreeSource $what',
  ]);
}
