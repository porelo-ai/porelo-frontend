import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the waiting push is of source level {'E1'} and risk class {'C0'}
Future<void> theWaitingPushIsOfSourceLevelAndRiskClass(WidgetTester tester, String source, String risk) async {
  final gate = World.backend.theGate;
  final head = gate.pending.first;
  World.backend.theGate = GateState(
    mirror: gate.mirror,
    mode: gate.mode,
    seededFrom: gate.seededFrom,
    pending: <PendingPush>[
      PendingPush(
        name: head.name,
        commit: head.commit,
        subject: head.subject,
        waiting: head.waiting,
        at: head.at,
        fetch: head.fetch,
        sourceLevel: source,
        riskClass: risk,
      ),
    ],
  );
}
