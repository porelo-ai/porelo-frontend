import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/connections_menu.dart';
import '../support/credentials.dart';
import '../support/world.dart';

/// Usage: I add a connection to {'https://gitlab.example/acme/'}
Future<void> iAddAConnectionTo(WidgetTester tester, String match) async {
  await openTheConnectionsMenu(tester);
  await tester.tap(connectionsMenuEntry('add-connection'));
  await World.settle(tester);
  // Porelo's own git serves any address; the instance is named by hand, and its path apart from its address.
  final instance = instanceOfMatch(match);
  await World.choose(tester, 'connection-instance', 'instance-other');
  await World.choose(tester, 'connection-adapter', 'adapter-git');
  await tester.enterText(find.byKey(const Key('connection-address')), instance.address);
  await World.settle(tester);
  if (instance.path.isNotEmpty) {
    await tester.enterText(find.byKey(const Key('connection-path')), instance.path);
    await World.settle(tester);
  }
}
