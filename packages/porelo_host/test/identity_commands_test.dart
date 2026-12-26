// Linux: runs the commands with executable stand-ins for keepassxc-cli and ssh, the latter with a folder as its server.
@Tags(['linux'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:porelo_host/porelo_host.dart';
import 'package:porelo_host/src/ed25519_key.dart';
import 'package:porelo_host/src/recovery_code.dart';
import 'package:test/test.dart';

import '../bin/porelo_host.dart' show runHostCommand;

const _master = 'Schlüssel für 5 €';

/// The commands with their stand-ins, compiled once, as each run from source takes seconds.
late final String _program;

late final Ed25519Key _alpha;
late final Ed25519Key _other;
late final Ed25519Key _image;

void main() {
  setUpAll(() async {
    final folder = await Directory.systemTemp.createTemp('identity-program-');
    addTearDown(() => folder.delete(recursive: true));
    _program = '${folder.path}/identity';
    final dart = path.join(path.dirname(Platform.resolvedExecutable), 'dart');
    final compiled = await Process.run(dart, ['compile', 'exe', '-o', _program, 'test/support/identity_process.dart']);
    expect(compiled.exitCode, 0, reason: '${compiled.stdout}${compiled.stderr}');
    _alpha = await Ed25519Key.fromSeed(List.generate(32, (index) => index + 1));
    _other = await Ed25519Key.fromSeed(List.filled(32, 7));
    _image = await Ed25519Key.fromSeed(List.filled(32, 9));
  });

  group('keep-identity', () {
    // Harm: the server is lost with the only copy of its keys, or its keys stand in an argument or another file.
    test('keeps the identity of the server on one line of the entry, and says no key', () async {
      final fixture = await _Fixture.create();
      final result = await fixture.keep(typed: '$_master\n');
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final kept = (await fixture.entries())['porelo-host/alpha']!;
      expect(kept, isNot(contains('\n')));
      expect(jsonDecode(kept), jsonDecode(_identity(_alpha)));
      await fixture.expectNoSecret(result);
      // Again: the entry is changed, not added twice, and nothing is asked since it is the same server.
      await fixture.export(_identity(_alpha, more: 'ecdsa'));
      expect((await fixture.keep(typed: '$_master\n')).exitCode, 0);
      expect((await fixture.entries())['porelo-host/alpha'], contains('ecdsa'));
    });

    // Harm: another server's identity, the only copy perhaps, is written over unasked.
    for (final (answer, replaced) in [('yes', true), ('no', false), ('', false)]) {
      test('the entry of another key is ${replaced ? '' : 'not '}replaced after "$answer"', () async {
        final fixture = await _Fixture.create();
        await fixture.put(_identity(_other));
        final result = await fixture.keep(typed: '$_master\n$answer\n');
        expect(result.exitCode, replaced ? 0 : Exit.refused, reason: '${result.stderr}');
        expect(
          jsonDecode((await fixture.entries())['porelo-host/alpha']!),
          jsonDecode(_identity(replaced ? _alpha : _other)),
        );
      });
    }

    // Harm: a server that is not the one of the card has its keys kept as that one's.
    test('an identity with another key than the card names is not kept, whatever it claims', () async {
      for (final identity in [
        _identity(_other),
        // They name one key and hold another one.
        _identity(_other).replaceAll(_other.publicLine, _alpha.publicLine),
        _identity(_alpha).replaceAll(_alpha.publicLine, _other.publicLine),
        _identity(_alpha, host: 'beta'),
        'no identity',
      ]) {
        final fixture = await _Fixture.create();
        await fixture.export(identity);
        final result = await fixture.keep(typed: '$_master\n');
        expect(result.exitCode, Exit.refused);
        expect(result.stderr, isNot(contains('master password')), reason: 'nothing is asked for nothing');
        expect(await fixture.entries(), isEmpty);
        await fixture.expectNoSecret(result);
      }
    });

    // Harm: a failing server's words draw the key it failed on.
    test('what a failing server says is not shown', () async {
      final fixture = await _Fixture.create();
      for (final (code, exit) in [(1, Exit.refused), (255, Exit.unreachable)]) {
        final result = await fixture.keep(typed: '$_master\n', environment: {'EXPORT_CODE': '$code'});
        expect(result.exitCode, exit);
        await fixture.expectNoSecret(result);
      }
    });
  });

  group('show-code', () {
    // Harm: the paper holds the code of nothing, or a server that is not the card's gives one away.
    test("shows the server's own code after its name, and none with another key", () async {
      final fixture = await _Fixture.create();
      final result = await fixture.run(['show-code', ...fixture.server()], typed: '\n');
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final lines = '${result.stderr}'.split('\n');
      expect(lines.first, matches(r'^alpha, \d{4}-\d{2}-\d{2}$'));
      final shown = {
        for (final match in RegExp(r'(\d+)  ([0-9A-Z]{5})').allMatches(lines.skip(1).join('\n')))
          int.parse(match.group(1)!): match.group(2)!,
      };
      expect([for (var number = 1; number <= 13; number++) shown[number]], RecoveryCode.of(_alpha.seed));

      final refused = await fixture.run(['show-code', ...fixture.server(card: _other)], typed: '\n');
      expect(refused.exitCode, Exit.refused);
      expect(refused.stderr, isNot(matches(r'\d  [0-9A-Z]{5}')));
      expect('${refused.stderr}'.trim().split('\n').last, contains('no code was shown'));
    });
  });

  group('bring-identity', () {
    // Harm: the server's import refuses what the paper brought, after everything else was done.
    test('makes of the code what the import reads, and names it on its last line', () async {
      final fixture = await _Fixture.create();
      final result = await fixture.bring(['--code'], typed: _typed(_alpha).toLowerCase());
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final text = await fixture.brought.readAsString();
      final said = BroughtIdentity.read('${result.stdout}'.trim().split('\n').last);
      expect((said.sha256, said.sshHostKey), (sha256.convert(utf8.encode(text)).toString(), _alpha.publicLine));

      // The import's own demands: these names and no other one, a public line, and an unencrypted OpenSSH key file.
      final identity = jsonDecode(text) as Map<String, dynamic>;
      expect(identity.keys, unorderedEquals(['host', 'organization', 'repositories', 'ssh_host_keys']));
      expect((identity['host'], '${identity['repositories']}'), ('alpha', '[]'));
      final organization = identity['organization'] as Map<String, dynamic>;
      final key = (identity['ssh_host_keys'] as List).single as Map<String, dynamic>;
      expect(organization.keys, unorderedEquals(['public', 'private']));
      expect(key.keys, unorderedEquals(['type', 'public', 'private']));
      expect((key['type'], key['public']), ('ed25519', _alpha.publicLine));
      for (final pair in [organization, key]) {
        expect(pair['public'], matches(r'^ssh-ed25519 [A-Za-z0-9+/]+={0,2}$'));
        expect(
          pair['private'],
          matches(
            r'^-----BEGIN OPENSSH PRIVATE KEY-----\n([A-Za-z0-9+/=]{1,76}\n){1,400}-----END OPENSSH PRIVATE KEY-----\n$',
          ),
        );
        expect((await Ed25519Key.read(pair['private'] as String)).publicLine, pair['public']);
      }
      expect(organization['public'], isNot(_alpha.publicLine));
      await fixture.expectNoSecret(result);
    });

    // Harm: a wrong character is found at the end only, or two groups exchanged are not named.
    test('names each group that does not check and asks for it again', () async {
      final fixture = await _Fixture.create();
      final code = RecoveryCode.of(_alpha.seed);
      final wrong = code[2].replaceRange(1, 2, code[2][1] == '7' ? '8' : '7');
      final typed = [code[0], code[1], wrong, code[2], code[4], code[3], code[3], ...code.skip(4)];
      final result = await fixture.bring(['--code'], typed: '${typed.join('\n')}\n');
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final named = RegExp(r'Group (\d+) does not check').allMatches('${result.stderr}').map((each) => each.group(1));
      expect(named, ['3', '4', '5'], reason: 'one wrong character, then two groups exchanged');
    });

    // Harm: a new server is set up as another one, or a stolen place in the file replaces the card's key.
    test('the code or the entry of another server is refused, and nothing reaches the server', () async {
      final fixture = await _Fixture.create();
      await fixture.put(_identity(_other));
      for (final (options, typed) in [
        (['--code'], _typed(_other)),
        (['--code'], '000G4\n'),
        (['--keepassxc', fixture.file], '$_master\n'),
      ]) {
        final result = await fixture.bring(options, typed: typed);
        expect(result.exitCode, Exit.refused);
        expect('${result.stderr}'.trim().split('\n').last, contains('nothing was sent'));
        expect(result.stdout, isEmpty);
      }
      await fixture.put(_identity(_other).replaceAll(_other.publicLine, _alpha.publicLine));
      expect((await fixture.bring(['--keepassxc', fixture.file], typed: '$_master\n')).exitCode, Exit.refused);
      expect(await fixture.sshCalls(), isEmpty);
    });

    // Harm: the kept identity does not arrive as it was kept, or a server that answers with another key gets it.
    test('the kept identity arrives whole, and only on the server of the confirmed key', () async {
      final fixture = await _Fixture.create();
      await fixture.put(_identity(_alpha));
      final options = ['--keepassxc', fixture.file];
      final elsewhere = await fixture.bring(
        options,
        typed: '$_master\n',
        environment: {'SERVER_KEY': _other.publicLine},
      );
      expect(elsewhere.exitCode, Exit.unreachable);
      expect(await fixture.brought.exists(), isFalse);
      final result = await fixture.bring(options, typed: '$_master\n');
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(jsonDecode(await fixture.brought.readAsString()), jsonDecode(_identity(_alpha)));
      expect((await fixture.brought.stat()).modeString(), 'rw-------');
      await fixture.expectNoSecret(result);
    });

    for (final (what, mode, code, left, said) in [
      ('interrupted while it is sent', 'slow', 130, false, 'no identity was left'),
      ('cut off in the middle', 'cut', Exit.unreachable, false, 'may still lie in'),
      ('sent over a connection that is then lost', 'lost', Exit.unreachable, true, 'may still lie in'),
    ]) {
      // Harm: private keys stay on a server that is never set up, and nobody says so.
      test('an identity $what does not stay, or its place is said', () async {
        final fixture = await _Fixture.create();
        final [program, ...arguments] = fixture.bringing(['--code']);
        final child = await Process.start(program, arguments, environment: fixture.environment({'SERVER_MODE': mode}));
        final output = child.stdout.transform(utf8.decoder).join();
        final errors = child.stderr.transform(utf8.decoder).join();
        child.stdin.write(_typed(_alpha));
        if (mode == 'slow') {
          while (!await File('${fixture.folder.path}/installed').exists()) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          expect(await fixture.brought.exists(), isTrue, reason: 'it lies there when the interrupt comes');
          child.kill(ProcessSignal.sigint);
        }
        expect(await child.exitCode, code, reason: await errors);
        expect(await output, isEmpty, reason: 'no last line names an identity');
        expect(await fixture.brought.exists(), left);
        expect(await File('${fixture.brought.path}.part').exists(), isFalse);
        expect((await errors).trim().split('\n').last, contains(said));
        expect(await errors, isNot(contains('OPENSSH')));
      });
    }

    // Harm: one window takes away what another one brought, or a removal goes through a link to another file.
    test('--remove takes the identity of its digest alone', () async {
      final fixture = await _Fixture.create();
      expect((await fixture.remove('0' * 64)).exitCode, 0, reason: 'nothing lies there');
      expect((await fixture.bring(['--code'], typed: _typed(_alpha))).exitCode, 0);
      final digest = sha256.convert(await fixture.brought.readAsBytes()).toString();
      expect((await fixture.remove('0' * 64)).exitCode, 0);
      expect(await fixture.brought.exists(), isTrue);

      final place = Directory(path.dirname(fixture.brought.path));
      await place.rename('${place.path}-real');
      await Link(place.path).create('${place.path}-real');
      final linked = await fixture.remove(digest);
      expect(linked.exitCode, Exit.refused);
      expect(linked.stderr, contains('may still lie in'));
      await Link(place.path).delete();
      await Directory('${place.path}-real').rename(place.path);

      expect((await fixture.remove(digest)).exitCode, 0);
      expect(await fixture.brought.exists(), isFalse);
    });
  });

  // Harm: a terminal that hides the groups makes 65 characters fail, or one that shows the password draws it.
  test('a real terminal shows the answer that is asked for openly and never the password', () async {
    final fixture = await _Fixture.create();
    await fixture.put(_identity(_other));
    final child = await Process.start('/usr/bin/python3', ['-I', '-c', _ptyHarness]);
    child.stdin.writeln(
      jsonEncode({
        'command': [
          _program,
          fixture.cli,
          fixture.ssh,
          'keep-identity',
          ...fixture.server(),
          '--keepassxc',
          fixture.file,
        ],
        'environment': fixture.environment(const {}),
        'answers': [
          ['master password', _master],
          ['Type yes', 'nO'],
        ],
      }),
    );
    await child.stdin.close();
    final out = child.stdout.transform(utf8.decoder).join();
    expect(await child.exitCode, 0);
    final answer = jsonDecode(await out) as Map<String, dynamic>;
    expect((answer['code'], answer['echo']), (Exit.refused, true));
    expect(answer['output'], allOf(contains('nO'), isNot(contains('Schl'))));
  });

  // Harm: a command runs without the card's key and keeps, shows or sends the keys of whatever answers.
  test('each command refuses without what it needs, and repeats no value', () async {
    final fixture = await _Fixture.create();
    final full = <List<String>>[
      ['keep-identity', ...fixture.server(), '--keepassxc', fixture.file],
      ['show-code', ...fixture.server()],
      fixture.bringing(['--code']).skip(3).toList(),
    ];
    for (final command in full) {
      for (var at = 1; at < command.length; at++) {
        if (!command[at].startsWith('--')) continue;
        final without = [...command]..removeRange(at, command[at] == '--code' ? at + 1 : at + 2);
        final said = StringBuffer();
        expect(
          await runHostCommand(without, environment: {'XDG_CONFIG_HOME': '/config'}, errors: said),
          Exit.usage,
          reason: '$without $said',
        );
        expect('$said'.split('\n').first, isNot(contains('ssh-ed25519')));
      }
    }
  });
}

String _typed(Ed25519Key key) => RecoveryCode.of(key.seed).map((group) => '$group\n').join();

/// What `identity export` prints of [host] with the host key [key].
String _identity(Ed25519Key key, {String host = 'alpha', String? more}) => jsonEncode({
  'host': host,
  'organization': {'public': _image.publicLine, 'private': _file(_image)},
  'repositories': const <Object>[],
  'ssh_host_keys': [
    {'type': 'ed25519', 'public': '${key.publicLine} root@$host', 'private': _file(key)},
    if (more != null) {'type': more, 'public': 'ecdsa-sha2-nistp256 AAAA', 'private': 'made anew'},
  ],
});

/// One text for one key, whose file holds a number drawn anew each time.
String _file(Ed25519Key key) => _files.putIfAbsent(key, () => key.privateText);
final _files = <Ed25519Key, String>{};

class _Fixture {
  _Fixture(this.folder);

  final Directory folder;
  String get file => '${folder.path}/secrets.kdbx';
  String get cli => '${folder.path}/apps/keepassxc-cli';
  String get ssh => '${folder.path}/ssh';
  File get brought => File('${folder.path}/server/etc/porelo-host/setup/identity.json');

  static Future<_Fixture> create() async {
    final fixture = _Fixture(await Directory.systemTemp.createTemp('identity-'));
    addTearDown(() => fixture.folder.delete(recursive: true));
    await Directory(path.dirname(fixture.cli)).create();
    await Directory('${fixture.folder.path}/server/etc').create(recursive: true);
    await File(fixture.file).writeAsString('{"groups": [], "entries": {}}');
    await File(fixture.cli).writeAsString(_keepassxcStandIn);
    await File(fixture.ssh).writeAsString(_sshStandIn);
    await fixture.export(_identity(_alpha));
    final chmod = await Process.run('/bin/chmod', [
      '755',
      fixture.folder.path,
      path.dirname(fixture.cli),
      fixture.cli,
      fixture.ssh,
    ]);
    expect(chmod.exitCode, 0, reason: '${chmod.stderr}');
    return fixture;
  }

  /// What the running server answers `identity export` with.
  Future<void> export(String identity) => File('${folder.path}/export').writeAsString('$identity\n');

  /// Lays [identity] into the KeePassXC file as the entry of alpha.
  Future<void> put(String identity) => File(file).writeAsString(
    jsonEncode({
      'groups': ['porelo-host'],
      'entries': {'porelo-host/alpha': identity},
    }),
  );

  Future<Map<String, String>> entries() async =>
      ((jsonDecode(await File(file).readAsString()) as Map)['entries'] as Map).cast<String, String>();

  /// Every start of ssh, with its arguments and environment.
  Future<List<String>> sshCalls() async => [
    for (final call in await _calls())
      if (call.startsWith('ssh ')) call,
  ];

  Future<List<String>> _calls() async {
    final calls = File('${folder.path}/calls');
    return await calls.exists() ? calls.readAsLines() : const [];
  }

  /// No key, code or password in what was said, in an argument or in the environment of a program.
  Future<void> expectNoSecret(ProcessResult result) async {
    final all = '${result.stdout}${result.stderr}${(await _calls()).join('\n')}';
    expect(all, isNot(contains('OPENSSH')));
    expect(all, isNot(contains(_master)));
    expect(all, isNot(contains(_file(_alpha).split('\n')[2])));
    for (final group in RecoveryCode.of(_alpha.seed)) {
      expect(all, isNot(contains(group)));
    }
  }

  List<String> server({Ed25519Key? card}) => [
    '--host-name',
    'alpha',
    '--ssh-config',
    '/config/porelo/ssh/alpha.conf',
    '--card-key',
    (card ?? _alpha).publicLine,
  ];

  Future<ProcessResult> keep({required String typed, Map<String, String> environment = const {}}) =>
      run(['keep-identity', ...server(), '--keepassxc', file], typed: typed, environment: environment);

  List<String> _new() => [
    'bring-identity',
    '--host-name',
    'alpha',
    '--address',
    '192.0.2.7',
    '--host-key',
    _image.publicLine,
    '--public-key',
    _other.publicLine,
  ];

  List<String> bringing(List<String> source) => [
    _program,
    cli,
    ssh,
    ..._new(),
    '--card-key',
    _alpha.publicLine,
    ...source,
  ];

  Future<ProcessResult> bring(
    List<String> source, {
    required String typed,
    Map<String, String> environment = const {},
  }) => run(bringing(source).sublist(3), typed: typed, environment: environment);

  Future<ProcessResult> remove(String digest) => run([..._new(), '--remove', digest], typed: '');

  Map<String, String> environment(Map<String, String> more) => {
    'XDG_CONFIG_HOME': '/config',
    'STAND_IN_FROM': folder.path,
    'SERVER_KEY': _image.publicLine,
    'PYTHONDONTWRITEBYTECODE': '1',
    ...more,
  };

  Future<ProcessResult> run(
    List<String> command, {
    required String typed,
    Map<String, String> environment = const {},
  }) async {
    final child = await Process.start(_program, [cli, ssh, ...command], environment: this.environment(environment));
    final output = child.stdout.transform(utf8.decoder).join();
    final errors = child.stderr.transform(utf8.decoder).join();
    try {
      child.stdin.write(typed);
      await child.stdin.close();
    } on SocketException {
      // It refused before it read; its exit code and words are what the test reads.
    }
    return ProcessResult(child.pid, await child.exitCode, await output, await errors);
  }
}

/// What both stand-ins share: each start is written down with its arguments and environment.
const _standIn = r'''#!/usr/bin/python3
import json, os, re, subprocess, sys, time
root = os.environ['STAND_IN_FROM']
with open(root + '/calls', 'a') as calls:
    calls.write(os.path.basename(sys.argv[0]) + ' ' + json.dumps([sys.argv, dict(os.environ)], ensure_ascii=False) + '\n')
''';

const _keepassxcStandIn =
    _standIn +
    r'''
if sys.argv[1:] == ['--version']: print('2.7.0'); sys.exit(0)
if os.environ.get('ENCODING_OVERRIDE') != 'UTF-8': sys.exit(95)
given = sys.stdin.buffer.read().decode().split('\n')
if given[0] != 'Schlüssel für 5 €': print('Invalid credentials', file=sys.stderr); sys.exit(1)
verb = sys.argv[1]
file = next(x for x in sys.argv if x.endswith('.kdbx'))
kept = json.load(open(file))
entry = sys.argv[-1]
if verb == 'ls':
    for each in [g + '/' for g in kept['groups']] + list(kept['entries']): print(each)
elif verb == 'show':
    print(kept['entries'][entry])
elif verb == 'mkdir':
    if entry in kept['groups']: sys.exit(1)
    kept['groups'].append(entry)
elif verb in ('add', 'edit'):
    if (entry in kept['entries']) != (verb == 'edit') or entry.split('/')[0] not in kept['groups']: sys.exit(1)
    kept['entries'][entry] = given[1]
else: sys.exit(96)
if verb in ('mkdir', 'add', 'edit'):
    with open(file, 'w') as f: json.dump(kept, f)
''';

const _sshStandIn =
    _standIn +
    r'''
command = sys.argv[-1]
if command == 'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host identity export':
    if sys.argv[-2] != 'root@alpha' or 'StrictHostKeyChecking=yes' not in sys.argv: sys.exit(92)
    identity = open(root + '/export').read()
    code = int(os.environ.get('EXPORT_CODE', '0'))
    if code: sys.stderr.write(json.loads(identity)['ssh_host_keys'][0]['private'])
    else: print(identity, end='')
    sys.exit(code)
known = next(re.fullmatch('UserKnownHostsFile="(.*)"', x).group(1) for x in sys.argv if x.startswith('UserKnownHostsFile='))
if open(known).read().split(' ', 1)[1].strip() != os.environ['SERVER_KEY']:
    print('Host key verification failed.', file=sys.stderr); sys.exit(255)
if 'root@192.0.2.7' not in sys.argv: sys.exit(93)
mode = os.environ.get('SERVER_MODE', '')
installs = 'cat >' in command
if mode in ('cut', 'lost') and os.path.exists(root + '/installed'): sys.exit(255)
given = sys.stdin.buffer.read()
if mode == 'cut' and installs: given = given[:len(given) // 2]
stubs = """chown() { :; }
stat() { printf "0:%s" "$(command stat -c %a "$3")"; }
install() { mkdir -p "${@: -1}"; chmod "$7" "${@: -1}"; }
"""
ran = subprocess.run(['bash', '-c', stubs + command.replace('/etc/porelo-host', root + '/server/etc/porelo-host')], input=given)
if installs:
    open(root + '/installed', 'w').close()
    if mode in ('cut', 'lost'): sys.stderr.buffer.write(given); sys.exit(255)
    if mode == 'slow': time.sleep(1)
sys.exit(ran.returncode)
''';

const _ptyHarness = r'''import fcntl, json, os, pty, select, signal, subprocess, sys, termios, time
asked = json.loads(sys.stdin.readline())
master, slave = pty.openpty()
def controlling():
    os.setsid()
    fcntl.ioctl(0, termios.TIOCSCTTY, 0)
child = subprocess.Popen(asked['command'], stdin=slave, stdout=slave, stderr=slave, preexec_fn=controlling,
    env={**os.environ, **asked['environment']})
output, answers, limit = b'', asked['answers'], time.monotonic() + 80
def drain(wait):
    global output
    while select.select([master], [], [], wait)[0]:
        output += os.read(master, 65536); wait = 0
try:
    while child.poll() is None:
        if time.monotonic() > limit: raise RuntimeError('it did not end: ' + repr(output))
        drain(0.02)
        if answers and answers[0][0].encode() in output:
            os.write(master, answers.pop(0)[1].encode() + b'\n')
    drain(0.1)
    print(json.dumps({'code': child.returncode, 'output': output.decode('utf-8', 'replace'),
        'echo': bool(termios.tcgetattr(slave)[3] & termios.ECHO)}))
finally:
    if child.poll() is None: os.killpg(child.pid, signal.SIGKILL); child.wait()
    os.close(master); os.close(slave)
''';
