// Linux only: it stands the mock daemon on a unix socket, and on GitHub's Windows runner a test
// through it hung where no timeout could end it.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// `default`, the project work goes to without a project: its repositories listed,
/// added by address and taken out, as the contract names each field.
void main() {
  late MockDaemon daemon;
  late Map<String, dynamic> asked;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });

  tearDown(() => daemon.stop());

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  void answering(String method, Map<String, dynamic> reply) => daemon.method(method, (parameters) {
    asked = parameters;
    return reply;
  });

  test('its repositories come with their address and checkout', () async {
    answering(
      'DefaultRepositories',
      said(contract.DefaultRepositoriesAnswer.fromJson, <String, dynamic>{
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'api', 'upstream': 'git@github.com:acme/api.git', 'checkout': '/home/me/api'},
        ],
      }).toJson(),
    );

    final found = (await (await connect()).defaultRepositories()).single;

    expect(found.name, 'api');
    expect(found.upstream, 'git@github.com:acme/api.git');
    expect(found.checkout, '/home/me/api');
  });

  test('one is added by its address, with a name only where one was given', () async {
    answering(
      'AddToDefault',
      said(contract.AddToDefaultAnswer.fromJson, <String, dynamic>{
        'repository': <String, dynamic>{'name': 'tools', 'upstream': 'git@example.org:acme/tools.git', 'checkout': ''},
      }).toJson(),
    );
    final client = await connect();

    final added = await client.addToDefault(upstream: 'git@example.org:acme/tools.git');
    expect(asked, <String, dynamic>{'upstream': 'git@example.org:acme/tools.git'});
    expect(added.name, 'tools');

    await client.addToDefault(upstream: 'git@example.org:acme/tools.git', name: ' toolbox ');
    expect(asked['name'], 'toolbox');

    // Harm: the checkout's address beside it sends approved work to a forge instead of back into the checkout.
    await client.addToDefault(checkout: '/home/me/tools');
    expect(asked, <String, dynamic>{'checkout': '/home/me/tools'});
  });

  test('one is taken out by its name, and the answer names the key the machine forgot', () async {
    answering('RemoveFromDefault', <String, dynamic>{
      'removed': true,
      'keys': <Map<String, dynamic>>[
        <String, dynamic>{
          'credential': 'deploy/default/api',
          'repository': 'api',
          'upstream': 'git@github.com:acme/api.git',
          'publicKey': 'ssh-ed25519 AAAAapi porelo@vm',
          'fingerprint': 'SHA256:api',
          'title': 'porelo vm default/api',
          'writeAccess': true,
          'made': false,
        },
      ],
    });

    final done = await (await connect()).removeFromDefault('api');

    expect(asked, <String, dynamic>{'name': 'api'});
    expect(done.removed, isTrue);
    expect(done.keys.single.title, 'porelo vm default/api');
    expect(done.keys.single.credential, 'deploy/default/api', reason: 'the key is named by its credential id');
  });

  test('one that was not there any more is said as not taken out, with no key', () async {
    answering('RemoveFromDefault', <String, dynamic>{'removed': false, 'keys': <Object>[]});

    final done = await (await connect()).removeFromDefault('gone');

    expect(done.removed, isFalse);
    expect(done.keys, isEmpty);
  });

  // Harm: a repository is taken out while a task of Default works on it, or a machine without
  // LeaveDefault cannot take it out at all.
  test('one leaves by LeaveDefault, and a Porelo without it is asked RemoveFromDefault', () async {
    answering(
      'LeaveDefault',
      said(contract.LeaveDefaultAnswer.fromJson, <String, dynamic>{
        'removed': <String, dynamic>{
          'name': 'checkout',
          'upstream': 'u',
          'checkout': '',
          'source': 'REMOTE',
          'remote': '',
        },
        'keys': <Object>[],
      }).toJson(),
    );
    final left = await (await connect()).leaveDefault('checkout');
    expect(asked, <String, dynamic>{'name': 'checkout'});
    expect(left.removed, isTrue);

    final older = MockDaemon();
    await older.start();
    addTearDown(older.stop);
    var removed = <String, dynamic>{};
    older.method('RemoveFromDefault', (parameters) {
      removed = parameters;
      return <String, dynamic>{'removed': true, 'keys': <Object>[]};
    });
    final client = await PoreloClient.connect(Backend(socketPath: older.socketPath, label: 'older'));
    expect((await client.leaveDefault('checkout')).removed, isTrue);
    expect(removed, <String, dynamic>{'name': 'checkout'});
  });
}
