@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/credential_carry.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

/// Carries the API key a **real** `porelod` keeps for a provider to a second one, as the dialog does: what the stand-in
/// cannot say is whether the daemon names the key the way the window reads it, and seals it when asked so.
///
/// It needs two daemons, this computer's (`PORELO_CARRY_HERE`) and the host's (`PORELO_CARRY_HOST`), both with an open
/// vault of the test's own. `PORELO_CARRY_KEY` names the provider whose API key the first keeps as a record,
/// `PORELO_CARRY_BOTH` one with an API key and a subscription sign-in beside it, `PORELO_CARRY_SIGN_IN` one with a
/// subscription sign-in alone. The host holds none of them.
void main() {
  final environment = Platform.environment;
  String named(String variable) => environment[variable] ?? '';
  final (hereAt, hostAt) = (named('PORELO_CARRY_HERE'), named('PORELO_CARRY_HOST'));
  final there = <String>[
    hereAt,
    hostAt,
  ].every((each) => each.isNotEmpty && FileSystemEntity.typeSync(each) != FileSystemEntityType.notFound);

  group('carrying a key between two running daemons', () {
    late PoreloBackend here;
    late PoreloBackend host;

    setUpAll(() async {
      here = PoreloBackend(Backend(socketPath: hereAt, label: 'this computer'));
      host = PoreloBackend(Backend(socketPath: hostAt, label: 'the host'));
      await here.open();
      await host.open();
    });

    Future<CarryOffers> offers(String provider) async => offersFor(
      (await host.providers()).providers.singleWhere((each) => each.name == provider),
      hostName: 'the host',
      vault: await here.credentials(),
      agents: (await here.agentsOn()).agents,
      held: await here.importableCredentials(),
      hostAgents: (await host.agentsOn()).agents,
    );

    Future<List<String>> held(String provider) async => <String>[
      for (final each in (await host.credentials()).records)
        if (each.instance.adapter == provider) each.kind,
    ];

    for (final variable in const ['PORELO_CARRY_KEY', 'PORELO_CARRY_BOTH']) {
      test('the key of $variable is offered, arrives, and is kept until a replace is asked for', () async {
        final provider = named(variable);
        final offered = (await offers(provider)).sources.whereType<VaultEntrySource>().toList();
        final key = offered.singleWhere((each) => each.type == 'api-key');
        expect(key.whyNot, isNull);
        expect(offered, hasLength(variable == 'PORELO_CARRY_BOTH' ? 2 : 1));
        expect(await held(provider), isEmpty);
        final first = await carry(here: here, host: host, source: key, provider: provider);
        expect((first.stored, first.exists), (true, false), reason: first.words);
        expect(await held(provider), <String>['api-key']);
        final again = await carry(here: here, host: host, source: key, provider: provider);
        expect((again.stored, again.exists), (false, true), reason: again.words);
        final replaced = await carry(here: here, host: host, source: key, provider: provider, replace: true);
        expect(replaced.stored, isTrue, reason: replaced.words);
        expect(await held(provider), <String>['api-key']);
      });
    }

    test('a subscription sign-in alone is listed as staying here, and does not go when asked for', () async {
      final provider = named('PORELO_CARRY_SIGN_IN');
      final only = (await offers(provider)).sources.whereType<VaultEntrySource>().single;
      expect(only.whyNot, contains('stays on this computer'));
      final outcome = await carry(here: here, host: host, source: only, provider: provider);
      expect((outcome.stored, outcome.signInInstead), (false, true), reason: outcome.words);
      expect(await held(provider), isEmpty);
    });
  }, skip: there ? false : 'needs two daemons: PORELO_CARRY_HERE and PORELO_CARRY_HOST');
}
