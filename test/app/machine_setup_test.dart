// Linux only: it runs its stand-ins for ssh as Bash scripts.
@Tags(<String>['linux'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart';

/// Against the real `ssh-keygen`: the pair it makes, and the check that two pasted halves belong
/// together, are only worth as much as the tool that answers them.
void main() {
  late Directory home;
  late MachineSetup setup;

  setUp(() {
    home = Directory.systemTemp.createTempSync('machine-setup-');
    setup = MachineSetup(home: home.path);
  });

  tearDown(() => home.deleteSync(recursive: true));

  int mode(String path) => FileStat.statSync(path).mode & 0x1FF;

  // Harm: an ssh to a machine that stops answering keeps the setup waiting without end.
  test('a machine command that outlives the limit is ended and says what to do', () async {
    final before = MachineSetup.limit;
    MachineSetup.limit = const Duration(milliseconds: 500);
    addTearDown(() => MachineSetup.limit = before);
    final hung = MachineSetup(home: home.path, start: (_, _) => Process.start('sleep', ['30']));
    final started = DateTime.now();
    final live = await hung.asUserLive('alias', 'true', (_) {});
    final quiet = await setup.storeOnTheMachine(['sleep', '30'], 'value');
    expect(DateTime.now().difference(started), lessThan(const Duration(seconds: 10)), reason: 'neither waits 30 s');
    expect(live.exitCode, 124, reason: 'an ended command answers as timeout(1) does');
    expect('${live.stderr}', contains('was ended'), reason: 'the followed run says it was stopped');
    expect(quiet, contains('was ended'), reason: 'the quiet run says it was stopped');
  });

  // Harm: an ssh that ends early, as on a refused login, throws the interface's own broken pipe instead of saying why.
  test('an ssh that ends while the installer is sent answers with its own exit and words', () async {
    final machine = MachineSetup(
      home: home.path,
      start: (executable, arguments) => Process.start('/bin/bash', ['-c', 'echo "Permission denied" >&2; exit 255']),
    );
    final bytes = Uint8List(4 * 1024 * 1024);
    final result = await machine.sendToUser('example', '${home.path}/never', bytes);
    expect(result.exitCode, 255);
    expect('${result.stderr}', contains('Permission denied'));
  });

  // Harm: collecting output only at exit hides the check-to-install transition during a long installation.
  test('a work user command delivers each output line before it finishes', () async {
    late Process child;
    final machine = MachineSetup(
      home: home.path,
      start: (executable, arguments) async {
        child = await Process.start('/bin/bash', ['-c', arguments.last]);
        addTearDown(() => child.kill());
        return child;
      },
    );
    final lines = <String>[];
    const command = r'''printf 'checked\n'; read -r answer; printf '%s\n' "$answer" >&2''';
    final result = await machine.asUserLive('example', command, (line) {
      lines.add(line);
      if (line == 'checked') child.stdin.writeln('installing');
    });
    await child.stdin.close();

    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(lines, ['checked', 'installing']);
    expect(result.stdout, 'checked\n');
    expect(result.stderr, 'installing\n');
  });

  // Harm: Core diagnostics must not expose secrets in the setup transcript.
  test('a card that cannot be read is refused without what was said', () async {
    await expectLater(
      setup.identityFromAgent(() async => throw const FormatException('sensitive-fixture')),
      throwsA(isA<MachineSetupFailed>().having((e) => '$e', 'words', isNot(contains('sensitive-fixture')))),
    );
  });

  group('the Host entry', () {
    Future<String> add({String alias = 'porelo-build', String user = 'agents'}) =>
        setup.addHostEntry(alias: alias, host: '203.0.113.10', user: user, keyFile: '${home.path}/.ssh/porelo-build');

    String config() => File('${home.path}/.ssh/config').readAsStringSync();

    test('a first entry makes the file owner-only and names the work user and the key', () async {
      await add();

      expect(
        config(),
        'Host porelo-build\n    HostName 203.0.113.10\n    User agents\n'
        '    IdentityFile ${home.path}/.ssh/porelo-build\n    IdentitiesOnly yes\n    ForwardAgent no\n',
      );
      expect(mode('${home.path}/.ssh/config'), 0x180);
    });

    test("somebody's own entries are kept, a copy is made first, and the entry is appended", () async {
      Directory('${home.path}/.ssh').createSync();
      File('${home.path}/.ssh/config').writeAsStringSync('Host mine\n    User me\n');

      await add();

      expect(config(), startsWith('Host mine\n    User me\n\nHost porelo-build\n'));
      expect(File('${home.path}/.ssh/config.before-porelo-build').readAsStringSync(), 'Host mine\n    User me\n');
    });

    // Harm: a home whose path holds a blank gives a line ssh refuses, and with it every other host of that file.
    test('a key whose path holds a blank is written as ssh reads it', () async {
      const key = '/home/Max Muster/.ssh/person.pub';
      await setup.addHostEntry(alias: 'porelo-build', host: '203.0.113.10', user: 'agents', keyFile: key);
      final read = Process.runSync('ssh', <String>['-G', '-F', '${home.path}/.ssh/config', 'porelo-build']);
      expect(read.exitCode, 0, reason: '${read.stderr}');
      expect('${read.stdout}', contains('identityfile $key\n'));
      expect(setup.entryWrittenFor('porelo-build')?.keyFile, key);
    });

    // Harm: an entry put first takes the person's settings for every host away from all but one of them.
    test('a pinned entry stands first and leaves what the file said of every host as it was', () async {
      Directory('${home.path}/.ssh').createSync();
      File('${home.path}/.ssh/config').writeAsStringSync('# mine\nServerAliveInterval 7\n\nHost mine\n    User me\n');
      const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      Future<String> addPinned() => setup.addHostEntry(
        alias: 'porelo-build',
        host: '203.0.113.10',
        user: 'agents',
        keyFile: '${home.path}/.ssh/person.pub',
        hostKeys: const [key],
      );
      String read(String host) {
        final ran = Process.runSync('ssh', <String>['-G', '-F', '${home.path}/.ssh/config', host]);
        expect(ran.exitCode, 0, reason: '${ran.stderr}');
        return '${ran.stdout}';
      }

      await addPinned();
      expect(await addPinned(), contains('already has'));
      expect(read('mine'), allOf(contains('serveraliveinterval 7\n'), contains('user me\n')));
      expect(read('another'), contains('serveraliveinterval 7\n'));
      final pin = setup.pinWrittenFor('porelo-build')!;
      expect(pin.address, '203.0.113.10');
      expect(pin.keys, [key]);
      final known = File('${home.path}/.ssh/porelo-build.known_hosts');
      expect(mode(known.path), 0x180);

      await setup.removeHostEntry('porelo-build');
      expect(config(), isNot(contains('porelo-build')));
      expect(known.existsSync(), isFalse);
      expect(read('mine'), allOf(contains('serveraliveinterval 7\n'), contains('user me\n')));
    });

    test('adding it twice changes nothing', () async {
      await add();
      final once = config();

      expect(await add(), contains('already has'));
      expect(config(), once);
    });

    test('an entry of that name that says something else is never overwritten', () async {
      await add();

      await expectLater(add(user: 'somebody-else'), throwsA(isA<MachineSetupFailed>()));
      expect(config(), contains('User agents'));
      expect(config(), isNot(contains('somebody-else')));
    });
  });

  test('every exit the setup script promises is said in words', () {
    expect(MachineSetup.whatTheScriptSaid(0), 'The machine is prepared.');
    expect(MachineSetup.whatTheScriptSaid(3), contains('What it installed before it stopped stays'));
    expect(MachineSetup.whatTheScriptSaid(4), contains('root'));
    expect(MachineSetup.whatTheScriptSaid(5), contains('not usable'));
    expect(MachineSetup.whatTheScriptSaid(9), contains('9'));
  });
}
