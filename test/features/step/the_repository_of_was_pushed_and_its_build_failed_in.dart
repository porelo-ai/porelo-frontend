import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the repository {'libs/core'} of {'work'} was pushed and its build failed in {'Build / unit tests'}
Future<void> theRepositoryOfWasPushedAndItsBuildFailedIn(
  WidgetTester tester,
  String directory,
  String work,
  String job,
) async {
  World.backend.sayOfSource(work, directory, <String, dynamic>{
    'push': const <String, dynamic>{
      'state': 'pushed',
      'branch': 'porelo/migrate',
      'commit': '0123456789abcdef0123456789abcdef01234567',
      'at': '2026-01-02T03:04:05Z',
    },
    'builds': <dynamic>[
      <String, dynamic>{
        'commit': '0123456789abcdef0123456789abcdef01234567',
        'verdict': 'failure',
        'jobs': <dynamic>[
          <String, dynamic>{'name': job, 'result': 'failure', 'log': 'build-${directory.split('/').last}-1.log'},
        ],
      },
    ],
  });
  await World.settle(tester);
}
