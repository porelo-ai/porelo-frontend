import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the machine finds the repository {'api'} as {'PUSH_REFUSED'}
Future<void> theMachineFindsTheRepositoryAs(WidgetTester tester, String directory, String outcome) async {
  World.backend.sourceOutcomes[directory] = SourceOutcome(outcome);
}
