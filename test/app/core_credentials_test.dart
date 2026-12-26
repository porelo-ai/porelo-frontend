import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/core_credentials.dart';
import 'package:porelo_frontend/src/app/run_here.dart';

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
        expect(program, 'porelo-client');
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
}
