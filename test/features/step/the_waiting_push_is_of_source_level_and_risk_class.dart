import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the waiting push is of source level {'E1'} and risk class {'C0'}
Future<void> theWaitingPushIsOfSourceLevelAndRiskClass(WidgetTester tester, String source, String risk) async {
  // As `Pending` is agreed to answer them, beside the push's own fields.
  final head = World.backend.theGate.pending.first;
  World.backend.theGate = GateState.from(<String, dynamic>{
    'mirror': World.backend.theGate.mirror,
    'mode': World.backend.theGate.mode,
    'seededFrom': World.backend.theGate.seededFrom,
    'pending': <Map<String, dynamic>>[
      <String, dynamic>{
        'name': head.name,
        'commit': head.commit,
        'subject': head.subject,
        'waiting': head.waiting,
        'at': head.at,
        'fetch': head.fetch,
        'sourceLevel': source,
        'riskClass': risk,
      },
    ],
  });
}
