// Linux only: it stands the mock daemon on a unix socket, and on GitHub's Windows runner a test
// through it hung where no timeout could end it.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show Caller;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/wire/daemon_transport.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// How a machine connects out, over a real socket against the stand-in: the description travels,
/// the value never does, and the command that stores it is the machine's, as arguments.
void main() {
  late MockDaemon daemon;
  late MockMachine machine;

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    machine = MockMachine(daemon, situation: 'work', pace: Duration.zero);
  });

  tearDown(() async {
    await machine.close();
    await daemon.stop();
  });

  const github = CredentialInstance(adapter: 'github', address: 'https://github.com/');

  test(
    'declaring a token sends its instance, holder and kind and no match, and a value to store records nothing',
    () async {
      final seen = <Map<String, dynamic>>[];
      daemon.method('CredentialDeclare', (parameters) {
        seen.add(parameters);
        return said(contract.CredentialDeclareAnswer.fromJson, <String, dynamic>{
          'record': <String, dynamic>{'id': 'token-gitlab', 'kind': 'token'},
          'storeCommand': <String>['porelo', 'credentials', 'declare', '--id=token-gitlab'],
          'outcome': 'MISSING_VALUE',
        }).toJson();
      });
      final client = await connect();

      final declared = await client.credentialDeclare(
        id: 'token-gitlab',
        instance: const CredentialInstance(adapter: 'gitlab', address: 'https://gitlab.example/', path: 'acme/'),
        kind: 'token',
        account: 'ada',
      );

      final sent = seen.single;
      expect(sent['instance'], <String, dynamic>{
        'adapter': 'gitlab',
        'address': 'https://gitlab.example/',
        'path': 'acme/',
      });
      expect(sent['holder'], <String, dynamic>{'kind': 'PERSON'});
      expect((sent['kind'], sent['id'], sent['account']), ('token', 'token-gitlab', 'ada'));
      expect(sent.containsKey('match'), isFalse, reason: 'the old address prefix is gone from the wire');
      expect(declared.record.id, 'token-gitlab');
      expect(declared.outcome, 'MISSING_VALUE');
      expect(declared.storeCommand, contains('--id=token-gitlab'));
    },
  );

  test('declaring an ssh key in the vault answers the command that stores it, and a record only once it ran', () async {
    final client = await connect();

    const gitlab = CredentialInstance(adapter: 'github', address: 'https://gitlab.example/');
    final declared = await client.credentialDeclare(id: 'key-example', instance: gitlab, kind: 'ssh-key');

    expect(declared.record.kind, 'ssh-key');
    expect(declared.storeCommand, contains('--id=key-example'));
    expect(declared.storeCommand, contains('--instance=github@https://gitlab.example/'));
    expect(declared.storeStdin, 'the private key file', reason: 'a key is a file, not a prompt');
    expect(declared.recorded, isFalse);
    expect((await client.credentials()).records.map((each) => each.id), isNot(contains('key-example')));

    expect(machine.storeCommandRan('key-example'), isTrue);
    final held = (await client.credentials()).records.firstWhere((each) => each.id == 'key-example');
    expect((held.present, held.source), (true, 'VAULT'));
  });

  test(
    'Credentials reads each record with its instance, holder, account and whether the system confirmed it',
    () async {
      final client = await connect();

      final record = (await client.credentials()).records.singleWhere((each) => each.id == 'key-github-com');

      expect(record.instance, github);
      expect((record.holder.kind, record.kind, record.source), ('PERSON', 'ssh-key', 'VAULT'));
      expect((record.account?.login, record.account?.id, record.confirmed), ('somebody', '1', true));
      expect(record.exception, isNull, reason: 'none means every service of the instance');
    },
  );

  test('declaring a value that is already there records it at once, and the same id again replaces it', () async {
    final client = await connect();

    final first = await client.credentialDeclare(
      id: 'token-gitlab',
      instance: const CredentialInstance(adapter: 'github', address: 'https://gitlab.example/'),
      kind: 'token',
      source: 'FILE',
      location: '/home/somebody/token',
    );
    final again = await client.credentialDeclare(
      id: 'token-gitlab',
      instance: const CredentialInstance(adapter: 'github', address: 'https://gitlab.example/'),
      kind: 'token',
      source: 'FILE',
      location: '/home/somebody/token',
    );

    expect((first.recorded, first.replaced, first.outcome), (true, false, 'READY'));
    expect(again.replaced, isTrue);
    final held = (await client.credentials()).records.firstWhere((each) => each.id == 'token-gitlab');
    expect(held.location, '/home/somebody/token');
  });

  test('an id that is no id and an adapter the machine lacks are refused in its words, nothing recorded', () async {
    final client = await connect();
    Future<List<String>> held() async => [for (final each in (await client.credentials()).records) each.id];
    final before = await held();

    final bad = await client.credentialDeclare(id: 'Bad.Id', instance: github, kind: 'token', source: 'FILE');
    final unknown = await client.credentialDeclare(
      id: 'token-x',
      instance: const CredentialInstance(adapter: 'nowhere', address: 'https://x.example/'),
      kind: 'token',
      source: 'FILE',
    );

    expect((bad.outcome, bad.recorded), ('ID_INVALID', false));
    expect((unknown.outcome, unknown.recorded), ('ADAPTER_UNKNOWN', false));
    expect(await held(), before);
  });

  test('forgetting sends the id and says what still holds the value', () async {
    final seen = <Map<String, dynamic>>[];
    daemon.method('CredentialForget', (parameters) {
      seen.add(parameters);
      return <String, dynamic>{'forgotten': true, 'leftBehind': 'the vault entry credential/token-gitlab'};
    });
    final client = await connect();

    final forgotten = await client.credentialForget('token-gitlab');

    expect(seen.single, <String, dynamic>{'id': 'token-gitlab'});
    expect(forgotten.forgotten, isTrue);
    expect(forgotten.leftBehind, contains('token-gitlab'));
  });

  test('a check sends a need and reads the instance and the credentials that collide', () async {
    final seen = <Map<String, dynamic>>[];
    daemon.method('CredentialCheck', (parameters) {
      seen.add(parameters);
      return said(contract.CredentialCheckAnswer.fromJson, <String, dynamic>{
        'outcome': 'COLLIDES',
        'instance': <String, dynamic>{'adapter': 'github', 'address': 'https://github.com/'},
        'collidesWith': <String>['token-a', 'token-b'],
        'detail': 'token-a and token-b answer equally',
      }).toJson();
    });
    final client = await connect();

    final checked = await client.credentialCheck(
      CredentialNeed(address: 'git@github.com:acme/api.git', service: 'git', function: 'push', kind: 'token'),
    );

    expect(seen.single['need'], <String, dynamic>{
      'address': 'git@github.com:acme/api.git',
      'service': 'git',
      'function': 'push',
      'holder': <String, dynamic>{'kind': 'PERSON'},
      'kind': 'token',
    });
    expect(seen.single.containsKey('url'), isFalse, reason: 'the old address question is gone from the wire');
    expect(checked.outcome, 'COLLIDES');
    expect(checked.instance, github);
    expect(checked.collidesWith, <String>['token-a', 'token-b']);
    expect(checked.record, isNull, reason: 'two answer, so none is named');
  });

  test(
    'the mock check maps an address to its instance: a local path needs nothing, an unknown host has no instance',
    () async {
      final client = await connect();

      final local = CredentialNeed(address: '/home/somebody/repo', service: 'git');
      expect((await client.credentialCheck(local)).outcome, 'NOT_NEEDED');
      final nowhere = CredentialNeed(address: 'git@nowhere.example:a/b.git', service: 'git');
      expect((await client.credentialCheck(nowhere)).outcome, 'INSTANCE_UNKNOWN');
      final known = CredentialNeed(address: 'https://github.com/porelo-ai/porelo-project.git', service: 'git');
      final any = await client.credentialCheck(known);
      expect(any.instance?.adapter, 'github');
      expect((any.outcome, any.record?.id), ('READY', 'key-github-com'), reason: 'an ssh key also serves git');
      final token = await client.credentialCheck(
        CredentialNeed(address: 'https://github.com/porelo-ai/porelo-project.git', service: 'git', kind: 'token'),
      );
      expect(token.outcome, 'NO_CREDENTIAL', reason: 'the only record is an ssh key, which is no token');
    },
  );

  test('Adapters reads each adapter with its services, the instances its projects name and their sign-in', () async {
    daemon.method(
      'Adapters',
      (_) => said(contract.AdaptersAnswer.fromJson, <String, dynamic>{
        'adapters': <Map<String, dynamic>>[
          <String, dynamic>{
            'adapter': 'github',
            'builtIn': false,
            'services': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'review',
                'contract': 'Review',
                'version': 2,
                'functions': <String>['read', 'sign-in'],
                'credentialKinds': <String>['token'],
              },
            ],
            'gitAddresses': <String>['https://github.com/'],
            'instances': <Map<String, dynamic>>[
              <String, dynamic>{
                'service': 'review',
                'address': 'https://github.com/',
                'projects': <String>['a-project'],
                'signIn': 'NO_CLIENT_ID',
                'comments': 'TRUSTED',
              },
            ],
          },
          <String, dynamic>{'adapter': 'broken', 'refused': 'its describe printed nothing'},
        ],
      }).toJson(),
    );
    final client = await connect();

    final adapters = await client.adapters();

    final first = adapters.first;
    expect((first.adapter, first.builtIn, first.refused), ('github', false, ''));
    expect(first.service('review')?.credentialKinds, <String>['token']);
    expect(first.servesSignIn, isTrue);
    expect(first.instances.single.signIn, 'NO_CLIENT_ID');
    expect(first.instances.single.projects, <String>['a-project']);
    expect(first.instances.single.comments, 'TRUSTED');
    expect(adapters.last.refused, 'its describe printed nothing', reason: 'a refused adapter is kept with its reason');
  });

  // Harm: an older machine without Adapters reads as one that refused, and its forges and sign-in are said as broken.
  test('a machine whose Porelo serves no Adapters answers that it needs a newer one', () async {
    final client = await connect();

    await expectLater(client.adapters(), throwsA(isA<FeatureNotSupported>()));
  });

  test(
    'the mock refuses a declaration that carries a match, as the daemon refuses a member it does not know',
    () async {
      final transport = DaemonTransport(
        Backend(socketPath: daemon.socketPath, label: 'mock'),
        within: const Duration(seconds: 5),
      );

      await expectLater(
        Caller(transport)
            .once<Object?>('Vault', 'CredentialDeclare', <String, dynamic>{
              'id': 'token-old',
              'instance': <String, dynamic>{'adapter': 'github', 'address': 'https://github.com/'},
              'holder': <String, dynamic>{'kind': 'PERSON'},
              'kind': 'token',
              'match': 'https://github.com/',
            }, (document, _) => document)
            .onError<Object>((error, _) => throw asTheWindowSaysIt(error)),
        throwsA(
          isA<DaemonRefusal>()
              .having((each) => each.name, 'name', 'InvalidParameter')
              .having((each) => each.parameters['parameter'], 'parameter', 'match'),
        ),
      );
    },
  );

  test('the keys a machine has are described, never read out, each saying what stands in its way', () async {
    final client = await connect();

    final keys = await client.sshKeys();

    expect(keys.map((each) => each.path), contains('/home/somebody/.ssh/id_ed25519'));
    final signs = keys.firstWhere((each) => each.path.endsWith('id_ed25519'));
    expect(signs.usable && signs.privateHalf && signs.obstacle.isEmpty, isTrue);
    final configured = keys.firstWhere((each) => each.found == 'CONFIGURED');
    expect(configured.encrypted, isTrue);
    expect(configured.obstacle, contains('ssh-keygen -p'));
    final publicOnly = keys.firstWhere((each) => each.path.endsWith('company_key'));
    expect(publicOnly.servesWhereItLies, isFalse, reason: 'ssh signs with the private file');
  });

  test('a command for another machine goes over ssh, each word quoted for its shell', () {
    const remote = Machine(name: 'vm', socketPath: '/tmp/x.sock', host: 'alice@vm', remoteSocket: '/run/s.sock');
    const elsewhere = Machine(name: 'forwarded', socketPath: '/tmp/y.sock');

    expect(onTheMachine(remote, <String>['porelo', 'vault', 'put', 'a b'], terminal: true), <String>[
      'ssh',
      '-t',
      'alice@vm',
      r'exec "${SHELL:-/bin/sh}" -lc '
          r"'porelo vault put '\''a b'\'''",
    ]);
    expect(onTheMachine(remote, <String>['porelo', 'vault', 'put', 'k'], terminal: false), <String>[
      'ssh',
      'alice@vm',
      r'exec "${SHELL:-/bin/sh}" -lc '
          r"'porelo vault put k'",
    ], reason: 'a command fed on standard input must not have a terminal');
    expect(
      onTheMachine(elsewhere, <String>['porelo'], terminal: true),
      isNull,
      reason: 'a socket somebody else forwards has no machine here to run it on',
    );
    expect(quoteForAShell("it's"), r"'it'\''s'");
  });

  test('a command on a machine runs in its login shell, so the account finds its own porelo', () {
    // A command over ssh gets no login shell and no ~/.local/bin, and so the machine-wide porelo.
    expect(
      inTheLoginShell('porelo task attach w'),
      r'exec "${SHELL:-/bin/sh}" -lc '
      r"'porelo task attach w'",
    );
    const remote = Machine(name: 'vm', socketPath: '/tmp/x.sock', host: 'alice@vm', remoteSocket: '/run/s.sock');
    expect(onTheMachineAsWritten(remote, "porelo vault put 'my key'"), <String>[
      'ssh',
      '-t',
      'alice@vm',
      r'exec "${SHELL:-/bin/sh}" -lc '
          r"'porelo vault put '\''my key'\'''",
    ]);
  });

  // Harm: the secret of a removed credential stays because another name was asked for.
  test('deleting a secret names its entry of the vault', () async {
    final seen = <Map<String, dynamic>>[];
    daemon.method('CredentialRemove', (parameters) {
      seen.add(parameters);
      return const contract.CredentialRemoveAnswer().toJson();
    });
    final client = await connect();
    await client.credentialRemove('credential/token-gitlab');
    expect(seen.single['name'], 'credential/token-gitlab');
  });

  // Harm: looking for leftovers removes them, or work nobody looked at is asked to go with them.
  test('leftovers are only listed until their removal is asked for, and never with work in them', () async {
    final seen = <Map<String, dynamic>>[];
    daemon.method('Prune', (parameters) {
      seen.add(parameters);
      return <String, dynamic>{
        'applied': parameters['apply'] == true,
        'removes': [
          {
            'kind': 'IMAGE',
            'name': 'porelo/old-shop',
            'what': ['the image'],
            'holds': '',
          },
        ],
        'keeps': [
          {
            'kind': 'TASK',
            'name': 'porelo-old-shop-fix',
            'what': ['the container'],
            'holds': 'two commits',
          },
        ],
        'unchecked': <String>[],
      };
    });
    final client = await connect();
    final shown = await client.prune();
    expect(shown.applied, isFalse);
    expect(shown.removes.single.name, 'porelo/old-shop');
    expect(shown.keeps.single.holds, 'two commits');
    expect((await client.prune(apply: true)).applied, isTrue);
    expect(seen.map((each) => each['apply']), [isNot(true), true]);
    expect(seen.map((each) => each['includingWork']), everyElement(isNot(true)));
  });
}
