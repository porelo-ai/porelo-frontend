import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the launch was in the repository {'shop'} alone
Future<void> theLaunchWasInTheRepositoryAlone(WidgetTester tester, String repository) async {
  expect(World.backend.starts.last.repository, repository);
  expect(World.backend.startedSources.last, isNull);
}
