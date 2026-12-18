import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the forge {'bitbucket.org'} does not list its repositories because {'no-credential'}
Future<void> theForgeDoesNotListItsRepositoriesBecause(WidgetTester tester, String instance, String reason) async {
  World.backend.sources.refusing = [ForgeRefusal(instance: instance, reason: reason, detail: '')];
}
