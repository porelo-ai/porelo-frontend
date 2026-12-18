import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/templates.dart';

import '../support/world.dart';

/// Usage: the job {'nightly'} is already named on the checkout {'utils4j-shop'} of {'fuinorg/utils4j, acme/shop@next'}
Future<void> theJobIsAlreadyNamedOnTheCheckoutOf(
  WidgetTester tester,
  String name,
  String checkout,
  String repositories,
) async {
  await World.templates.keep(
    Template(
      name: name,
      project: 'default',
      agent: 'an-agent',
      mode: Mode.unattended,
      prompt: 'Run the nightly tests',
      repository: checkout,
      sources: <ChosenSource>[
        for (final each in repositories.split(',').map((each) => each.trim().split('@')))
          ChosenSource('https://github.com/${each.first}.git', branch: each.length > 1 ? each[1] : null),
      ],
    ),
  );
  await World.settle(tester);
}
