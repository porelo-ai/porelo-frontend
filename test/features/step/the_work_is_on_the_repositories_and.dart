import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the work {'porelo-checkout-migrate'} is on the repositories {'libs/core'}, {'apps/web'} and {'docs'}
Future<void> theWorkIsOnTheRepositoriesAnd(WidgetTester tester, String work, String a, String b, String c) async {
  World.backend.sayOfTask(work, <String, dynamic>{
    'sources': <Map<String, dynamic>>[
      for (final directory in <String>[a, b, c])
        <String, dynamic>{
          'directory': directory,
          'address': 'https://forge.example.org/acme/${directory.split('/').last}.git',
          'branch': 'porelo/migrate',
          'pushChecked': true,
          'builds': <dynamic>[],
          'buildReader': 'forgejo',
          'buildProblem': '',
        },
    ],
  });
  await World.settle(tester);
}
