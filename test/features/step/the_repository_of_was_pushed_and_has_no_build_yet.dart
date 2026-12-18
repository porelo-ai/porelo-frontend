import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the repository {'apps/web'} of {'work'} was pushed and has no build yet
Future<void> theRepositoryOfWasPushedAndHasNoBuildYet(WidgetTester tester, String directory, String work) async {
  World.backend.sayOfSource(work, directory, <String, dynamic>{
    'push': const <String, dynamic>{
      'state': 'pushed',
      'branch': 'porelo/migrate',
      'commit': '0123456789abcdef0123456789abcdef01234567',
      'at': '2026-01-02T03:04:05Z',
    },
  });
  await World.settle(tester);
}
