import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the agent {'an-agent'} here now holds only {'oauth'} for {'other-provider'}
Future<void> theAgentHereNowHoldsOnlyFor(WidgetTester tester, String agent, String kind, String provider) async {
  World.here.theSignInsItsAgentsHold = <ImportableCredential>[
    for (final each in World.here.theSignInsItsAgentsHold)
      if (each.agent != agent) each,
    ImportableCredential(agent: agent, provider: provider, kind: kind),
  ];
}
