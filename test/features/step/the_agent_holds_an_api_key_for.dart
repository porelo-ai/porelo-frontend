import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the agent {'an-agent'} holds an api key for {'a-provider'}
Future<void> theAgentHoldsAnApiKeyFor(WidgetTester tester, String agent, String provider) async {
  World.backend.theSignInsItsAgentsHold = <ImportableCredential>[
    ...World.backend.theSignInsItsAgentsHold,
    ImportableCredential(agent: agent, provider: provider, kind: 'api-key'),
  ];
}
