import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/credential_instances.dart';

const _forge = CredentialInstance(adapter: 'forgejo', address: 'https://forge.example.org/');

AdapterInfo _forgejo({List<String> functions = const ['read', 'sign-in'], String signIn = '', String refused = ''}) =>
    AdapterInfo(
      adapter: 'forgejo',
      refused: refused,
      services: <AdapterService>[
        AdapterService(
          name: 'review',
          contract: 'Review',
          version: 2,
          functions: functions,
          credentialKinds: ['token'],
        ),
      ],
      instances: <AdapterInstance>[
        AdapterInstance(service: 'review', address: 'https://forge.example.org/', signIn: signIn),
        const AdapterInstance(service: 'review', address: 'https://other.example.org/', signIn: 'READY'),
      ],
    );

CredentialRecord _record(String id, {String kind = 'token', String holder = 'PERSON', String login = 'ada'}) =>
    CredentialRecord(
      id: id,
      instance: _forge,
      holder: CredentialHolder(kind: holder),
      account: CredentialAccount(login: login),
      kind: kind,
      source: 'VAULT',
    );

void main() {
  group('how a sign-in stands', () {
    // Harm: a sign-in is offered where the forge has no client for Porelo, and can only fail in the browser.
    test('the instance its readiness names decides, another instance never does', () {
      expect(signInReadiness([_forgejo(signIn: 'READY')], _forge), SignInReadiness.ready);
      expect(signInReadiness([_forgejo(signIn: 'NO_CLIENT_ID')], _forge), SignInReadiness.noClientId);
      expect(signInReadiness([_forgejo()], _forge), SignInReadiness.unknown);
    });

    // Harm: an adapter without a sign-in, or one the machine refused, is offered one.
    test('an adapter that serves none, a refused one, or none at all serves no sign-in', () {
      expect(
        signInReadiness([
          _forgejo(functions: ['read'], signIn: 'READY'),
        ], _forge),
        SignInReadiness.notServed,
      );
      expect(
        signInReadiness([_forgejo(signIn: 'READY', refused: 'describe failed')], _forge),
        SignInReadiness.notServed,
      );
      expect(signInReadiness(const [], _forge), SignInReadiness.notServed);
    });
  });

  // Harm: the sign-in runs at another forge than the instance the machine named.
  test('the sign-in command names the instance, and the id only where one was given', () {
    expect(forgeSignInCommand(_forge), [
      'porelo',
      'credentials',
      'sign-in',
      '--instance=forgejo@https://forge.example.org/',
    ]);
    expect(forgeSignInCommand(_forge, id: 'ada-forge').last, '--id=ada-forge');
    expect(forgeSignInCommand(_forge, id: ''), hasLength(4));
  });

  group('what a sign-in left', () {
    // Harm: an older credential is reported as the one the sign-in just stored.
    test('the record the sign-in made is named, not one that was there before', () {
      final records = [_record('old-token', login: 'bob'), _record('new-token')];
      expect(signedInWords(records, _forge, before: {'old-token'}), allOf(contains('new-token'), contains('ada')));
    });

    // Harm: a key or another holder's token is taken for the person's signed-in credential.
    test('an ssh key or a host credential is not what a sign-in stores', () {
      final records = [_record('key', kind: 'ssh-key'), _record('host', holder: 'HOST')];
      expect(signedInWords(records, _forge, before: const {}), isNull);
    });

    // Harm: a sign-in that made nothing is reported as having stored a credential the person already had.
    test('a credential that was there before is never named, nor one of several new ones', () {
      expect(signedInWords([_record('old-token')], _forge, before: {'old-token'}), isNull);
      expect(signedInWords([_record('a-token'), _record('b-token')], _forge, before: const {}), isNull);
    });

    // Harm: with the id the sign-in was given, another new record of the instance is named in its place.
    test('the id the sign-in was given names its record, and only that one', () {
      final records = [_record('given'), _record('other')];
      expect(signedInWords(records, _forge, before: const {}, id: 'given'), contains('given'));
      expect(signedInWords(records, _forge, before: const {}, id: 'missing'), isNull);
    });
  });
}
