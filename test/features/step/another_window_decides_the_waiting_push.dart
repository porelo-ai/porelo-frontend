import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';
import '../support/world.dart';

/// Usage: another window decides the waiting push
Future<void> anotherWindowDecidesTheWaitingPush(WidgetTester tester) async {
  World.backend
    ..theGate = GateState.from(
      said(contract.PendingAnswer.fromJson, const <String, dynamic>{'mode': 'gatekeeping', 'pending': <Object>[]}),
    )
    ..decidedElsewhere = true;
}
