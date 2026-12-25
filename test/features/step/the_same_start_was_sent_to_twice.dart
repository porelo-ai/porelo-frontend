import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the same start was sent to {'elsewhere'} twice
Future<void> theSameStartWasSentToTwice(WidgetTester tester, String machine) async {
  expect(machine, 'elsewhere', reason: 'the other machine of this world');
  final sent = World.elsewhere;
  expect(sent.starts, hasLength(2));
  expect(sent.starts.last, sent.starts.first);
  expect(sent.startedFrom.last, sent.startedFrom.first);
  expect(sent.startedModels.last, sent.startedModels.first);
  expect(sent.startedMinutes.last, sent.startedMinutes.first);
  expect(sent.startedWith.last, sent.startedWith.first);
  expect(World.backend.starts, isEmpty);
}
