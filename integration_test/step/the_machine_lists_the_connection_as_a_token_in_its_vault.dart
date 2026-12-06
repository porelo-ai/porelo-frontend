import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/e2e.dart';
import '../support/remote.dart';

/// Usage: the machine lists the connection {'https://e2e-typed.invalid/'} as a token in its vault
Future<void> theMachineListsTheConnectionAsATokenInItsVault(WidgetTester tester, String match) async {
  final client = await PoreloClient.connect(Backend(socketPath: Machine.endpointFor(E2e.name), label: E2e.name));
  CredentialRecord? connection;
  final until = DateTime.now().add(const Duration(seconds: 30));
  while (DateTime.now().isBefore(until)) {
    final store = await client.credentials();
    connection = recordFor(store.records, match, 'token');
    if (connection != null && connection.present) break;
    await pumpFor(tester, const Duration(seconds: 1));
  }
  expect(connection, isNotNull, reason: 'the machine lists no credential for $match');
  expect(connection!.kind, 'token');
  expect(connection.source, 'VAULT');
  expect(connection.present, isTrue, reason: 'what was typed in the terminal did not reach the vault');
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
