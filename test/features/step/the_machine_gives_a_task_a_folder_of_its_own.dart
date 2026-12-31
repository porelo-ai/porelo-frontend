import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../../support/capabilities.dart';
import '../../support/said.dart';
import '../support/world.dart';

/// Such a machine says of every task which folder it has, or that it has none.
///
/// Usage: the machine gives a task a folder of its own
Future<void> theMachineGivesATaskAFolderOfItsOwn(WidgetTester tester) async {
  World.backend
    ..offersOnly({...offersEverything.functions, StartWork.hostFolderFunction})
    ..publish(<Task>[
      for (final task in World.backend.tasksNow)
        Task.from(
          said(contract.Task.fromJson, <String, dynamic>{
            ...wire(task),
            'hostDirectory': {'path': task.hostFolder ?? ''},
          }),
        ),
    ]);
  await World.fleet.connect();
  await World.settle(tester);
}
