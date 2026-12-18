import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the launch was in {'default'} with the checkout {'api-web'} of {'acme/api, acme/web@develop'}
Future<void> theLaunchWasInWithTheCheckoutOf(
  WidgetTester tester,
  String project,
  String name,
  String repositories,
) async {
  final sent = World.backend.startedSources.single!;
  expect(World.backend.starts.single.project, project);
  expect(sent.checkout, NewCheckout(name));
  expect(sent.sources, [
    for (final each in repositories.split(',').map((each) => each.trim().split('@')))
      ChosenSource(
        each.first.contains('/') ? 'https://github.com/${each.first}.git' : each.first,
        branch: each.length > 1 ? each[1] : null,
      ),
  ]);
}
