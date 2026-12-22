import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';

import 'world.dart';

/// Lists a running no-agent task [task] of `checkout` on the waiting push at [commit], as the machine does once a
/// trial's container stands; its container is `porelo-<task>`.
void listTheTrialTask(String task, String commit) {
  World.backend.publish(<Task>[
    ...World.backend.tasksNow,
    Task.from(
      said(contract.Task.fromJson, <String, dynamic>{
        'name': 'porelo-$task',
        'task': task,
        'project': 'checkout',
        'securityClass': 'guarded',
        'state': 'Up 1 second',
        'running': true,
        'helpers': 2,
        'agent': '',
        'mode': 'SHELL',
        'noAgent': true,
        'place': <String, dynamic>{
          'gatePush': <String, dynamic>{'name': 'migrate', 'commit': commit},
        },
      }),
    ),
  ]);
}
