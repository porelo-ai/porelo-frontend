import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: {'acme/api'} has the branches {'main, develop'}
Future<void> hasTheBranches(WidgetTester tester, String name, String branches) async {
  World.backend.sources.branches['https://github.com/$name.git'] = [
    for (final each in branches.split(',')) each.trim(),
  ];
  World.backend.sources.defaults['https://github.com/$name.git'] = 'main';
}
