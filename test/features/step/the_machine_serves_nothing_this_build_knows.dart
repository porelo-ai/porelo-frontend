import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../../support/capabilities.dart';
import '../support/world.dart';

/// Usage: the machine serves nothing this build knows
Future<void> theMachineServesNothingThisBuildKnows(WidgetTester tester) async {
  World.backend.whatItIs = ServiceInfo(
    product: 'Porelo',
    version: '9.0.0',
    vendor: 'fuin.org',
    contracts: const <String>['MessageSluice'],
    capabilities: offersEverything,
  );
}
