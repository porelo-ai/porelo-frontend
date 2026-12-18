import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the machine says nothing of the repositories of {'work'} but that its repository holds {3}
Future<void> theMachineSaysNothingOfTheRepositoriesOfButThatItsRepositoryHolds(
  WidgetTester tester,
  String work,
  num count,
) async {
  World.backend
    ..sayOfTask(work, const <String, dynamic>{'sources': null})
    ..theProjectsItHas = <Project>[
      for (final project in World.backend.theProjectsItHas)
        if (project.name == 'checkout')
          Project.from(<String, dynamic>{
            'name': project.name,
            'securityClass': project.securityClass,
            'file': project.file,
            'repositories': <dynamic>[
              <String, dynamic>{
                'name': 'checkout',
                'own': true,
                'subtrees': <dynamic>[
                  for (var n = 1; n <= count; n++)
                    <String, dynamic>{'directory': 'part-$n', 'split': '0123456789ab', 'squashed': true},
                ],
              },
            ],
          })
        else
          project,
    ];
  await tester.tap(find.byKey(const Key('refresh-all')));
  await World.settle(tester);
}
