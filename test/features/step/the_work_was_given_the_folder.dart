import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';
import '../support/world.dart';

/// Usage: the work {'porelo-checkout-shell'} was given the folder {'/home/me/exchange'}
Future<void> theWorkWasGivenTheFolder(WidgetTester tester, String work, String folder) async {
  World.backend.publish(<Task>[
    for (final task in World.backend.tasksNow)
      task.name == work
          ? Task.from(
              said(contract.Task.fromJson, <String, dynamic>{
                ...wire(task),
                'hostDirectory': {'path': folder},
              }),
            )
          : task,
  ]);
  await World.settle(tester);
}
