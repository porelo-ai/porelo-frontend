import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the machine {'the build machine'} is watched through {'/tmp/porelo-build.sock'}
Future<void> theMachineIsWatchedThrough(WidgetTester tester, String name, String socket) async {
  final watched = World.machines.all.where((each) => each.name == name).toList();
  expect(watched, hasLength(1), reason: 'only these are watched: ${World.machines.all.map((each) => each.name)}');
  expect(watched.single.socketPath, socket);
  expect(watched.single.host, isEmpty, reason: 'nothing here logs in to it');
}
