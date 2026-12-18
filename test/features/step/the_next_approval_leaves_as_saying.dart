import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the next approval leaves {'apps/web'} as {'refused'} saying {'no write access'}
Future<void> theNextApprovalLeavesAsSaying(WidgetTester tester, String directory, String state, String detail) async {
  World.backend.releasesNext[directory] = (state: state, detail: detail);
}
