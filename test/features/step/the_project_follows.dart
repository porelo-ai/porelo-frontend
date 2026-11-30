import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the project {'checkout'} follows {'git@github.com:acme/checkout.git'}
Future<void> theProjectFollows(WidgetTester tester, String name, String upstream) async {
  // As the machine lists a project of one repository: that repository, its own, with the address it follows.
  World.backend.theProjectsItHas = <Project>[
    for (final project in World.backend.theProjectsItHas)
      project.name == name
          ? Project(
              name: project.name,
              securityClass: project.securityClass,
              file: project.file,
              mirror: project.mirror,
              pending: project.pending,
              tasks: project.tasks,
              running: project.running,
              prepared: project.prepared,
              preparedState: project.preparedState,
              repositories: <String>[name],
              repositoryStates: <Repository>[
                Repository(name: name, own: true, upstream: upstream, behindReason: 'NEVER_CHECKED'),
              ],
            )
          : project,
  ];
  await World.machines.fleet.refresh(quietly: true);
  await World.settle(tester);
}
