import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/core_credentials.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/run_here.dart';

import '../features/support/world.dart' show FakeForge;

void main() {
  final fingerprint = 'SHA256:${List.filled(43, 'A').join()}';
  final other = 'SHA256:${List.filled(43, 'B').join()}';
  final key = (type: 'ssh-ed25519', fingerprint: fingerprint);

  // Harm: a forge named with ssh's own port can never be trusted, as Core names it without that port.
  test('a host on port 22 is the one Core names without the port', () async {
    final core = CoreCredentials(
      run: (program, arguments, {inDirectory, environment = const {}, input}) async => (
        code: 0,
        err: '',
        out: jsonEncode(
          arguments.any((each) => each.startsWith('--fingerprint'))
              ? {
                  'host': 'forge.example.org',
                  'recorded': {'type': key.type, 'fingerprint': key.fingerprint},
                }
              : {
                  'host': 'forge.example.org',
                  'keys': [
                    {'type': key.type, 'fingerprint': key.fingerprint},
                  ],
                  'known': false,
                },
        ),
      ),
    );
    expect((await core.offered('forge.example.org:22')).keys.single, key);
    await core.trust('forge.example.org:22', key);
  });

  // Harm: a key is recorded before comparison, or another key is accepted from a changed or malformed reply.
  test('host trust previews without writing and confirms the exact selected key', () async {
    final calls = <List<String>>[];
    Object? answer = {
      'host': 'forge.example.org:2222',
      'keys': [
        {'type': key.type, 'fingerprint': key.fingerprint, 'future': true},
      ],
      'known': false,
      'future': <Object?>[],
    };
    var code = 0;
    final core = CoreCredentials(
      run: (program, arguments, {inDirectory, environment = const {}, input}) async {
        expect(program, 'porelo');
        expect(input, isNull, reason: 'host trust needs no secret');
        calls.add(arguments);
        return (code: code, out: jsonEncode(answer), err: '');
      },
    );
    final offered = await core.offered('forge.example.org:2222');
    expect(offered.keys, [key]);
    expect(offered.known, false);
    expect(calls.single, ['credentials', 'trust-host', 'forge.example.org:2222', '--json']);
    answer = {
      'host': 'forge.example.org:2222',
      'recorded': {'type': key.type, 'fingerprint': key.fingerprint},
    };
    await core.trust('forge.example.org:2222', key);
    expect(calls.last, ['credentials', 'trust-host', 'forge.example.org:2222', '--fingerprint=$fingerprint', '--json']);
    for (final bad in [
      {
        'host': 'another.example.org',
        'recorded': {'type': key.type, 'fingerprint': key.fingerprint},
      },
      {
        'host': 'forge.example.org:2222',
        'recorded': {'type': key.type, 'fingerprint': other},
      },
      {'host': 'forge.example.org:2222', 'recorded': null},
      <Object?>[],
    ]) {
      answer = bad;
      await expectLater(core.trust('forge.example.org:2222', key), throwsA(isA<WorkspaceRefused>()));
    }
    code = 70;
    await expectLater(core.trust('forge.example.org:2222', key), throwsA(isA<WorkspaceRefused>()));
  });

  // Harm: an unreadable or empty preview enables trust, or an option-like host starts a different command.
  test('unreadable host previews and unsafe destinations cannot be trusted', () async {
    var calls = 0;
    Object? answer = {'host': 'forge.example.org', 'known': false, 'keys': <Object?>[]};
    final core = CoreCredentials(
      run: (_, _, {inDirectory, environment = const {}, input}) async {
        calls++;
        return (code: 0, out: jsonEncode(answer), err: '');
      },
    );
    for (final bad in [
      answer,
      {
        'host': 'forge.example.org',
        'known': 'false',
        'keys': [
          {'type': key.type, 'fingerprint': key.fingerprint},
        ],
      },
      {
        'host': 'forge.example.org',
        'known': false,
        'keys': [
          {'type': 'ssh-ed25519'},
        ],
      },
      {'host': 'forge.example.org', 'known': false, 'keys': 'none'},
    ]) {
      answer = bad;
      await expectLater(core.offered('forge.example.org'), throwsA(isA<WorkspaceRefused>()));
    }
    final before = calls;
    for (final host in ['-F', 'forge.example.org\nother', 'forge.example.org:0', 'forge.example.org:65536']) {
      await expectLater(core.offered(host), throwsA(isA<WorkspaceRefused>()));
    }
    expect(calls, before, reason: 'unsafe destinations must not reach the process boundary');
  });

  const forge = CredentialInstance(adapter: 'github', address: 'https://forge.example.org/');
  const token = 'a-private-test-token';
  const readyAnswer = '{"id":"token-ada-forge-example-org","stored":true,"confirmed":true}';

  // Harm: a token on a command line is in every process list; one declared with no account stores a stranger's.
  test('declareToken runs the declaration with the token on standard input only', () async {
    final calls = <List<String>>[];
    final core = CoreCredentials(
      run: (program, arguments, {inDirectory, environment = const {}, input}) async {
        calls.add([program, ...arguments]);
        expect(input, token, reason: 'the token belongs only on the helper input pipe');
        expect(environment, isEmpty);
        return (code: 0, out: readyAnswer, err: '');
      },
    );

    final confirmed = await core.declareToken(
      id: 'token-ada-forge-example-org',
      instance: forge,
      login: 'ada',
      token: token,
    );

    expect(confirmed, isTrue);
    expect(calls.single, [
      'porelo',
      'credentials',
      'declare',
      '--id=token-ada-forge-example-org',
      '--instance=github@https://forge.example.org/',
      '--holder=PERSON',
      '--account=ada',
      '--kind=token',
      '--json',
    ]);
    expect(calls.single.join(' '), isNot(contains(token)));
  });

  test('declareToken says an account the forge did not confirm as not confirmed', () async {
    final core = CoreCredentials(
      run: (_, _, {inDirectory, environment = const {}, input}) async =>
          (code: 0, out: '{"id":"token-a","stored":true,"confirmed":false}', err: ''),
    );

    expect(await core.declareToken(id: 'token-a', instance: forge, login: 'ada', token: token), isFalse);
  });

  // Harm: a refusal read as success stores nothing and says it did; one read from standard error echoes the token.
  test('a refusal with its detail is shown in Porelo words, and a detail that holds the token is not', () async {
    var out = '{"outcome":"ACCOUNT_DIFFERS","detail":"the forge says this token belongs to grace, not ada"}';
    var err = token;
    final core = CoreCredentials(
      run: (_, _, {inDirectory, environment = const {}, input}) async => (code: 1, out: out, err: err),
    );

    try {
      await core.declareToken(id: 'token-a', instance: forge, login: 'ada', token: token);
      fail('a refused declaration must throw');
    } on WorkspaceRefused catch (refused) {
      expect(refused.words, contains('the forge says this token belongs to grace, not ada'));
      expect(refused.words, isNot(contains(token)), reason: 'standard error may echo what was typed');
    }

    out = '{"outcome":"ACCOUNT_DIFFERS","detail":"it echoed $token back"}';
    try {
      await core.declareToken(id: 'token-a', instance: forge, login: 'ada', token: token);
      fail('a refused declaration must throw');
    } on WorkspaceRefused catch (refused) {
      expect(refused.words, isNot(contains(token)));
      expect(refused.words, contains('ACCOUNT_DIFFERS'), reason: 'the outcome is a fixed word and may be shown');
    }

    out = token;
    err = token;
    try {
      await core.declareToken(id: 'token-a', instance: forge, login: 'ada', token: token);
      fail('an unreadable answer must throw');
    } on WorkspaceRefused catch (refused) {
      expect(refused.words, isNot(contains(token)));
    }
  });

  // Harm: an id the machine would refuse is found out only after the token reached a process.
  test(
    'an id that breaks the form, and a login or an address that is none, are refused before anything runs',
    () async {
      var calls = 0;
      final core = CoreCredentials(
        run: (_, _, {inDirectory, environment = const {}, input}) async {
          calls++;
          return (code: 0, out: readyAnswer, err: '');
        },
      );
      for (final id in ['Bad.Id', '1st', 'a.b', '', 'has space', 'x' * 64]) {
        await expectLater(
          core.declareToken(id: id, instance: forge, login: 'ada', token: token),
          throwsA(isA<WorkspaceRefused>()),
          reason: id,
        );
      }
      await expectLater(
        core.declareToken(id: 'token-a', instance: forge, login: '--option', token: token),
        throwsA(isA<WorkspaceRefused>()),
      );
      await expectLater(
        core.declareToken(
          id: 'token-a',
          instance: const CredentialInstance(adapter: 'github', address: 'forge.example.org'),
          login: 'ada',
          token: token,
        ),
        throwsA(isA<WorkspaceRefused>()),
      );
      await expectLater(
        core.declareToken(id: 'token-a', instance: forge, login: 'ada', token: '  '),
        throwsA(isA<WorkspaceRefused>()),
      );
      expect(calls, 0, reason: 'nothing may reach the process boundary');
      for (final id in ['x' * 63, 'token-github-com']) {
        await core.declareToken(id: id, instance: forge, login: 'ada', token: token).then((_) {}, onError: (_) {});
      }
      expect(calls, 2, reason: 'sixty-three characters is the longest id, and hyphens are taken');
    },
  );

  // Harm: a token leaks through command arguments or diagnostics, or an unconfirmed write permits a forge operation.
  test(
    'the kept forge token reaches only standard input, for the account the forge names, and requires a checked echo',
    () async {
      final tokens = MemoryForgeTokens();
      await tokens.write('forge.example.org', token);
      final forges = ForgeConnection(tokens, forgeFor: (_, _) => _Ada());
      addTearDown(forges.dispose);
      final calls = <List<String>>[];
      var reply = (code: 0, out: '{"id":"ada-forge-example-org","stored":true,"future":1}', err: '');
      final core = CoreCredentials(
        run: (program, arguments, {inDirectory, environment = const {}, input}) async {
          calls.add([program, ...arguments]);
          expect(input, token, reason: 'the token belongs only on the helper input pipe');
          expect(environment, isEmpty);
          return reply;
        },
      );
      await forges.handTokenToVault('forge.example.org', forge, core: core);
      expect(calls.single, [
        'porelo',
        'credentials',
        'declare',
        '--id=ada-forge-example-org',
        '--instance=github@https://forge.example.org/',
        '--holder=PERSON',
        '--account=ada',
        '--kind=token',
        '--json',
      ]);
      for (final bad in [
        (code: 0, out: '{"id":"other","stored":true}', err: ''),
        (code: 0, out: '{"id":"ada-forge-example-org","stored":"true"}', err: ''),
        (code: 0, out: token, err: token),
        (code: 70, out: token, err: token),
      ]) {
        reply = bad;
        try {
          await forges.handTokenToVault('forge.example.org', forge, core: core);
          fail('an unconfirmed vault write must refuse');
        } on WorkspaceRefused catch (refused) {
          expect(refused.words, isNot(contains(token)), reason: 'neither helper output stream is safe diagnostic text');
        }
      }
      await tokens.delete('forge.example.org');
      final before = calls.length;
      await expectLater(
        forges.handTokenToVault('forge.example.org', forge, core: core),
        throwsA(isA<WorkspaceRefused>()),
      );
      expect(calls.length, before, reason: 'a missing token must not launch a declaration with empty input');
    },
  );

  // Harm: a token the forge does not know is stored under a guessed account.
  test('a forge that does not say whose the kept token is gets nothing declared', () async {
    final tokens = MemoryForgeTokens();
    await tokens.write('forge.example.org', token);
    final forges = ForgeConnection(tokens, forgeFor: (_, _) => _Refusing());
    addTearDown(forges.dispose);
    var calls = 0;
    final core = CoreCredentials(
      run: (_, _, {inDirectory, environment = const {}, input}) async {
        calls++;
        return (code: 0, out: readyAnswer, err: '');
      },
    );

    await expectLater(
      forges.handTokenToVault('forge.example.org', forge, core: core),
      throwsA(isA<WorkspaceRefused>()),
    );

    expect(calls, 0);
  });
}

class _Ada extends FakeForge {
  @override
  Future<ForgeAccount> whoAmI() async => const ForgeAccount('ada');
}

class _Refusing extends FakeForge {
  @override
  Future<ForgeAccount> whoAmI() async => throw const ForgeRefused('The token is refused.');
}
