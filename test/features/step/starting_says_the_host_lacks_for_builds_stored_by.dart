import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/missing_credentials.dart';

import '../support/world.dart';

/// What a host lacks for builds at the forgejo instance at [address], stored by [command]: the need as the host names it.
MissingCredential buildsLackedAt(String address, [String command = '']) => MissingCredential(
  purpose: 'builds',
  need: CredentialNeed(
    instance: CredentialInstance(adapter: 'forgejo', address: address),
    service: 'build',
    function: 'read-status',
  ),
  storeCommand: command.isEmpty ? const <String>[] : command.split(' '),
  afterStore: 'ask-again',
);

/// Usage: starting says the host lacks {'https://ci.example.org/'} for builds, stored by {'porelo host forge-token'}
///
/// As a host answers it: ready, with the person's credential for the builds at that instance missing beside the agent.
Future<void> startingSaysTheHostLacksForBuildsStoredBy(WidgetTester tester, String address, String command) async {
  World.backend.nextReadiness = Readiness(
    ready: true,
    outcome: StartOutcome.ready,
    agent: 'an-agent',
    provider: 'a-provider',
    credential: 'a-provider',
    detail: '',
    missing: <MissingCredential>[buildsLackedAt(address, command)],
  );
}

/// The key of the box that stores what [buildsLackedAt] names: what it is for, and its need.
String storeMissingKey(String address) {
  final (purpose, need) = buildsLackedAt(address).identity;
  return 'store-missing $purpose $need';
}
