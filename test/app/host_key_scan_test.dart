import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/host_key_scan.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/preparation_host_key.dart';
import 'package:porelo_frontend/src/app/run_here.dart';

import '../support/noted_host_key.dart';

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcH';
const _denied = (code: 255, out: '', err: 'nobody@192.0.2.7: Permission denied (publickey).\r\n');

void main() {
  late Desk previous;
  setUp(() => previous = desk);
  tearDown(() => desk = previous);
  final windows = Desk.of('windows', const <String, String>{'SystemRoot': r'D:\Windows'});

  // Harm: a server cannot be set up from Windows, since the ssh-keyscan of Windows reads no key from a current OpenSSH.
  group('on Windows', () {
    setUp(() => desk = windows);

    test('ssh reads the key, logging nobody in and leaving nothing behind', () async {
      late List<String> asked;
      final ran = await scanHostKeys(
        (program, arguments) async {
          expect(program, windowsOpenSsh('ssh'));
          asked = arguments;
          noteTheKey(arguments, '192.0.2.7 $_key');
          return _denied;
        },
        '192.0.2.7',
        onlyEd25519: true,
      );
      expect(ran, (code: 0, out: '192.0.2.7 $_key\n', err: ''));
      // Harm: the person's key, agent or settings reach a server nobody compared yet, or its key is trusted for good.
      expect(asked, containsAllInOrder(['-F', 'none']));
      expect(
        asked,
        containsAll([
          'BatchMode=yes',
          'GlobalKnownHostsFile=none',
          'PreferredAuthentications=none',
          'PubkeyAuthentication=no',
          'IdentityAgent=none',
          'HostKeyAlgorithms=ssh-ed25519',
        ]),
      );
      expect(asked.sublist(asked.length - 6), ['-p', '22', '-T', '--', 'nobody@192.0.2.7', 'exit']);
      expect(keyFileOf(asked).parent.existsSync(), isFalse);
    });

    test('a kind the server lacks is followed by the next, and none is asked for after the first key', () async {
      final asked = <String>[];
      final ran = await scanHostKeys(
        (program, arguments) async {
          final kinds = arguments.singleWhere((each) => each.startsWith('HostKeyAlgorithms='));
          asked.add(kinds);
          expect(arguments, contains('HashKnownHosts=yes'));
          if (kinds.contains('ed25519')) {
            return (code: 255, out: '', err: 'Unable to negotiate: no matching host key type found.');
          }
          noteTheKey(arguments, '|1|a=|b= ecdsa-sha2-nistp256 AAAA');
          return _denied;
        },
        'build.example.test',
        hashed: true,
      );
      expect(asked, [contains('=ssh-ed25519'), contains('=ecdsa-')]);
      expect(ran.out, '|1|a=|b= ecdsa-sha2-nistp256 AAAA\n');
      expect(ran.code, 0);
    });

    test('one key is enough where only an answer is asked for', () async {
      var asked = 0;
      expect(
        await whySshDoesNotAnswer(
          '192.0.2.7',
          run: (program, arguments, {inDirectory, environment = const {}, input}) async {
            asked++;
            noteTheKey(arguments, '192.0.2.7 $_key');
            return _denied;
          },
        ),
        isNull,
      );
      expect(asked, 1);
    });

    // Harm: a server that is off is waited for once per type of key, or is said to answer.
    test('a server that does not answer is asked once and said in words', () async {
      var asked = 0;
      Future<Ran> refuses(
        String program,
        List<String> arguments, {
        String? inDirectory,
        Map<String, String> environment = const {},
        String? input,
      }) async {
        asked++;
        return (code: 255, out: '', err: 'banner exchange: Connection to UNKNOWN port -1: Connection refused\r\n');
      }

      expect(
        await whySshDoesNotAnswer('192.0.2.7', run: refuses),
        'The server does not answer SSH at 192.0.2.7 yet: Connection refused. Wait until your provider reports it ready, '
        'then try again.',
      );
      expect(asked, 1);
    });

    test('the key a server showed is taken with its fingerprint', () async {
      final fetched = await fetchPreparationHostKey(
        '192.0.2.7',
        run: (program, arguments, {inDirectory, environment = const {}, input}) async {
          if (program == windowsOpenSsh('ssh-keygen')) {
            expect(input, '$_key\n');
            return (code: 0, out: '256 SHA256:${'x' * 43} no comment (ED25519)\r\n', err: '');
          }
          noteTheKey(arguments, '192.0.2.7 $_key');
          return _denied;
        },
      );
      expect(fetched, (key: _key, fingerprint: 'SHA256:${'x' * 43}'));
    });
  });

  test('elsewhere ssh-keyscan reads it', () async {
    for (final system in ['linux', 'macos']) {
      final ran = await scanHostKeys(
        (program, arguments) async => (code: 0, out: [program, ...arguments].join(' '), err: ''),
        '192.0.2.7',
        port: 2222,
        onlyEd25519: true,
        on: Desk.of(system, const {}),
      );
      expect(ran.out, 'ssh-keyscan -T 5 -t ed25519 -p 2222 -- 192.0.2.7');
    }
  });

  group('elsewhere, of a server with a key of some kinds,', () {
    late List<String> asked;
    Future<Ran> scan(Set<String> has, {List<String> known = const [], bool answers = true, bool older = false}) =>
        scanHostKeys(
          (program, arguments) async {
            final kind = arguments[arguments.indexOf('-t') + 1];
            asked.add(kind);
            if (!answers) return (code: 1, out: '', err: '192.0.2.7: Connection closed by remote host\n');
            const version = '# 192.0.2.7:22 SSH-2.0-OpenSSH_10.2\n';
            return has.contains(kind)
                ? (code: 0, out: '${version}192.0.2.7 $kind AAAA\n', err: '')
                : (code: 1, out: older ? '' : version, err: older ? version : '');
          },
          '192.0.2.7',
          known: known,
          on: Desk.of('linux', const {}),
        );
    setUp(() => asked = []);

    // Harm: a server refuses the address after a few tries, as it counts every connection that logs nobody in.
    test('one connection is made where it has an Ed25519 key', () async {
      expect((await scan({'ed25519', 'ecdsa', 'rsa'})).out, contains('192.0.2.7 ed25519 AAAA'));
      expect(asked, ['ed25519']);
    });

    // Harm: a server without an Ed25519 key can never be watched.
    test('the other kinds are asked for where it has none', () async {
      for (final older in [false, true]) {
        asked.clear();
        expect((await scan({'rsa'}, older: older)).out, contains('192.0.2.7 rsa AAAA'));
        expect(asked, ['ed25519', 'ecdsa', 'rsa'], reason: older ? 'the version stands beside the errors' : null);
      }
    });

    // Harm: a machine trusted by its RSA key is shown as one whose key changed.
    test('the kind that is known already is asked for first', () async {
      for (final (key, kind) in [
        ('ssh-rsa AAAA', 'rsa'),
        ('ecdsa-sha2-nistp256 AAAA', 'ecdsa'),
        ('ssh-ed25519 AAAA', 'ed25519'),
      ]) {
        asked.clear();
        await scan({'ed25519', 'ecdsa', 'rsa'}, known: [key]);
        expect(asked, [kind]);
      }
    });

    test('one that closes the connection is not asked again, and what it said stays', () async {
      expect((await scan({}, answers: false)).err, contains('Connection closed by remote host'));
      expect(asked, ['ed25519']);
    });
  });
}
