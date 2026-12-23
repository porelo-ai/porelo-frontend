import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/core_credentials.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/host_token_sources.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/token_hand_on.dart';
import 'package:porelo_frontend/src/app/vault.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../features/support/world.dart' show FakeBackend, FakeForge;
import '../features/support/credentials.dart' show checkingAmong;

const _host = 'forge.example.org';
const _id = 'ada-forge-example-org';
const _repository = 'https://$_host/acme/access.git';
const _read = ['open', 'credentials', 'node', 'keyslots'];
const _instance = CredentialInstance(adapter: 'github', address: 'https://$_host/');
const _vaultToken = CredentialRecord(
  id: _id,
  instance: _instance,
  holder: CredentialHolder.person,
  kind: 'token',
  source: 'VAULT',
  protected: true,
  present: true,
);
const _missing = CredentialRecord(
  id: 'forge-token',
  instance: _instance,
  holder: CredentialHolder.person,
  kind: 'token',
  source: 'ENVIRONMENT',
  location: 'FORGE_TOKEN',
);

void main() {
  late _ForgeFlow flow;
  setUp(() => flow = _ForgeFlow());
  tearDown(() => flow.forges.dispose());

  // Harm: an untrusted origin sends a token to another forge or reaches the vault before validation.
  for (final origin in [
    'http://$_host',
    'HTTPS://$_host',
    _host,
    'https://$_host/acme',
    'https://user@$_host',
    'https://$_host:8443',
    'https://$_host:443',
    'https://$_host:',
    'https://$_host/?a=b',
    'https://$_host/#x',
    'https://$_host.',
    'https://',
  ]) {
    test('a malformed planning origin is refused before any access: $origin', () async {
      await expectLater(flow.run(planning: true, address: origin), throwsA(isA<OrganizationRefused>()));
      expect(flow.calls, isEmpty);
      expect(flow.backend.declared, isEmpty);
    });
  }

  // Harm: a malformed repository touches a credential or reveals an embedded password.
  for (final address in [
    'https://$_host',
    'https://$_host/acme',
    'ssh://git@$_host',
    'https://user:private-word@$_host/acme/access.git',
  ]) {
    test('a malformed repository is refused before access: ${address.contains('@') ? 'login' : address}', () async {
      await expectLater(
        flow.run(address: address),
        throwsA(
          isA<OrganizationRefused>().having((e) => e.words, 'no embedded password', isNot(contains('private-word'))),
        ),
      );
      expect(flow.calls, isEmpty);
    });
  }

  // Harm: a planner rewrites a credential whose source the person chose.
  test('planning refuses another source without asking or declaring', () async {
    flow.backend.theRecords = [_missing];
    await expectLater(
      flow.run(planning: true),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'source', contains('FORGE_TOKEN'))),
    );
    expect(flow.calls, [..._read, 'check']);
    expect(flow.backend.declared, isEmpty);
  });

  // Harm: a token already present is overwritten, including one lent from a different source.
  test('a present token of the person needs no token read or change', () async {
    flow.backend.theRecords = [
      const CredentialRecord(
        id: 'elsewhere',
        instance: _instance,
        kind: 'token',
        source: 'FILE',
        location: '/home/person/token',
        present: true,
      ),
    ];
    await flow.run();
    expect(flow.calls, [..._read, 'check']);
    expect(flow.backend.declared, isEmpty);
  });

  // Harm: a token the person stored under an id of their own is stored again under ours, and the two collide.
  test('a machine that answers READY for the need is handed nothing, whatever the id', () async {
    flow.backend.theRecords = [
      const CredentialRecord(
        id: 'my-own-choice',
        instance: _instance,
        kind: 'token',
        source: 'VAULT',
        protected: true,
        present: true,
      ),
    ];
    await flow.run();
    expect(flow.calls, [..._read, 'check']);
    expect(flow.puts, isEmpty);
    expect(flow.backend.needs.single.kind, 'token');
    expect(flow.backend.needs.single.service, 'git');
    expect(flow.backend.needs.single.holder.kind, 'PERSON');
  });

  // Harm: a token already held in the vault is overwritten with an older kept token.
  test('a vault token already present is left alone', () async {
    flow.backend.holdToken();
    await flow.run(planning: true);
    expect(flow.calls, [..._read, 'check']);
  });

  // Harm: a claim that a token was put in the vault is accepted without observing it.
  test('a missing token is handed on through Core and the machine is asked again', () async {
    await flow.run(planning: true, address: 'https://Forge.Example.org/');
    expect(flow.calls, [..._read, 'check', 'token', 'token', 'put', 'check']);
    expect(flow.backend.needs, hasLength(2), reason: 'the same need is asked once more after the put');
    expect(flow.puts.single, [
      'credentials',
      'declare',
      '--id=$_id',
      '--instance=github@https://$_host/',
      '--holder=PERSON',
      '--account=ada',
      '--kind=token',
      '--json',
    ]);
  });

  // Harm: the token is handed on for an instance of the window's own guess, where the machine named another.
  test(
    'NO_CREDENTIAL hands the kept token on with the instance the check named and the login the forge says',
    () async {
      const named = CredentialInstance(adapter: 'gitea', address: 'https://$_host/');
      flow.backend.fitting = ['gitea'];
      flow.backend.nextCheck = const CredentialChecked(outcome: 'NO_CREDENTIAL', instance: named);
      await flow.run();
      expect(flow.calls, [..._read, 'check', 'token', 'token', 'put', 'check']);
      expect(flow.puts.single, contains('--instance=gitea@https://$_host/'));
      expect(flow.puts.single, contains('--account=ada'));
      expect(flow.backend.needs.first.address, _repository, reason: 'the machine maps it');
    },
  );

  // Harm: the token kept for https://host/ is sent to another service the machine names: another port or host.
  for (final named in [
    const CredentialInstance(adapter: 'gitea', address: 'https://$_host:8443/'),
    const CredentialInstance(adapter: 'github', address: 'https://elsewhere.example.org/'),
    const CredentialInstance(adapter: 'github', address: 'http://$_host/'),
    const CredentialInstance(adapter: 'github', address: 'https://$_host/', path: 'acme/'),
  ]) {
    test('an instance at ${named.where} is not the kept token\'s forge, and gets nothing', () async {
      flow.backend.nextCheck = CredentialChecked(outcome: 'NO_CREDENTIAL', instance: named);
      await expectLater(
        flow.run(),
        throwsA(isA<OrganizationRefused>().having((e) => e.words, 'words', contains('No token was sent'))),
      );
      expect(flow.puts, isEmpty);
      expect(flow.calls.where((each) => each == 'token'), hasLength(1), reason: 'only whether one is kept');
    });
  }

  // Harm: a held record whose value is missing gets a second record beside it, and the two collide.
  test('a held record of the person whose value is missing is stored again under its own id', () async {
    flow.backend.theRecords = [
      const CredentialRecord(
        id: 'my-forge-token',
        instance: _instance,
        holder: CredentialHolder.person,
        kind: 'token',
        source: 'VAULT',
        protected: true,
      ),
    ];
    flow.confirmPut = false;
    flow.backend.nextCheck = CredentialChecked(
      outcome: 'MISSING_VALUE',
      instance: _instance,
      record: flow.backend.theRecords.single,
    );
    await expectLater(flow.run(), throwsA(isA<OrganizationRefused>()));
    expect(flow.puts.single, contains('--id=my-forge-token'));
  });

  // Harm: two credentials that answer equally are resolved by a guess, and the token goes to the wrong account.
  test('two credentials that answer equally are refused naming both, and nothing is handed on', () async {
    flow.backend.nextCheck = const CredentialChecked(
      outcome: 'COLLIDES',
      instance: _instance,
      collidesWith: ['token-a', 'token-b'],
    );
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>().having((e) => e.words, 'both ids', allOf(contains('token-a'), contains('token-b'))),
      ),
    );
    expect(flow.calls, [..._read, 'check']);
    expect(flow.puts, isEmpty);
  });

  // Harm: an instance the machine could not name is guessed from the host, and the token goes to a stranger.
  for (final outcome in ['INSTANCE_UNKNOWN', 'INSTANCE_AMBIGUOUS']) {
    test('$outcome is refused in the machine words and nothing is handed on', () async {
      flow.backend.nextCheck = CredentialChecked(outcome: outcome, detail: 'no adapter says it is theirs');
      await expectLater(
        flow.run(),
        throwsA(isA<OrganizationRefused>().having((e) => e.words, 'words', contains('no adapter says it is theirs'))),
      );
      expect(flow.calls, [..._read, 'check']);
      expect(flow.puts, isEmpty);
    });
  }

  // Harm: the token of a forge two adapters fit ends as ambiguous though the person chose, or is stored for the other.
  for (final (address, origin) in [
    (_repository, 'https://$_host/'),
    ('git@$_host:acme/access.git', 'https://$_host/'),
    ('ssh://git@$_host:2222/acme/access.git', 'https://$_host/'),
  ]) {
    test('a chosen adapter is checked and declared at, for $address', () async {
      flow.backend.fitting = ['forgejo', 'github'];
      await flow.run(address: address, forgeAdapter: 'forgejo');
      final chosen = CredentialInstance(adapter: 'forgejo', address: origin);
      expect(flow.backend.needs.map((need) => need.instance), [chosen, chosen]);
      expect(flow.backend.needs.map((need) => need.address), ['', '']);
      expect(flow.puts.single, contains('--instance=forgejo@$origin'));
    });
  }

  // Harm: a forge on a port of its own is asked about as the one without it, and gets that one's token.
  test('a chosen adapter keeps the port of an https address, and the kept token is not sent there', () async {
    await expectLater(
      flow.run(address: 'https://$_host:8443/acme/access.git', forgeAdapter: 'forgejo'),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'words', contains('No token was sent'))),
    );
    expect(
      flow.backend.needs.single.instance,
      const CredentialInstance(adapter: 'forgejo', address: 'https://$_host:8443/'),
    );
    expect(flow.puts, isEmpty);
  });

  // Harm: an ssh key of the person, which also serves git, is taken for the token a forge's API needs.
  test('an ssh key is no token: the need asks for a token and the key is left as it is', () async {
    flow.backend.theRecords = [
      const CredentialRecord(
        id: 'key-forge',
        instance: _instance,
        kind: 'ssh-key',
        source: 'VAULT',
        protected: true,
        present: true,
      ),
    ];
    await flow.run();
    expect(flow.backend.needs.first.kind, 'token');
    expect(flow.calls, [..._read, 'check', 'token', 'token', 'put', 'check']);
    expect(flow.backend.theRecords.map((each) => each.id), containsAll(['key-forge', _id]));
  });

  // Harm: the secret store is read before the person opens the vault.
  for (final exists in [true, false]) {
    test('canceling an ${exists ? 'unreadable' : 'absent'} vault touches no token', () async {
      flow.backend.theStoreIs = VaultState(vault: '/vault', exists: exists, readable: false, credentials: []);
      flow.opened = false;
      await expectLater(
        flow.run(),
        throwsA(isA<OrganizationRefused>().having((e) => e.words, 'opening needed', contains('vault must be open'))),
      );
      expect(flow.calls, [..._read, 'unlock']);
    });
  }
  test('opening the vault precedes reading and copying the token', () async {
    // Harm: a shut vault is treated as empty and a secret is sent too soon.
    flow.backend.theStoreIs = const VaultState(vault: '/vault', exists: true, readable: false, credentials: []);
    await flow.run();
    expect(flow.calls, [..._read, 'unlock', 'check', 'token', 'token', 'put', 'check']);
  });
  test('an unreadable vault answer is refused without asking for a token', () async {
    // Harm: an unreachable vault is treated as an empty one.
    flow.backend.readFailure = const Disconnected('gone');
    await expectLater(
      flow.run(),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'unknown', contains('cannot say'))),
    );
    expect(flow.calls, _read);
  });
  for (final accepted in [false, true]) {
    test(
      'a token question ${accepted ? 'accepted' : 'declined'} ${accepted ? 'continues' : 'stops'} the hand-on',
      () async {
        // Harm: a missing token is handed on without asking, or cancellation is ignored.
        flow.tokens.held = false;
        flow.accepted = accepted;
        final running = flow.run();
        if (accepted) {
          await running;
        } else {
          await expectLater(
            running,
            throwsA(isA<OrganizationRefused>().having((e) => e.words, 'not given', 'No forge token was handed over.')),
          );
        }
        expect(flow.calls, [
          ..._read,
          'check',
          'token',
          'ask',
          if (accepted) ...['token', 'put', 'check'],
        ]);
      },
    );
  }
  test('an unconfirmed put refuses rather than reporting success', () async {
    // Harm: a half-done hand-on is reported as complete.
    flow.confirmPut = false;
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>()
            .having((e) => e.words, 'unconfirmed', contains('did not confirm'))
            .having((e) => e.answered, 'not confirmed', false),
      ),
    );
    expect(flow.calls, [..._read, 'check', 'token', 'token', 'put', 'check']);
  });
  test('an unconfirmed Core call stops without reading the vault again', () async {
    // Harm: a refused put goes on and is accepted as a completed hand-on.
    flow.putFailure = const WorkspaceRefused('Core refused the token.');
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>().having(
          (e) => e.words,
          'Core words',
          'Porelo could not be asked. Its result is unconfirmed.',
        ),
      ),
    );
    expect(flow.calls, [..._read, 'check', 'token', 'token', 'put']);
  });
  test('an exception fails closed before another step runs', () async {
    // Harm: an unavailable machine or token store is reported as a successful hand-on.
    flow.backend.openFailure = Exception('not reached');
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>()
            .having((e) => e.words, 'not confirmed', 'The forge token handoff could not be confirmed.')
            .having((e) => e.answered, 'not answered', false),
      ),
    );
    expect(flow.calls, ['open']);
  });

  // Harm: an exception in a question or a token read falls through to the transfer.
  for (final stage in ['unlock', 'check', 'ask', 'token']) {
    test('an exception during $stage prevents every later step', () async {
      flow.failAt = stage;
      if (stage == 'unlock') {
        flow.backend.theStoreIs = const VaultState(vault: '/vault', exists: true, readable: false, credentials: []);
      }
      if (stage == 'ask') flow.tokens.held = false;
      await expectLater(
        flow.run(),
        throwsA(isA<OrganizationRefused>().having((e) => e.answered, 'unconfirmed', false)),
      );
      expect(flow.calls, [
        ..._read,
        if (stage == 'unlock') 'unlock' else ...['check', if (stage == 'ask') 'token', if (stage != 'check') stage],
      ]);
      expect(flow.backend.declared, isEmpty);
      expect(flow.puts, isEmpty);
    });
  }
  test('losing the vault after a put leaves the result unconfirmed', () async {
    // Harm: an unavailable verification is accepted as a completed token transfer.
    flow.failVerification = true;
    await expectLater(
      flow.run(),
      throwsA(
        isA<OrganizationRefused>()
            .having((e) => e.words, 'unconfirmed', contains('could not be confirmed'))
            .having((e) => e.answered, 'no answer', false),
      ),
    );
    expect(flow.calls, [..._read, 'check', 'token', 'token', 'put', 'check']);
  });

  // Harm: a token is handed on after the page or its machine disappeared between awaited steps.
  for (final stage in ['before', 'open', 'vault', 'unlock', 'check', 'token', 'ask']) {
    test('leaving at $stage prevents the next step', () async {
      flow.leaveAt = stage;
      if (stage == 'before') flow.here = false;
      if (stage == 'unlock') {
        flow.backend.theStoreIs = const VaultState(vault: '/vault', exists: true, readable: false, credentials: []);
      }
      if (stage == 'ask') flow.tokens.held = false;
      await expectLater(flow.run(), throwsA(isA<OrganizationRefused>()));
      final expected = switch (stage) {
        'before' => <String>[],
        'open' => ['open'],
        'vault' => _read,
        'unlock' => [..._read, 'unlock'],
        'check' => [..._read, 'check'],
        'token' => [..._read, 'check', 'token'],
        _ => [..._read, 'check', 'token', 'ask'],
      };
      expect(flow.calls, expected);
      expect(flow.backend.declared, isEmpty);
      expect(flow.puts, isEmpty);
    });
  }

  // Harm: a token handed on is said to be canceled, though it is in the vault.
  for (final stage in ['put', 'verify']) {
    test('leaving at $stage still answers what the vault holds', () async {
      flow.leaveAt = stage;
      await flow.run();
      expect(flow.calls, [..._read, 'check', 'token', 'token', 'put', 'check']);
    });
  }

  test('leaving while no token is kept says none was handed over', () async {
    flow.leaveAt = 'token';
    flow.tokens.held = false;
    await expectLater(
      flow.run(),
      throwsA(isA<OrganizationRefused>().having((e) => e.words, 'words', 'No forge token was handed over.')),
    );
    expect(flow.calls, [..._read, 'check', 'token']);
  });

  // Harm: a token stored for an account the forge never confirmed is taken as the person's without a word.
  test('an account the forge did not confirm is said, and one it confirmed is not', () async {
    flow.confirmsAccount = false;
    await flow.run();
    expect(flow.said.single, contains('did not confirm'));
  });

  test('a confirmed account needs no word', () async {
    await flow.run();
    expect(flow.puts, hasLength(1));
    expect(flow.said, isEmpty);
  });

  group('a forge sign-in in place of a kept token', () {
    List<AdapterInfo> signingIn(String? readiness, {String adapter = 'github'}) => <AdapterInfo>[
      AdapterInfo(
        adapter: adapter,
        services: const <AdapterService>[
          AdapterService(
            name: 'review',
            contract: 'Review',
            version: 2,
            functions: <String>['read', 'sign-in'],
            credentialKinds: <String>['token'],
          ),
        ],
        instances: <AdapterInstance>[
          AdapterInstance(service: 'review', address: 'https://$_host/', signIn: readiness ?? ''),
        ],
      ),
    ];

    setUp(() {
      flow.tokens.held = false;
      flow.signInEnds = true;
    });

    // Harm: a person with no kept token is made to paste one where the forge would sign them in.
    test('a ready sign-in runs in place of asking for a token, and no token passes the window', () async {
      flow.backend.theAdapters = signingIn('READY');
      await flow.run();
      expect(flow.signIns.single, ['porelo', 'credentials', 'sign-in', '--instance=github@https://$_host/']);
      expect(flow.calls, isNot(contains('ask')));
      expect(flow.puts, isEmpty);
      expect(flow.backend.needs, hasLength(2), reason: 'the sign-in is believed only once the machine answers READY');
    });

    // Harm: the person chose an adapter, and the sign-in grants its token to the other one.
    test('a sign-in runs at the chosen adapter', () async {
      flow.backend
        ..fitting = ['forgejo', 'github']
        ..theAdapters = signingIn('READY', adapter: 'forgejo');
      await flow.run(forgeAdapter: 'forgejo');
      expect(flow.signIns.single, contains('--instance=forgejo@https://$_host/'));
      expect(flow.puts, isEmpty);
    });

    // Harm: a sign-in that ended without a credential is reported as handed over.
    test('a sign-in that ends badly hands nothing over and says so', () async {
      flow.backend.theAdapters = signingIn('READY');
      flow.signInEnds = false;
      await expectLater(
        flow.run(),
        throwsA(isA<OrganizationRefused>().having((e) => e.words, 'words', contains('sign-in ended'))),
      );
      expect(flow.puts, isEmpty);
      expect(flow.calls, isNot(contains('ask')));
    });

    // Harm: signing in again after a granted token ended makes a second credential beside the first, which Porelo
    // refuses as answering the same need, so the person can never sign in again.
    test('a token a sign-in granted that ended is signed in again under its own id', () async {
      flow.backend.theAdapters = signingIn('READY');
      const held = CredentialRecord(
        id: 'my-forge-token',
        instance: _instance,
        holder: CredentialHolder.person,
        kind: 'token',
        source: 'VAULT',
        protected: true,
        present: true,
      );
      // The sign-in replaces the record under its id; the stand-in adds the one it makes.
      flow.backend.nextCheck = const CredentialChecked(outcome: 'CREDENTIAL_ENDED', instance: _instance, record: held);
      await flow.run();
      expect(flow.signIns.single, [
        'porelo',
        'credentials',
        'sign-in',
        '--instance=github@https://$_host/',
        '--id=my-forge-token',
      ]);
      expect(flow.puts, isEmpty);
    });

    // Harm: a renewal the forge could not make now is taken for a token that is gone, and the person is made to sign
    // in or paste a token where waiting a moment would do.
    test('a renewal that cannot be made now is said as that, and nothing is signed in or asked', () async {
      flow.backend.theAdapters = signingIn('READY');
      const held = CredentialRecord(
        id: 'my-forge-token',
        instance: _instance,
        holder: CredentialHolder.person,
        kind: 'token',
        source: 'VAULT',
        protected: true,
      );
      flow.backend.theRecords = [held];
      flow.backend.nextCheck = const CredentialChecked(
        outcome: 'CREDENTIAL_UNAVAILABLE',
        instance: _instance,
        record: held,
        detail: 'the forge did not answer',
      );
      await expectLater(
        flow.run(),
        throwsA(
          isA<OrganizationRefused>().having(
            (e) => e.words,
            'words',
            allOf(contains('my-forge-token'), contains('try again'), contains('the forge did not answer')),
          ),
        ),
      );
      expect(flow.signIns, isEmpty);
      expect(flow.calls, isNot(contains('ask')));
      expect(flow.puts, isEmpty);
    });

    // Harm: a sign-in is offered where the forge has no client for it, and can only fail.
    test('a sign-in without a client id for the instance asks for the token instead', () async {
      flow.backend.theAdapters = signingIn('NO_CLIENT_ID');
      await flow.run();
      expect(flow.askedFirst, isEmpty);
      expect(flow.calls, contains('ask'));
      expect(flow.puts, hasLength(1));
    });

    // Harm: where the machine cannot say yet, the person is given one way only and stuck when it fails.
    for (final signsIn in [true, false]) {
      test('a sign-in not named yet is asked about, and ${signsIn ? 'signing in' : 'pasting'} is done', () async {
        flow.backend.theAdapters = signingIn(null);
        flow.signsInWhenAsked = signsIn;
        await flow.run();
        expect(flow.askedFirst, [true]);
        expect(flow.signIns, hasLength(signsIn ? 1 : 0));
        expect(flow.calls.contains('ask'), !signsIn);
        expect(flow.puts, hasLength(signsIn ? 0 : 1));
      });
    }

    // Harm: a token this computer already keeps is ignored and the person sent to the browser.
    test('a kept token is handed on without a sign-in', () async {
      flow.backend.theAdapters = signingIn('READY');
      flow.tokens.held = true;
      await flow.run();
      expect(flow.signIns, isEmpty);
      expect(flow.puts, hasLength(1));
    });

    // Harm: a token kept only to read a forge's page goes to a machine's vault for git without the person giving it.
    test('a token kept only for a page is not handed on, and the sign-in runs instead', () async {
      flow.backend.theAdapters = signingIn('READY');
      flow.tokens.held = true;
      flow.forges.entries = <ForgeEntry>[
        const ForgeEntry(id: _host, kind: 'github', name: 'Work', address: _host, pageToken: true),
      ];
      await flow.run();
      expect(flow.signIns, hasLength(1));
    });

    // Harm: a forge reading its page with the token hides that another forge of the host uses it for git.
    test('a token another forge of the host uses for git is handed on, whatever a page reads with it', () async {
      flow.backend.theAdapters = signingIn('READY');
      flow.tokens.held = true;
      flow.forges.entries = <ForgeEntry>[
        const ForgeEntry(id: _host, kind: 'github', name: 'Work', address: _host, pageToken: true),
        const ForgeEntry(id: '$_host#2', kind: 'github', name: 'Bot', address: _host, authentication: 'token'),
      ];
      await flow.run();
      expect(flow.signIns, isEmpty);
      expect(flow.puts, hasLength(1));
    });

    // Harm: a Porelo older than the adapters listing is taken to serve a sign-in.
    test('a machine that cannot list its adapters asks for the token', () async {
      flow.backend.adaptersAreMissing = true;
      await flow.run();
      expect(flow.signIns, isEmpty);
      expect(flow.calls, contains('ask'));
    });
  });

  group('the host token page', () {
    late List<String> calls;
    late _HostStep step;
    setUp(() {
      calls = [];
      step = _HostStep(calls);
    });

    // Harm: an automatic hand-on unnecessarily prompts or disposes before it ends.
    for (final why in <String?>[null, 'host refused']) {
      test('the declared token answers ${why == null ? 'taken' : 'refused'} without a dialog', () async {
        step.why = why;
        final result = await TokenHandOns().giveHostToken(
          step,
          atOnce: true,
          stillHere: () => true,
          show: (_) async => calls.add('show'),
        );
        expect(result, why);
        expect(calls, ['connect', 'declarations', 'secrets', 'give', if (why == null) 'heard', 'dispose']);
      });
    }
    // Harm: a host with no declared token is reported as having received one when its page closes.
    for (final atOnce in [true, false]) {
      test('closing a page without giving a token preserves its ${atOnce ? 'automatic' : 'manual'} answer', () async {
        step.declared = false;
        final result = await TokenHandOns().giveHostToken(
          step,
          atOnce: atOnce,
          stillHere: () => true,
          show: (_) async {
            calls.add('show');
            await step.asked!;
          },
        );
        expect(result, atOnce ? 'No token was given. Give it when you are ready.' : null);
        expect(calls.where((e) => e != 'show'), ['connect', 'declarations', 'secrets', 'dispose']);
        expect(calls.where((e) => e == 'show'), ['show']);
      });
    }
    test('an absent page starts nothing and releases the step', () async {
      // Harm: opening a host step after the person left still connects or prompts.
      expect(
        await TokenHandOns().giveHostToken(step, stillHere: () => false, show: (_) async => calls.add('show')),
        isNull,
      );
      expect(calls, ['dispose']);
    });
    test('leaving while automatic source reads finish opens no page', () async {
      // Harm: a fallback dialog opens after its window disappeared.
      step.declared = false;
      var here = true;
      step.afterAsk = () => here = false;
      expect(
        await TokenHandOns().giveHostToken(
          step,
          atOnce: true,
          stillHere: () => here,
          show: (_) async => calls.add('show'),
        ),
        isNull,
      );
      expect(calls, ['connect', 'declarations', 'secrets', 'dispose']);
    });
    // Harm: automatic giving starts after the window or its machine disappeared during a source read.
    for (final stage in ['connect', 'declarations', 'secrets']) {
      test('leaving during $stage stops automatic giving before another step', () async {
        var here = true;
        step.afterStage = (done) {
          if (done == stage) here = false;
        };
        expect(
          await TokenHandOns().giveHostToken(
            step,
            atOnce: true,
            stillHere: () => here,
            show: (_) async => calls.add('show'),
          ),
          isNull,
        );
        final stages = ['connect', 'declarations', 'secrets'];
        expect(calls, [...stages.take(stages.indexOf(stage) + 1), 'dispose']);
      });
    }
    for (final why in <String?>[null, 'host refused']) {
      test('closing during a hand-over awaits its ${why == null ? 'refresh' : 'refusal'} before disposal', () async {
        // Harm: closing the dialog frees a host for a second hand-on or loses its refusal and refresh.
        final giving = Completer<String?>();
        final hearing = Completer<void>();
        step.givingAnswer = giving.future;
        step.hearingAnswer = hearing.future;
        var ended = false;
        final running = TokenHandOns()
            .giveHostToken(
              step,
              stillHere: () => true,
              show: (_) async {
                calls.add('show');
                await step.asked!;
                // The question closes while the transfer is still running.
                unawaited(step.giveFrom(step.offered!));
              },
            )
            .then((value) {
              ended = true;
              return value;
            });
        await pumpEventQueue();
        expect(calls, ['connect', 'show', 'declarations', 'secrets', 'give']);
        expect(ended, false);
        giving.complete(why);
        await pumpEventQueue();
        if (why == null) {
          expect(calls.last, 'heard');
          expect(ended, false);
        }
        hearing.complete();
        expect(await running, why);
        expect(calls.last, 'dispose');
        expect(calls.where((e) => e == 'dispose'), hasLength(1));
      });
    }
    test('a dialog exception still releases the step', () async {
      // Harm: a failed prompt leaves an owned step and its listeners behind.
      step.declared = false;
      await expectLater(
        TokenHandOns().giveHostToken(
          step,
          atOnce: true,
          stillHere: () => true,
          show: (_) async {
            calls.add('show');
            throw Exception('dialog gone');
          },
        ),
        throwsException,
      );
      expect(calls, ['connect', 'declarations', 'secrets', 'show', 'dispose']);
    });
  });
}

class _ForgeFlow {
  final calls = <String>[];

  /// The arguments of each declaration Core was run for.
  final puts = <List<String>>[];
  late final backend = _Backend(this);
  late final tokens = _Tokens(this);
  late final forges = ForgeConnection(tokens, forgeFor: (_, _) => _Ada());
  bool here = true;
  bool opened = true;
  bool accepted = true;
  bool confirmPut = true;
  String? leaveAt;
  String? failAt;
  bool failVerification = false;
  Exception? putFailure;

  /// How a sign-in this computer runs ends: null where the window can run none.
  bool? signInEnds;

  /// What the person chooses where the window asks first: true to sign in, false to paste a token.
  bool signsInWhenAsked = true;

  /// Whether each sign-in offered was asked about first.
  final askedFirst = <bool>[];

  /// The commands each sign-in ran.
  final signIns = <List<String>>[];

  /// Whether the forge confirms the account Core stores the token for.
  bool confirmsAccount = true;

  /// What the hand-on said to the person.
  final said = <String>[];

  void leave(String stage) {
    if (failAt == stage) throw Exception('step refused');
    if (leaveAt == stage) here = false;
  }

  Future<void> run({bool planning = false, String? address, String? forgeAdapter}) {
    final service = TokenHandOns(
      localBackend: backend,
      deviceKeys: MemoryDeviceKeyStore(),
      core: CoreCredentials(
        run: (_, arguments, {inDirectory, environment = const {}, input}) async {
          calls.add('put');
          puts.add(arguments);
          expect(arguments, containsAll(['credentials', 'declare', '--holder=PERSON', '--kind=token', '--json']));
          expect(input, 'private-test-token');
          if (putFailure case final failure?) throw failure;
          if (confirmPut) backend.holdToken(_adapterIn(arguments));
          if (failVerification) backend.verifyFailure = const Disconnected('gone');
          leave('put');
          return (code: 0, out: '{"id":"$_id","stored":true,"confirmed":$confirmsAccount}', err: '');
        },
      ),
      said: said.add,
      signIn: signInEnds == null
          ? null
          : (machine, command, {required askFirst}) async {
              askedFirst.add(askFirst);
              if (askFirst && !signsInWhenAsked) return null;
              calls.add('sign-in');
              signIns.add(command);
              expect(machine.name, 'this machine');
              if (signInEnds!) backend.holdToken(_adapterIn(command));
              return signInEnds!;
            },
    );
    Future<bool?> unlock(Vault vault, FleetBackend on, Machine machine) async {
      calls.add('unlock');
      expect(on, same(backend));
      expect(machine.name, 'this machine');
      expect(vault.about, machine.name);
      if (opened) {
        vault.state = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
      }
      leave('unlock');
      return opened;
    }

    Future<bool> ask(String address) async {
      calls.add('ask');
      expect(address, _host);
      if (accepted) tokens.held = true;
      leave('ask');
      return accepted;
    }

    return planning
        ? service.prepareForgeForBlock(
            address ?? 'https://$_host',
            forges,
            stillHere: () => here,
            openVault: unlock,
            askForToken: ask,
          )
        : service.prepareOrganizationForge(
            address ?? _repository,
            forges,
            forgeAdapter: forgeAdapter,
            stillHere: () => here,
            openVault: unlock,
            askForToken: ask,
          );
  }
}

/// The adapter a command names in its `--instance=ADAPTER@ADDRESS`.
String _adapterIn(List<String> arguments) =>
    arguments.firstWhere((each) => each.startsWith('--instance=')).substring('--instance='.length).split('@').first;

class _Ada extends FakeForge {
  @override
  Future<ForgeAccount> whoAmI() async => const ForgeAccount('ada');
}

class _Backend extends FakeBackend {
  _Backend(this.flow) : super([]) {
    theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
  }
  final _ForgeFlow flow;
  Exception? openFailure;
  Exception? readFailure;
  Exception? verifyFailure;
  int reads = 0;
  int checks = 0;

  /// Every need asked about, in order.
  final needs = <CredentialNeed>[];

  /// The installed adapters that fit the forge: an address alone tells between no two of them.
  List<String> fitting = ['github'];

  /// What the machine holds once Core stored the token at [adapter].
  void holdToken([String adapter = 'github']) {
    theRecords = [
      ...theRecords,
      CredentialRecord(
        id: _vaultToken.id,
        instance: CredentialInstance(adapter: adapter, address: _instance.address),
        holder: _vaultToken.holder,
        kind: _vaultToken.kind,
        source: _vaultToken.source,
        protected: _vaultToken.protected,
        present: _vaultToken.present,
      ),
    ];
  }

  @override
  Future<ServiceInfo> open() async {
    flow.calls.add('open');
    if (openFailure case final failure?) throw failure;
    final answer = await super.open();
    flow.leave('open');
    return answer;
  }

  @override
  Future<VaultState> credentials() async {
    flow.calls.add('credentials');
    if (readFailure case final failure?) throw failure;
    final answer = await super.credentials();
    flow.leave('vault');
    return answer;
  }

  @override
  Future<String> node() {
    flow.calls.add('node');
    return super.node();
  }

  @override
  Future<List<Keyslot>> keyslots() {
    flow.calls.add('keyslots');
    return super.keyslots();
  }

  /// As the machine answers a need: the person's credentials of the kind asked at the instance, none, one or two.
  @override
  Future<CredentialChecked> credentialCheck(CredentialNeed need) async {
    flow.calls.add('check');
    needs.add(need);
    final again = checks++ > 0;
    if (again && verifyFailure != null) throw verifyFailure!;
    flow.leave(again ? 'verify' : 'check');
    if (nextCheck case final fixed? when !again) return fixed;
    if (need.instance.isEmpty && fitting.length > 1) {
      return CredentialChecked(outcome: 'INSTANCE_AMBIGUOUS', detail: 'the adapters ${fitting.join(' and ')} both fit');
    }
    final at = need.instance.isEmpty
        ? CredentialInstance(adapter: fitting.single, address: _instance.address)
        : need.instance;
    final found = theRecords.where((each) => each.kind == need.kind && each.instance == at).toList();
    if (found.length > 1) {
      return CredentialChecked(outcome: 'COLLIDES', instance: at, collidesWith: [for (final each in found) each.id]);
    }
    if (found.isEmpty) return CredentialChecked(outcome: 'NO_CREDENTIAL', instance: at);
    return CredentialChecked(
      outcome: found.single.present ? 'READY' : 'MISSING_VALUE',
      instance: at,
      record: found.single,
    );
  }
}

class _Tokens extends MemoryForgeTokens {
  _Tokens(this.flow);
  final _ForgeFlow flow;
  bool held = true;
  @override
  Future<String?> read(String forge) async {
    flow.calls.add('token');
    expect(forge, _host);
    flow.leave('token');
    return held ? 'private-test-token' : null;
  }
}

class _HostStep extends HostTokenStep {
  factory _HostStep(List<String> calls) {
    late _HostStep step;
    final sources = HostTokenSources(
      forge: 'forge',
      repository: _repository,
      check: checkingAmong(() async {
        calls.add('declarations');
        step.afterStage?.call('declarations');
        return step.declared ? [_vaultToken] : [];
      }),
      secrets: () {
        calls.add('secrets');
        step.afterStage?.call('secrets');
        step.afterAsk?.call();
        step.askEnded.complete();
        return null;
      },
    );
    step = _HostStep._(
      calls,
      sources,
      connect: () async {
        calls.add('connect');
        step.afterStage?.call('connect');
      },
      give: (_) async {
        calls.add('give');
        return step.givingAnswer == null ? step.why : await step.givingAnswer!;
      },
      heard: () async {
        calls.add('heard');
        await step.hearingAnswer;
      },
    );
    return step;
  }
  _HostStep._(this.calls, HostTokenSources sources, {required super.connect, required super.give, required super.heard})
    : super(host: 'orchard', sources: sources);
  final List<String> calls;
  bool declared = true;
  String? why;
  Future<String?>? givingAnswer;
  Future<void>? hearingAnswer;
  void Function()? afterAsk;
  void Function(String stage)? afterStage;
  final askEnded = Completer<void>();
  Future<void>? asked;

  @override
  Future<void> ask({bool Function()? stillHere}) => asked = super.ask(stillHere: stillHere);

  @override
  void dispose() {
    calls.add('dispose');
    super.dispose();
  }
}
