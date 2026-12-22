import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: a backend that offers only the core
Future<void> aBackendThatOffersOnlyTheCore(WidgetTester tester) async {
  await World.startBackend(<Task>[
    // Nothing waits at a gate where there is none.
    for (final each in World.work)
      if (each.waiting == 0) each,
  ]);
  World.backend.offersOnly({});
}
