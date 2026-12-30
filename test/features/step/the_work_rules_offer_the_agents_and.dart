import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';
import '../support/world.dart';

/// Usage: the work rules offer the agents {'an-agent'} and {'other-agent'}
Future<void> theWorkRulesOfferTheAgentsAnd(WidgetTester tester, String one, String other) async {
  final board = World.planning.board('checkout');
  planningMaps(board, 'work').first['models'] = <String, dynamic>{one: 'ruled-model', other: 'ruled-model'};
  await pushPlanning(tester, board);
}
