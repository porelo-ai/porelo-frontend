import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/credentials.dart';
import '../support/world.dart';

/// Usage: the machine holds {'key-github'} for {'ssh://github.com'} as a key in the vault
Future<void> theMachineHoldsForAsAKeyInTheVault(WidgetTester tester, String id, String match) async {
  World.backend.theRecords = <CredentialRecord>[
    ...World.backend.theRecords,
    CredentialRecord(
      id: id,
      instance: instanceOfMatch(match),
      holder: CredentialHolder.person,
      kind: 'ssh-key',
      source: 'VAULT',
      protected: true,
    ),
  ];
}
