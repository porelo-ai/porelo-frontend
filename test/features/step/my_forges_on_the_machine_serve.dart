import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: my forges on the machine serve {'acme/api, acme/web'}
Future<void> myForgesOnTheMachineServe(WidgetTester tester, String names) async {
  World.backend.sources.reached = [
    for (final name in names.split(',').map((each) => each.trim()))
      ReachedRepository(
        instance: 'github.com',
        adapter: 'github',
        fullName: name,
        https: 'https://github.com/$name.git',
        defaultBranch: 'main',
        push: true,
      ),
  ];
}
