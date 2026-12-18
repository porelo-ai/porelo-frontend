import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: both approvals sent the commit {'9a3c1f2'} onto {'porelo/migrate'}
Future<void> bothApprovalsSentTheCommitOnto(WidgetTester tester, String commit, String branch) async {
  final sent = (branch: branch, commit: commit);
  expect(World.backend.approvalsAsked, [sent, sent]);
}
