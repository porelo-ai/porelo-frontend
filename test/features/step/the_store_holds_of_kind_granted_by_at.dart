import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/vault.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';
import '../support/world.dart';

/// Usage: the store holds {'jira'} of kind {'oauth-device'} granted by {'alice'} at {'2026-09-30T05:40:00Z'}
Future<void> theStoreHoldsOfKindGrantedByAt(WidgetTester tester, String name, String kind, String by, String at) async {
  World.backend.theStoreIs = VaultState.from(
    said(contract.CredentialsAnswer.fromJson, <String, dynamic>{
      'vault': '/home/somebody/.local/share/porelo/vault.bin',
      'exists': true,
      'credentials': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': name,
          'type': kind,
          'characters': 0,
          'grant': <String, dynamic>{'grantedBy': by, 'grantedAt': at},
        },
      ],
      'readable': true,
    }),
  );
}
