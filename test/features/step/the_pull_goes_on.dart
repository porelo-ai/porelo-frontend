import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the pull goes on
Future<void> thePullGoesOn(WidgetTester tester) async {
  World.backend.sources.held.remove('PullSubtrees')!.complete();
  await World.settle(tester);
}
