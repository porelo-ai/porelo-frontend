import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';
import '../support/world.dart';

/// Usage: the waiting push is the rescue of {'migrate'}
///
/// As the machine names a rescue: `<task>-rescued`, fetched from `refs/porelo/rescued/<task>`.
Future<void> theWaitingPushIsTheRescueOf(WidgetTester tester, String task) async {
  final head = World.backend.theGate.pending.first;
  World.backend.theGate = GateState.from(
    said(contract.PendingAnswer.fromJson, <String, dynamic>{
      'mirror': World.backend.theGate.mirror,
      'mode': World.backend.theGate.mode,
      'seededFrom': World.backend.theGate.seededFrom,
      'pending': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': '$task-rescued',
          'commit': head.commit,
          'subject': head.subject,
          'waiting': head.waiting,
          'at': head.at,
          'fetch':
              'git fetch ssh://porelo@build-01/srv/checkout/.porelo/mirror '
              'refs/porelo/rescued/$task:refs/remotes/porelo/$task-rescued',
        },
      ],
    }),
  );
}
