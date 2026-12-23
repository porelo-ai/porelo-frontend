import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the change {'plan'} was merged here signed with {'SHA256:person'}
Future<void> theChangeWasMergedHereSignedWith(WidgetTester tester, String name, String fingerprint) async {
  expect(World.backend.bundlesTaken, <String>[name]);
  expect(World.backend.mergesPrepared.single.name, name);
  expect(World.backend.mergesAsked.single.fingerprint, fingerprint);
  expect(World.backend.mergesPushed, <String>[World.backend.mergesPrepared.single.commit]);
}
