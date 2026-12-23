import 'package:flutter_test/flutter_test.dart';

import '../../support/forge_accounts.dart';
import '../support/world.dart';

/// Usage: the machine's accounts reach {'acme/api'} and {'acme/web'}
Future<void> theMachinesAccountsReachAnd(WidgetTester tester, String one, String other) async {
  World.backend
    ..theRecords = [accountAt('https://github.com/', forgeName: 'GitHub')]
    ..sources.reached = [reachedAt('github.com', one), reachedAt('github.com', other)];
}
