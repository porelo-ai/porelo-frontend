import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';
import '../support/world.dart';

/// Usage: the waiting push moves on to {'b7e21d40c9b7e21d40c9b7e21d40c9b7e21d40c9'}
///
/// Its task pushed again: the gate holds the same push at another commit, and its review is of that one.
Future<void> theWaitingPushMovesOnTo(WidgetTester tester, String commit) async {
  final gate = World.backend.theGate;
  World.backend.theGate = GateState.from(
    said(contract.PendingAnswer.fromJson, <String, dynamic>{
      'mirror': gate.mirror,
      'mode': gate.mode,
      'seededFrom': '',
      'pending': <Map<String, dynamic>>[
        for (final push in gate.pending)
          <String, dynamic>{
            'name': push.name,
            'commit': commit,
            'subject': push.subject,
            'waiting': push.waiting,
            'at': push.at,
            'fetch': push.fetch,
          },
      ],
    }),
  );
}
