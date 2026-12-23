import 'dart:io';
import 'dart:convert';

import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

import '../bin/porelo_host.dart' as cli;

void main() {
  // Harm: a name read another way would leave the token kept earlier in the store, or remove another entry.
  test('forge entries share the normalized host name and scaleway keeps its own entry', () {
    expect(providerKeyName('Git.Example.org'), 'porelo-forge-token:git.example.org');
    expect(providerKeyName('scaleway'), 'porelo-host/scaleway');
    for (final host in [
      'https://github.com',
      'github.com/other',
      'github.com\n',
      'user@github.com',
      'github.com:443',
      '-github.com',
      'github..com',
      'a.${'b' * 64}',
      '${'a.' * 127}b',
    ]) {
      expect(
        () => providerKeyName(host),
        throwsFormatException,
        reason: 'a public host name cannot carry shell syntax or an arbitrary store key',
      );
    }
  });

  // Harm: echoing a key exposes it in the terminal transcript and screen captures.
  test(
    'the key prompt reads from its terminal with echo disabled and restores echo',
    () async {
      final result = await Process.run('python3', [
        '-c',
        r'''import errno, json, os, pty, select, subprocess, sys, termios, time
master, slave = pty.openpty()
process = subprocess.Popen(sys.argv[1:], stdin=slave, stdout=slave, stderr=slave)
transcript = b''
echo = None
deadline = time.monotonic() + 110
try:
    while process.poll() is None:
        if time.monotonic() > deadline:
            raise RuntimeError('the key prompt did not finish')
        if not select.select([master], [], [], .1)[0]:
            continue
        transcript += os.read(master, 4096)
        if echo is None and b'Token for scaleway: ' in transcript:
            echo = bool(termios.tcgetattr(slave)[3] & termios.ECHO)
            os.write(master, b'\n')
    print(json.dumps({'echo': echo, 'restored': bool(termios.tcgetattr(slave)[3] & termios.ECHO), 'exit': process.returncode}))
finally:
    if process.poll() is None:
        process.kill()
    process.wait()
    os.close(master)
    os.close(slave)
''',
        Platform.resolvedExecutable,
        'bin/porelo_host.dart',
        'key',
        'set',
        'scaleway',
      ]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final terminal = jsonDecode(result.stdout as String) as Map<String, dynamic>;
      expect(terminal['echo'], isFalse);
      expect(terminal['restored'], isTrue);
      expect(terminal['exit'], 65, reason: 'an empty terminal answer is refused without opening the store');
      // Starting the command compiles it, which took over 15 s on a runner of 4 CPUs among the other tests.
    },
    timeout: const Timeout(Duration(minutes: 2)),
    skip: !Platform.isLinux ? 'Terminal echo requires Linux PTYs.' : false,
  );

  // Harm: piped input can route a secret through an interface instead of its terminal.
  test('setting a key refuses redirected standard input before opening the store', () async {
    final process = await Process.start(Platform.resolvedExecutable, [
      'bin/porelo_host.dart',
      'key',
      'set',
      'scaleway',
    ]);
    await process.stdin.close();
    final output = process.stdout.transform(const SystemEncoding().decoder).join();
    final errors = await process.stderr.transform(const SystemEncoding().decoder).join();
    expect(await process.exitCode, 64, reason: errors);
    expect(errors, contains('terminal'), reason: 'a prompt on a terminal is the only input channel');
    expect(await output, isEmpty);
  });

  // Harm: an argument value would expose a key through process listings.
  test('setting a key refuses an argument value without repeating it', () async {
    final result = await Process.run(Platform.resolvedExecutable, [
      'bin/porelo_host.dart',
      'key',
      'set',
      'scaleway',
      'fixture-secret',
    ]);
    expect(result.exitCode, 64);
    expect('${result.stdout}${result.stderr}', isNot(contains('fixture-secret')));
  });

  // Harm: a forge token taken in here again would lie on this computer beside the machines' own, where nothing uses it.
  test('no forge token is taken in: key set and key sign-in for a forge are refused before anything is read', () async {
    for (final arguments in [
      ['set', 'git.example.org'],
      ['sign-in', 'git.example.org'],
      ['check', 'git.example.org'],
    ]) {
      final store = _Store({'porelo-forge-token:git.example.org': 'kept-before'});
      var asked = false;
      final errors = StringBuffer();
      final code = await cli.runKeyCommand(
        arguments,
        openStore: () => store,
        readKey: () {
          asked = true;
          return 'fixture-secret';
        },
        output: StringBuffer(),
        errors: errors,
      );
      expect(code, 64, reason: '$arguments: $errors');
      expect(asked, isFalse, reason: '$arguments asks for no token');
      expect(store.values, {'porelo-forge-token:git.example.org': 'kept-before'}, reason: '$arguments');
    }
  });

  // Harm: a person could not remove a token kept earlier, or lost another entry with it.
  test('key forget removes exactly the entry of the forge named', () async {
    final store = _Store({
      'porelo-forge-token:git.example.org': 'one',
      'porelo-forge-token:github.com': 'two',
      'porelo-host/scaleway': 'three',
    });
    final errors = StringBuffer();
    final code = await cli.runKeyCommand(['forget', 'Git.Example.org'], openStore: () => store, errors: errors);
    expect(code, 0, reason: '$errors');
    expect(store.values, {'porelo-forge-token:github.com': 'two', 'porelo-host/scaleway': 'three'});
    expect('$errors', isNot(contains('one')), reason: 'the value is never said');
  });
}

/// The system's store as a map.
class _Store implements SecretStore {
  _Store(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String name) async => values[name];

  @override
  Future<void> write(String name, String value) async => values[name] = value;

  @override
  Future<void> remove(String name) async => values.remove(name);

  @override
  Future<void> close() async {}
}
