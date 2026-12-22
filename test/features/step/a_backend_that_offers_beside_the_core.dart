import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: a backend that offers {'Gate, Vault'} beside the core
Future<void> aBackendThatOffersBesideTheCore(WidgetTester tester, String functions) async {
  await World.startBackend(World.work);
  World.backend.offersOnly(functions.split(', ').toSet());
}
