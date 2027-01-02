// Linux: runs the command with executable stand-ins for keepassxc-cli and ssh, under a pty where echo matters.
@Tags(['linux'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

/// What no output, argument or file may hold, put together here so that no line of this file is one.
final _token = ['fixture', 'token', '1'].join('-');
final _encoded = base64.encode(utf8.encode(_token));

/// An umlaut and a sign beyond Latin-1: what a wrong encoding on the way to KeePassXC breaks.
const _master = 'Schlüssel für 5 €';

/// The command with its stand-ins, compiled once, as each run from source takes seconds.
late final String _program;

void main() {
  setUpAll(() async {
    final folder = await Directory.systemTemp.createTemp('give-token-program-');
    addTearDown(() => folder.delete(recursive: true));
    _program = '${folder.path}/give-token';
    final dart = path.join(path.dirname(Platform.resolvedExecutable), 'dart');
    final compiled = await Process.run(dart, [
      'compile',
      'exe',
      '-o',
      _program,
      'test/support/give_token_process.dart',
    ]);
    expect(compiled.exitCode, 0, reason: '${compiled.stdout}${compiled.stderr}');
  });

  group('the sources', () {
    for (final (what, options, typed) in [
      ('typed', ['--typed', 'GitHub'], '$_token\n'),
      ('from the variable', ['--variable', 'CENTRAL_FIXTURE'], ''),
      ('from a KeePassXC file', null, '$_master\n'),
    ]) {
      for (final code in [0, 65, 255]) {
        // Harm: the host gets another line than the token, or the token is drawn, stands on a command line or in a file.
        test('a token $what goes to org refresh as one line and nowhere else, for exit $code', () async {
          final fixture = await _Fixture.create();
          final before = await fixture.files();
          final result = await fixture.run(
            options: options,
            typed: typed,
            environment: {'SSH_CODE': '$code', 'CENTRAL_FIXTURE': what == 'from the variable' ? _token : 'other'},
          );
          expect(result.exitCode, code, reason: '${result.stdout} ${result.stderr}');
          final text = '${result.stdout}${result.stderr}';
          expect(text, contains('host answer'));
          expect('got [redacted]'.allMatches(text), hasLength(4), reason: 'both forms, on both streams');
          expect(text, isNot(contains(_token)));
          expect(text, isNot(contains(_encoded.replaceAll('=', ''))));
          expect(text, isNot(contains(_master)));
          expect(await fixture.files(), before, reason: 'nothing is written on this computer');
        });
      }
    }

    // Harm: a mistyped master password ends the hand-over, or a wrong one is drawn with KeePassXC's own words.
    test('one wrong master password is asked again, and is not drawn', () async {
      final fixture = await _Fixture.create();
      final result = await fixture.run(typed: 'wrong-one\n$_master\n');
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect('The master password'.allMatches('${result.stderr}'), hasLength(2));
      expect('${result.stdout}${result.stderr}', isNot(contains('wrong-one')));
    });

    // Harm: a password with a tab inside or a space at its end is drawn, as KeePassXC's words are cleaned before it is
    // cut out of them, or as KeePassXC cleaned it itself.
    for (final wrong in ['wrong\tone ', ' wrong-one\t']) {
      test('the wrong master password ${jsonEncode(wrong)} is not drawn in any form', () async {
        final fixture = await _Fixture.create();
        final result = await fixture.run(typed: '$wrong\n$_master\n');
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(result.stderr, contains('[redacted]'));
        expect('${result.stdout}${result.stderr}', isNot(contains('wrong')));
      });
    }

    // Harm: the token goes to another account or verb than the one that waits for it, or an unpinned host.
    test('the command holds public values only, and porelo-host reads them back', () {
      final request = GiveTokenRequest(
        hostName: 'alpha',
        config: '/config/porelo/ssh/alpha.conf',
        token: SecretsFile('/home/ü/my secrets.kdbx', windows: false),
        environment: {'XDG_CONFIG_HOME': '/config'},
        windows: false,
      );
      final [verb, ...options] = request.arguments;
      final read = GiveTokenRequest.parse(options, environment: {'XDG_CONFIG_HOME': '/config'}, windows: false);
      expect(verb, 'give-token');
      expect((read.hostName, read.config), ('alpha', '/config/porelo/ssh/alpha.conf'));
      expect((read.token as SecretsFile).file, '/home/ü/my secrets.kdbx');
    });

    // Harm: a config beside the pinned one lets another host take the token; a person's typing mistake repeats a secret.
    test('a config elsewhere, two sources and an unknown option are refused without repeating a value', () {
      GiveTokenRequest parse(List<String> options) =>
          GiveTokenRequest.parse(options, environment: {'XDG_CONFIG_HOME': '/config'}, windows: false);
      const host = ['--host-name', 'alpha', '--ssh-config', '/config/porelo/ssh/alpha.conf'];
      expect(
        () => parse(['--host-name', 'alpha', '--ssh-config', '/elsewhere/alpha.conf', '--typed', 'GitHub']),
        throwsA(isA<HostFilesRefused>()),
      );
      for (final options in [
        [...host],
        [...host, '--typed', 'GitHub', '--variable', 'CENTRAL_FIXTURE'],
        [...host, '--typed', 'GitHub', '--typed', 'Forgejo'],
        [...host, '--token', _token],
        [...host, _token],
      ]) {
        expect(
          () => parse(options),
          throwsA(isA<FormatException>().having((error) => '$error', 'words', isNot(contains(_token)))),
        );
      }
    });
  });

  group('nothing is sent', () {
    for (final (mode, typed, asked) in [
      ('missing-entry', '$_master\n', 1),
      ('empty', '$_master\n', 1),
      ('multiline', '$_master\n', 1),
      ('read-error', '$_master\n', 1),
      ('crash', '$_master\n', 1),
      ('', 'a\nb\nc\n$_master\n', 3),
      ('', '\n$_master\n', 1),
      ('', _master, 1),
      ('', '', 1),
      ('no-start', '$_master\n', 0),
    ]) {
      // Harm: a refusal here still starts ssh, asks without end or for a KeePassXC that cannot start, or draws a secret.
      test('for "$mode" and ${jsonEncode(typed)} typed', () async {
        final fixture = await _Fixture.create();
        final result = await fixture.run(typed: typed, environment: {'KEEPASSXC_MODE': mode});
        expect(result.exitCode, Exit.refused, reason: '${result.stderr}');
        expect(result.stdout, isNot(contains('ssh started')));
        expect(result.stderr, contains('nothing was sent'));
        expect('The master password'.allMatches('${result.stderr}'), hasLength(asked));
        expect('${result.stdout}${result.stderr}', isNot(contains(_token)));
        expect('${result.stdout}${result.stderr}', isNot(contains(_master)));
      });
    }

    for (final (what, options, value) in [
      ('variable is empty', ['--variable', 'CENTRAL_FIXTURE'], ''),
      ('variable holds two lines', ['--variable', 'CENTRAL_FIXTURE'], 'one\ntwo'),
      ('typed token is empty', ['--typed', 'GitHub'], '\n'),
      ('typed token has no line end', ['--typed', 'GitHub'], 'half'),
      ('typed token holds a space', ['--typed', 'GitHub'], 'one two\n'),
    ]) {
      // Harm: ssh starts and the host waits on a token that never comes, or takes half of one.
      test('where the $what', () async {
        final fixture = await _Fixture.create();
        final result = await fixture.run(options: options, typed: value, environment: {'CENTRAL_FIXTURE': value});
        expect(result.exitCode, Exit.refused);
        expect(result.stdout, isNot(contains('ssh started')));
        expect(result.stderr, contains('nothing was sent'));
      });
    }

    for (final (what, prepare, words) in [
      ('is missing', (_Fixture fixture) => File(fixture.cli).delete(), 'is not at'),
      (
        'lies in a folder others may write',
        (_Fixture fixture) => Process.run('/bin/chmod', ['777', path.dirname(fixture.cli)]),
        '/apps may be written by others',
      ),
      (
        'lies behind a link',
        (_Fixture fixture) async {
          final folder = Directory(path.dirname(fixture.cli));
          await folder.rename('${folder.path}-real');
          await Link(folder.path).create('${folder.path}-real');
        },
        '/apps is a link',
      ),
    ]) {
      // Harm: the master password is typed into a program somebody else put there, or for none at all.
      test('and no password asked where keepassxc-cli $what', () async {
        final fixture = await _Fixture.create();
        await prepare(fixture);
        final result = await fixture.run(typed: '$_master\n');
        expect(result.exitCode, Exit.refused);
        expect(result.stderr, allOf(contains(words), contains('nothing was sent')));
        expect(result.stderr, isNot(contains('The master password')));
        expect(result.stdout, isNot(contains('ssh started')));
      });
    }
  });

  for (final (action, code) in [
    ('phases', 0),
    ('EOF', Exit.refused),
    ('INT', 130),
    ('TERM', 143),
    ('HUP', 129),
    ('INT-ssh', 130),
    ('INT-deaf-ssh', 130),
    ('INT-killed-first-ssh', 130),
    ('INT-255-first-ssh', 130),
  ]) {
    // Harm: the terminal draws the password or what is typed while KeePassXC and ssh run, or stays without echo; or an
    // interrupt that ends ssh first does not say that the token was already sent.
    test('a real terminal draws no input and has its echo back for $action', () async {
      final fixture = await _Fixture.create();
      final child = await Process.start('/usr/bin/python3', ['-I', '-c', _ptyHarness, action]);
      child.stdin.writeln(
        jsonEncode({
          'command': fixture.command(),
          'master': _master,
          'go': fixture.go,
          'environment': fixture.environment({
            'WAITS': action == 'phases' || action.endsWith('ssh') ? '1' : '',
            'DEAF': action == 'INT-deaf-ssh' ? '1' : '',
            'ENDS_255': action == 'INT-255-first-ssh' ? '1' : '',
            // So long that a slow machine's signal still comes within the wait for it.
            'STAND_IN_LIMITS': action.endsWith('-first-ssh') ? 'machines=100' : '',
          }),
        }),
      );
      await child.stdin.close();
      final out = child.stdout.transform(utf8.decoder).join();
      final err = child.stderr.transform(utf8.decoder).join();
      expect(await child.exitCode, 0, reason: await err);
      final answer = jsonDecode(await out) as Map<String, dynamic>;
      final shown = answer['output'] as String;
      expect(answer['code'], code, reason: shown);
      expect(answer['echoChecks'], allOf(isNotEmpty, everyElement(false)), reason: 'no phase may echo');
      expect(answer['restored'], isTrue);
      expect(shown, isNot(contains('Schl')));
      expect(shown, isNot(contains('unexpected typed input')));
      if (action == 'phases') expect(answer['phases'], ['prompt', 'unlock', 'ssh']);
      if (action.endsWith('ssh')) {
        expect(shown, contains('Interrupted after the token was sent'));
        expect(answer['sshAlive'], isFalse, reason: 'it holds the token');
      }
      if (!action.endsWith('ssh') && action != 'phases') expect(shown, isNot(contains('ssh started')));
    });
  }
}

class _Fixture {
  _Fixture(this.folder);

  final Directory folder;
  String get file => '${folder.path}/secrets.kdbx';
  String get cli => '${folder.path}/apps/keepassxc-cli';
  String get ssh => '${folder.path}/ssh';
  String get go => '${folder.path}/go';

  static Future<_Fixture> create() async {
    final fixture = _Fixture(await Directory.systemTemp.createTemp('give-token-'));
    addTearDown(() => fixture.folder.delete(recursive: true));
    await Directory(path.dirname(fixture.cli)).create();
    await Directory(fixture.go).create();
    await File(fixture.file).writeAsString('encrypted file placeholder');
    await File(fixture.cli).writeAsString(_keepassxcStandIn);
    await File(fixture.ssh).writeAsString(_sshStandIn);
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

  /// Every file below, with its bytes.
  Future<Map<String, String>> files() async => {
    await for (final entity in folder.list(recursive: true))
      if (entity is File) entity.path: base64.encode(await entity.readAsBytes()),
  };

  List<String> command([List<String>? options]) => [
    _program,
    cli,
    ssh,
    'give-token',
    '--host-name',
    'alpha',
    '--ssh-config',
    '/config/porelo/ssh/alpha.conf',
    ...options ?? ['--keepassxc', file],
  ];

  Map<String, String> environment(Map<String, String> more) => {
    'XDG_CONFIG_HOME': '/config',
    'STAND_IN_FROM': folder.path,
    'STAND_IN_TOKEN': utf8.encode(_token).join(','),
    'STAND_IN_MASTER': utf8.encode(_master).join(','),
    'STAND_IN_GO': go,
    'PYTHONDONTWRITEBYTECODE': '1',
    ...more,
  };

  Future<ProcessResult> run({
    List<String>? options,
    required String typed,
    Map<String, String> environment = const {},
  }) async {
    final [program, ...arguments] = command(options);
    final child = await Process.start(program, arguments, environment: this.environment(environment));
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

/// What both stand-ins share: the secrets as bytes, no secret in the arguments or the environment, and a wait until the
/// terminal's test has looked at the echo.
const _standIn = r'''#!/usr/bin/python3
import base64, os, sys, time
def secret(name): return bytes(int(x) for x in os.environ[name].split(','))
token, master = secret('STAND_IN_TOKEN'), secret('STAND_IN_MASTER')
encoded = base64.b64encode(token)
for held in [os.fsencode(x) for x in sys.argv + list(os.environ.values())]:
    if token in held or encoded in held or master in held: sys.exit(90)
def phase(name):
    if not os.environ.get('WAITS'): return
    tty = os.open('/dev/tty', os.O_WRONLY)
    os.write(tty, (name + '\n').encode()); os.close(tty)
    limit = time.monotonic() + 60
    while not os.path.exists(os.environ['STAND_IN_GO'] + '/' + name.split()[0]):
        if time.monotonic() > limit: sys.exit(94)
        time.sleep(0.02)
''';

const _keepassxcStandIn =
    _standIn +
    r'''
mode = os.environ.get('KEEPASSXC_MODE', '')
if sys.argv[1:] == ['--version']:
    if mode == 'no-start': sys.exit(127)
    print('2.7.0'); sys.exit(0)
if os.environ.get('ENCODING_OVERRIDE') != 'UTF-8': sys.exit(95)
given = sys.stdin.buffer.read()
if mode == 'crash': sys.exit(3)
if given != master + b'\n':
    sys.stderr.buffer.write(b'Invalid credentials were provided: ' + given)
    sys.stderr.buffer.write(b'cleaned: ' + given.replace(b'\t', b'').strip() + b'\n')
    sys.exit(1)
if sys.argv[1] == 'ls':
    phase('unlock phase')
    print('Internet/forge-central-token' if mode == 'missing-entry' else 'other\nforge-central-token')
    sys.exit(0)
if sys.argv[1:5] != ['show', '-s', '-a', 'password'] or sys.argv[-1] != 'forge-central-token' or mode == 'read-error':
    sys.exit(1)
sys.stdout.buffer.write({'multiline': token + b'\nsecond', 'empty': b''}.get(mode, token) + b'\n')
''';

const _sshStandIn =
    _standIn +
    r'''
print('ssh started', flush=True)
if os.environ.get('DEAF'):
    import signal
    for name in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP): signal.signal(name, signal.SIG_IGN)
if os.environ.get('ENDS_255'):
    import signal
    signal.signal(signal.SIGINT, lambda *_: os._exit(255))
if os.environ.get('WAITS'):
    with open(os.environ['STAND_IN_GO'] + '/ssh-pid', 'w') as held: held.write(str(os.getpid()))
required = ['BatchMode=yes', 'StrictHostKeyChecking=yes', 'ForwardAgent=no', 'ProxyCommand=none', 'ControlPath=none',
    'ControlMaster=no', 'UserKnownHostsFile="/config/porelo/ssh/alpha.conf.known_hosts"', 'GlobalKnownHostsFile=none',
    'KnownHostsCommand=none', 'VerifyHostKeyDNS=no', 'UpdateHostKeys=no', 'IdentitiesOnly=yes', 'ForwardX11=no']
if any(option not in sys.argv for option in required): sys.exit(91)
if ['-T', '--', 'root@alpha', 'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host org refresh'] != sys.argv[-4:]: sys.exit(92)
given = sys.stdin.buffer.read()
if given != token + b'\n': sys.exit(93)
phase('ssh phase')
for stream in (sys.stdout.buffer, sys.stderr.buffer):
    for form in (token, encoded):
        stream.write(b'got ' + form[:5]); stream.flush()
        time.sleep(0.05)
        stream.write(form[5:] + b' whole\r\n'); stream.flush()
print('host answer')
sys.exit(int(os.environ.get('SSH_CODE', '0')))
''';

const _ptyHarness = r'''import fcntl, json, os, pty, select, signal, subprocess, sys, termios, time
asked = json.loads(sys.stdin.readline())
action = sys.argv[1]
master, slave = pty.openpty()
def controlling():
    os.setsid()
    fcntl.ioctl(0, termios.TIOCSCTTY, 0)
child = subprocess.Popen(asked['command'], stdin=slave, stdout=slave, stderr=slave, preexec_fn=controlling,
    env={**os.environ, **asked['environment']})
def echoes(): return bool(termios.tcgetattr(slave)[3] & termios.ECHO)
checks, phases, output = [], [], b''
waiting = [('prompt', b'master password'), ('unlock', b'unlock phase'), ('ssh', b'ssh phase')]
limit = time.monotonic() + 80
def drain(wait):
    global output
    while select.select([master], [], [], wait)[0]:
        output += os.read(master, 65536); wait = 0
try:
    while child.poll() is None:
        if time.monotonic() > limit: raise RuntimeError('it did not end: ' + repr(output))
        drain(0.02)
        if waiting and waiting[0][1] in output:
            name = waiting.pop(0)[0]
            phases.append(name); checks.append(echoes())
            if name == 'prompt':
                if action == 'EOF': os.write(master, b'\x04')
                elif action == 'INT': os.write(master, b'\x03')
                elif action in ('TERM', 'HUP'): os.kill(child.pid, getattr(signal, 'SIG' + action))
                else: os.write(master, asked['master'].encode() + b'\n')
            elif name == 'ssh' and action.endswith('-first-ssh'):
                # The order a busy machine can bring about: ssh's end is heard before the command's own signal.
                ssh = int(open(asked['go'] + '/ssh-pid').read())
                os.kill(ssh, signal.SIGINT)
                while os.path.exists('/proc/%d' % ssh):
                    if time.monotonic() > limit: raise RuntimeError('ssh did not end')
                    time.sleep(0.02)
                time.sleep(0.2)
                os.kill(child.pid, signal.SIGINT)
            elif name == 'ssh' and action.startswith('INT-'): os.write(master, b'\x03')
            else:
                os.write(master, b'unexpected typed input\n')
                open(asked['go'] + '/' + name, 'w').close()
    alive = False
    if action.endswith('ssh'):
        pid = int(open(asked['go'] + '/ssh-pid').read())
        try: os.kill(pid, 0); alive = True
        except ProcessLookupError: pass
        if alive: os.kill(pid, signal.SIGKILL)
    drain(0.1)
    print(json.dumps({'echoChecks': checks, 'phases': phases, 'restored': echoes(), 'code': child.returncode, 'sshAlive': alive,
        'output': output.decode('utf-8', 'replace')}))
finally:
    if child.poll() is None: os.killpg(child.pid, signal.SIGKILL); child.wait()
    os.close(master); os.close(slave)
''';
