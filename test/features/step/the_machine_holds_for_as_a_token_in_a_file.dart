import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/credentials.dart';
import '../support/world.dart';

/// Usage: the machine holds {'token-gitlab'} for {'https://gitlab.example/acme/'} as a token in a file
Future<void> theMachineHoldsForAsATokenInAFile(WidgetTester tester, String id, String match) async {
  World.backend.theRecords = <CredentialRecord>[
    ...World.backend.theRecords,
    CredentialRecord(
      id: id,
      instance: instanceOfMatch(match),
      holder: CredentialHolder.person,
      kind: 'token',
      source: 'FILE',
      location: '/home/agent/.gitlab-token',
      present: true,
    ),
  ];
}
