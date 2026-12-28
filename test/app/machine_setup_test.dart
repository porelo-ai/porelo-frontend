// Linux only: it runs its stand-ins for ssh as Bash scripts.
@Tags(<String>['linux'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart';
import 'package:porelo_frontend/src/app/product.dart';
import 'package:porelo_frontend/src/app/setup_run.dart';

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

  test('a failed root login says what ssh said', () async {
    final failing = MachineSetup(
      home: home.path,
      run: (command, {input}) async => ProcessResult(0, 255, '', 'root@203.0.113.10: Permission denied (publickey).'),
    );

    expect(await failing.loginAsRoot('203.0.113.10', '/k'), contains('Permission denied'));
  });

  // Harm: Core diagnostics must not expose secrets in the setup transcript.
  test('a card that cannot be read is refused without what was said', () async {
    await expectLater(
      setup.identityFromAgent(() async => throw const FormatException('sensitive-fixture')),
      throwsA(isA<MachineSetupFailed>().having((e) => '$e', 'words', isNot(contains('sensitive-fixture')))),
    );
  });

  group('the setup script fetched', () {
    late Directory bin;

    // The repository as the machine's curl reads it: an index of two snapshots, and one script for each version.
    setUp(() {
      bin = Directory('${home.path}/bin')..createSync();
      File('${bin.path}/curl').writeAsStringSync(r'''#!/bin/bash
case "$2" in
*/dists/snapshots/*/Packages) printf 'Package: %s\nVersion: %s\n\n' porelo '0.5.2~snapshot.9' porelo '0.5.2~snapshot.10' porelo-client 9 ;;
*/porelo-setup-0.5.2~snapshot.10.sh | */porelo-setup-latest.sh)
  echo "# ${2##*/}"
  echo 'case "$*" in *--list*) echo progress >&2; echo "{\"packages\":[{\"name\":\"porelo-agent-pi\"}]}" ;; esac' ;;
*) exit 22 ;;
esac
''');
      Process.runSync('chmod', <String>['+x', '${bin.path}/curl']);
    });

    ProcessResult ran(String script) => Process.runSync(
      'bash',
      <String>['-c', script.replaceAll('/root', home.path)],
      environment: <String, String>{'PATH': '${bin.path}:/usr/bin:/bin'},
    );

    // Harm: a line of the wizard's own before the script's JSON, so what a new machine can install is never read.
    test('answers its list alone on standard output, and is shown with its digest', () {
      final listed = ran(MachineSetup.listInstallable());
      expect(MachineSetup.installableIn('${listed.stdout}').single.name, 'porelo-agent-pi', reason: '${listed.stderr}');
      expect(MachineSetup.digestIn('${ran(MachineSetup.show('agent', const <String>[])).stdout}'), isNotNull);
    });

    // Harm: an index that broke off names an older version, whose script does not fit the packages installed.
    test('is not guessed from an index that broke off', () {
      final whole = File('${bin.path}/curl').readAsStringSync();
      File('${bin.path}/curl')
          .writeAsStringSync(whole.replaceFirst('porelo-client 9 ;;', 'porelo-client 9; exit 18 ;;'));
      expect(ran(MachineSetup.fetch(snapshots: true)).exitCode, 18);
      expect(File('${home.path}/porelo-setup.sh').existsSync(), isFalse);
    });

    // Harm: the last release's script refuses a machine for a program the packages it installs no longer need.
    test('is the one of the version it installs', () {
      String fetched({required bool snapshots}) {
        final result = ran(MachineSetup.fetch(snapshots: snapshots));
        expect(result.exitCode, 0, reason: '${result.stderr}');
        return File('${home.path}/porelo-setup.sh').readAsLinesSync().first;
      }

      expect(fetched(snapshots: true), '# porelo-setup-0.5.2~snapshot.10.sh');
      expect(fetched(snapshots: false), '# porelo-setup-latest.sh');
    });
  });

  // Harm: a window of the snapshots sets up the released Porelo, whose daemon does not speak with it.
  test('every line of the setup script takes Porelo from the channel of the window', () {
    const none = <String>[];
    for (final line in <String>[
      MachineSetup.listInstallable(),
      MachineSetup.show('agent', none),
      MachineSetup.prepare('agent', none, digest: 'a' * 64),
    ]) {
      expect(line.contains(' --distribution snapshots'), windowTakesSnapshots(), reason: line);
    }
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

  test('allowing the key names the user in every command and appends it only once', () {
    final script = MachineSetup.authorize('agents', 'ssh-ed25519 AAAA laptop');

    expect(script, contains('-o "\$user" -g "\$user"'));
    expect(script, contains('grep -qxF "\$key"'));
    expect(script, startsWith('set -e'));
  });

  test('a key whose comment holds a quote reaches root exactly as it is', () async {
    // The comment is a machine name somebody typed; "Alice's box" once broke the root script.
    const key = "ssh-ed25519 AAAA Alice's box'; touch /tmp/porelo-pwned; '";
    final lines = MachineSetup.authorize("o'brien", key).split('\n').take(3).join('\n');

    final ran = await Process.run('bash', <String>['-c', '$lines\nprintf "%s\\n" "\$user" "\$key"']);

    expect(ran.exitCode, 0, reason: ran.stderr as String);
    expect(ran.stdout, "o'brien\n$key\n");
  });

  group('what a machine could install', () {
    test('every field is read, and a missing one reads as nothing rather than failing', () {
      final packages = MachineSetup.installableIn(
        '{"packages": ['
        '{"name": "porelo-agent-claude", "kind": "agent", "description": "Claude Code", '
        '"installed": true, "version": "1.0"}, {"name": "porelo-agent-omp"}]}',
      );

      expect(packages.map((each) => each.name), <String>['porelo-agent-claude', 'porelo-agent-omp']);
      expect(packages.first.kind, 'agent');
      expect(packages.first.installed, isTrue);
      expect(packages.first.version, '1.0');
      expect(packages.last.installed, isFalse);
      expect(packages.last.description, isEmpty);
    });

    test('a name that could not be a package never reaches a root command line', () {
      final packages = MachineSetup.installableIn(
        '{"packages": ['
        '{"name": "x\'; echo marker #"}, {"name": "Upper"}, {"name": "ok-1.0+b"}]}',
      );

      expect(packages.map((each) => each.name), <String>['ok-1.0+b']);
    });

    // Verbatim what Porelo measured on the Ubuntu VM (e582250): the
    // transport package, found because it declares Provides: porelo-transport.
    test("the script's own answer, as measured on a real machine, is read", () {
      final packages = MachineSetup.installableIn(
        '{"packages":[{"name":"porelo-message-transport-local",'
        '"kind":"transport","description":"Carries agent messages between mailboxes on one machine",'
        '"installed":true,"version":"1.0.0~snapshot.0+local.20260918T100444"}]}',
      );

      expect(packages.single.name, 'porelo-message-transport-local');
      expect(packages.single.kind, 'transport');
      expect(packages.single.installed, isTrue);
      expect(packages.single.version, '1.0.0~snapshot.0+local.20260918T100444');
    });

    test('a shape this build does not read is said, not guessed at', () {
      expect(() => MachineSetup.installableIn('{"items": []}'), throwsA(isA<MachineSetupFailed>()));
    });

    test('the choice is carried into both showing and running, the same way', () {
      expect(
        MachineSetup.show('agents', <String>['porelo-agent-claude']),
        contains("--user agents --with porelo-agent-claude --distribution snapshots --show"),
      );
      expect(
        MachineSetup.prepare('agents', <String>[
          'porelo-agent-claude',
        ], digest: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
        endsWith("\nbash /root/porelo-setup.sh --user agents --with porelo-agent-claude --distribution snapshots\n"),
      );
    });

    test('only the script shown runs: its SHA-256 is checked first', () {
      final shown = MachineSetup.digestIn(
        'The script shown has the SHA-256 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.\nuseradd agents',
      );
      expect(shown, 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');
      final script = MachineSetup.prepare('agents', <String>[], digest: shown!);
      expect(
        script,
        startsWith(
          "printf '%s  %s\\n' 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' /root/porelo-setup.sh | sha256sum -c --status",
        ),
      );
      expect(script, contains('exit ${MachineSetup.notTheScriptShown}'));
      expect(() => MachineSetup.prepare('agents', <String>[], digest: ''), throwsA(isA<MachineSetupFailed>()));
    });

    test('nothing but a user name and package names reaches root, whatever a kept draft held', () {
      expect(() => MachineSetup.show("agents'; echo marker #", <String>[]), throwsA(isA<MachineSetupFailed>()));
      expect(() => MachineSetup.show('agents', <String>["x'; id #"]), throwsA(isA<MachineSetupFailed>()));
      expect(
        SetupRun.fromStored(<String, Object?>{'name': 'box', 'workUser': "agents'; id #"}, setup: MachineSetup()),
        isNull,
      );
    });
  });

  group('the keys already in ~/.ssh', () {});
}
