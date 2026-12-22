import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';
import '../support/world.dart';

/// Usage: removing will refuse because the work still runs
Future<void> removingWillRefuseBecauseTheWorkStillRuns(WidgetTester tester) async {
  World.backend.nextRemove = Removed.from(
    said(contract.RemoveAnswer.fromJson, const <String, dynamic>{
      'outcome': 'STILL_RUNNING',
      'work': '',
      'rescuedRef': '',
      'removed': false,
      'discarded': 0,
    }),
  );
}
