import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the machine cannot start several repositories
Future<void> theMachineCannotStartSeveralRepositories(WidgetTester tester) async {
  World.backend.sourcesNotServed = 'This machine needs a newer Porelo.';
}
