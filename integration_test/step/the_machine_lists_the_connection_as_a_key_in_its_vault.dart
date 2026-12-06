import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/e2e.dart';
import '../support/remote.dart';

/// Usage: the machine lists the connection {'ssh://e2e-vault.invalid/'} as a key in its vault
Future<void> theMachineListsTheConnectionAsAKeyInItsVault(WidgetTester tester, String match) async {
  final client = await PoreloClient.connect(Backend(socketPath: Machine.endpointFor(E2e.name), label: E2e.name));
  // The interface runs the machine's own command to store it; it lands a moment after the record.
  CredentialRecord? connection;
  final until = DateTime.now().add(const Duration(seconds: 30));
  while (DateTime.now().isBefore(until)) {
    final store = await client.credentials();
    connection = recordFor(store.records, match, 'ssh-key');
    if (connection != null && connection.present) break;
    await pumpFor(tester, const Duration(seconds: 1));
  }
  expect(connection, isNotNull, reason: 'the machine lists no credential for $match');
  expect(connection!.kind, 'ssh-key');
  expect(connection.source, 'VAULT');
  expect(connection.protected, isTrue, reason: 'in the vault it is where the machine can shut it');
  expect(connection.present, isTrue, reason: 'the machine read the file into its vault');
  // A vault entry is named by its record's id.
  final id = connection.id;
  final entry = 'credential/$id';
  theVaultEntry = entry;
  removeAfterwards(
    // The record first: porelo refuses to remove the secret of a record that still exists.
    remove:
        'porelo credentials forget $id </dev/null >/dev/null 2>&1 || true; '
        'porelo vault remove $entry </dev/null >/dev/null 2>&1 || true',
    leftOver: listingTheCredentials,
    names: <String>[id, entry],
    read: namesListedAsJson,
  );
  // The listings name the record now, so the left-over check above finds it while it is there; its secret is listed
  // in its place, and under its own name only once the record is gone.
  final listed = await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"; $listingTheCredentials');
  expect(namesListedAsJson(listed), contains(id), reason: listed);
}
