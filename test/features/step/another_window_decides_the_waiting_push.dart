import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: another window decides the waiting push
Future<void> anotherWindowDecidesTheWaitingPush(WidgetTester tester) async {
  World.backend
    ..theGate = GateState.from(const <String, dynamic>{'mode': 'gatekeeping', 'pending': <Object>[]})
    ..decidedElsewhere = true;
}
