import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/vault.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';
import '../support/world.dart';
import '../support/machine_tools.dart';

/// Usage: the store is shut
Future<void> theStoreIsShut(WidgetTester tester) async {
  // Shut and empty answer the same way about names, and must never be shown the same way.
  World.backend.theStoreIs = VaultState.from(
    said(contract.CredentialsAnswer.fromJson, const <String, dynamic>{
      'vault': '/home/somebody/.local/share/porelo/vault.bin',
      'exists': true,
      'credentials': <Map<String, dynamic>>[],
      'readable': false,
    }),
  );
  // Shut after the title already asked, the way a person shuts it at the machine.
  final vault = await vaultOfCurrentMachine(tester);
  await vault.look(World.backend);
  await World.settle(tester);
}
