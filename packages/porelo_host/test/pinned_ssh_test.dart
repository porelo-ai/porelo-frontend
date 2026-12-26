import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

import 'support/kept_out_config.dart';
import 'support/pinned_ssh.dart';
import 'server_contract_test.dart' show sshKey;

void main() {
  // Harm: preparation could use a disk key, forward the agent, or corrupt the collection in transit.
  test('given preparation uses the pinned agent-only SSH policy and streams binary bytes', () async {
    final directory = await Directory.systemTemp.createTemp('agent-ssh-');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}/collection.tar.gz');
    final received = File('${directory.path}/received');
    await source.writeAsBytes([0, 128, 255, 10]);
    final receiver = File('${directory.path}/receive.dart');
    await receiver.writeAsString(
      "import 'dart:io'; Future<void> main(List<String> args) async {"
      "final bytes = await stdin.expand((chunk) => chunk).toList();"
      "await File(args.single).writeAsBytes(bytes); }",
    );
    final commands = <List<String>>[];
    final remote = OpenSsh(
      knownHosts: File('${directory.path}/known_hosts'),
      identity: '',
      agentOnly: true,
      agentPublicKey: sshKey,
      start: (program, args) async {
        commands.add([program, ...args]);
        final identity = File(args[args.indexOf('-i') + 1]);
        expect(await identity.readAsString(), '$sshKey\n', reason: 'only the selected public key may reach SSH');
        expect((await KeptOutConfig.read(args)).keptOut, isTrue, reason: 'an empty config of its own');
        if (Platform.isLinux) {
          expect((await identity.stat()).mode & 0x1ff, 0x180, reason: 'the temporary identity must be owner-only');
          expect((await identity.parent.stat()).mode & 0x1ff, 0x1c0, reason: 'the identity directory must be private');
        }
        return Process.start(Platform.resolvedExecutable, [receiver.path, received.path]);
      },
    );
    await remote.run('192.0.2.7', 'root', 'true');
    expect((await remote.copy('192.0.2.7', 'root', source.path, '/var/tmp/porelo-host/collection.tar.gz')).exitCode, 0);
    expect(await received.readAsBytes(), await source.readAsBytes());
    expect(commands.map((c) => c.last), ['true', 'cat > /var/tmp/porelo-host/collection.tar.gz']);
    for (final command in commands) {
      expect(command.first, openSshOf('ssh'));
      // Windows has no `/dev/null`: an empty file of its own keeps the person's configuration out on every system.
      expect(command, isNot(contains('/dev/null')));
      expect(command, containsAllInOrder(['-F', '-o', 'PreferredAuthentications=publickey']));
      expect(await (await KeptOutConfig.read(command)).gone(), isTrue, reason: 'removed after each command');
      expect(
        command,
        containsAll(['BatchMode=yes', 'ForwardAgent=no', 'StrictHostKeyChecking=yes', 'GlobalKnownHostsFile=none']),
      );
      expect(command, contains('IdentitiesOnly=yes'), reason: 'other keys held by the agent must never be offered');
      expect(command, isNot(contains('IdentityFile=none')));
      final identity = File(command[command.indexOf('-i') + 1]);
      expect(await identity.parent.exists(), isFalse, reason: 'the identity must be removed after each command');
      expect(command, contains('root@192.0.2.7'));
    }
  });

  // Harm: a launch failure leaves public identity files behind, or malformed input selects ambient agent keys.
  test('a failed SSH launch removes the selected public identity and invalid keys start nothing', () async {
    final directory = await Directory.systemTemp.createTemp('agent-launch-');
    addTearDown(() => directory.delete(recursive: true));
    String? identity;
    final remote = OpenSsh(
      knownHosts: File('${directory.path}/known_hosts'),
      identity: '',
      agentOnly: true,
      agentPublicKey: sshKey,
      start: (_, args) async {
        identity = args[args.indexOf('-i') + 1];
        throw const ProcessException('ssh', [], 'could not start');
      },
    );
    await expectLater(remote.run('192.0.2.7', 'root', 'true'), throwsA(isA<RemoteNotStarted>()));
    expect(identity, isNotNull, reason: 'the positive control must reach the process boundary');
    expect(await File(identity!).parent.exists(), isFalse, reason: 'failed launches must clean up too');
    var starts = 0;
    final invalid = OpenSsh(
      knownHosts: File('${directory.path}/known_hosts'),
      identity: '',
      agentOnly: true,
      agentPublicKey: 'ssh-ed25519 broken',
      start: (_, _) async {
        starts++;
        throw const ProcessException('ssh', []);
      },
    );
    await expectLater(invalid.run('192.0.2.7', 'root', 'true'), throwsA(isA<HostFilesRefused>()));
    expect(starts, 0, reason: 'an invalid selected key must never fall back to other identities');
  });

  // Harm: an agent-only command with no selected key reads the person's configuration, or names `/dev/null`, which no
  // Windows ssh opens; or its empty configuration stays behind when ssh cannot start.
  test('an agent-only command without a selected key names an empty config of its own, removed after', () async {
    final directory = await Directory.systemTemp.createTemp('agent-config-');
    addTearDown(() => directory.delete(recursive: true));
    KeptOutConfig? config;
    final remote = OpenSsh(
      knownHosts: File('${directory.path}/known_hosts'),
      identity: '',
      agentOnly: true,
      start: (_, args) async {
        config = await KeptOutConfig.read(args);
        expect(args, contains('IdentityFile=none'));
        throw const ProcessException('ssh', [], 'could not start');
      },
    );
    await expectLater(remote.run('192.0.2.7', 'root', 'true'), throwsA(isA<RemoteNotStarted>()));
    expect(config!.keptOut, isTrue);
    expect(await config!.gone(), isTrue, reason: 'a failed launch removes its config too');
  });

  // Harm: an early SSH refusal must retain its cause instead of escaping as a broken pipe.
  test('copy returns the remote refusal when SSH closes input early', () async {
    final directory = await Directory.systemTemp.createTemp('copy-refusal-');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}/collection');
    await source.writeAsBytes([0, 128, 255, 10]);
    final remote = OpenSsh(
      knownHosts: File('${directory.path}/known_hosts'),
      identity: '',
      agentOnly: true,
      start: (_, _) async => _RefusedCopyProcess(),
    );
    final result = await remote.copy('192.0.2.7', 'root', source.path, '/destination');
    expect(result.exitCode, 65);
    expect(result.stderr, 'Remote copy refused.\n');
  });

  // Harm: teardown must not trust ambient keys or run against another account and billed host.
  test('card teardown pins the provider key and keeps the requested endpoint for ssh and scp', () async {
    final commands = <List<String>>[];
    final directory = await Directory.systemTemp.createTemp('card-teardown-');
    addTearDown(() => directory.delete(recursive: true));
    final config = File('${directory.path}/orchard.conf');
    await config.writeAsString(
      'Host orchard\n  HostName 198.51.100.9\n  User worker\n  Port 2222\n'
      '  IdentityFile /public/person.pub\n',
    );
    final remote = OpenSsh(
      knownHosts: File('/state/known_hosts'),
      identity: '',
      config: config.path,
      configHost: 'orchard',
      start: (program, arguments) {
        commands.add([program, ...arguments]);
        return Process.start(Platform.resolvedExecutable, ['--version']);
      },
      run: (program, arguments) async {
        commands.add([program, ...arguments]);
        return ProcessResult(0, 0, '', '');
      },
    );
    await remote.run('192.0.2.7', 'root', 'true');
    await remote.copy('192.0.2.7', 'root', '/public/file', '/destination');
    for (final command in commands) {
      for (final option in [
        'StrictHostKeyChecking=yes',
        'UserKnownHostsFile="/state/known_hosts"',
        'GlobalKnownHostsFile=none',
        'KnownHostsCommand=none',
        'BatchMode=yes',
        'ForwardAgent=no',
        'ControlMaster=no',
        'ControlPath=none',
      ]) {
        expect(command, contains(option), reason: 'teardown must use the provider pin despite the card config');
      }
      expect(command, containsAllInOrder(['-F', config.path]));
      expect(command, isNot(contains('')));
      expect(command, isNot(contains('-i')));
      expect(
        command,
        containsAllInOrder(['-o', 'HostName=192.0.2.7', '-o', 'User=root']),
        reason: 'config identity selection cannot replace the provider address or teardown login',
      );
    }
    for (final command in commands) {
      final options = command.first == openSshOf('ssh')
          ? command.sublist(1, command.length - 2)
          : command.sublist(1, command.indexOf('-q'));
      final effective = await Process.run('ssh', ['-G', ...options, 'orchard']);
      expect(effective.exitCode, 0, reason: '${effective.stderr}');
      // Windows' OpenSSH ends each line with CRLF.
      final values = const LineSplitter().convert(effective.stdout.toString());
      expect(
        values,
        containsAll(['hostname 192.0.2.7', 'user root', 'port 22', 'identityfile /public/person.pub']),
        reason: 'both transports must reach the provider endpoint with the selected identity',
      );
    }
    expect(commands.first, contains('orchard'));
    expect(commands.last.last, 'orchard:/destination');
  });

  // Harm: wrong host config paths connect to a different host or bypass its selected agent identity.
  test('host configs use the platform config directory and reject unsafe names', () {
    expect(
      poreloHostSshConfig('orchard', environment: {'XDG_CONFIG_HOME': '/config'}, windows: false),
      '/config/porelo/ssh/orchard.conf',
    );
    expect(
      poreloHostSshConfig(
        'orchard',
        environment: {'XDG_CONFIG_HOME': 'relative', 'HOME': '/home/person'},
        windows: false,
      ),
      '/home/person/.config/porelo/ssh/orchard.conf',
    );
    expect(
      poreloHostSshConfig('orchard', environment: {'APPDATA': r'C:\Users\person\AppData\Roaming'}, windows: true),
      r'C:\Users\person\AppData\Roaming\porelo\ssh\orchard.conf',
    );
    for (final host in ['../other', '-option', 'Uppercase', 'a/b']) {
      expect(() => poreloHostSshConfig(host, environment: {'XDG_CONFIG_HOME': '/config'}), throwsFormatException);
    }
  });

  // Harm: teardown with an empty identity cannot authenticate to release a billed host.
  test('agent authentication never receives an empty identity override', () async {
    final commands = <List<String>>[];
    final remote = OpenSsh(
      knownHosts: File('/state/known_hosts'),
      identity: '',
      run: (program, arguments) async {
        commands.add([program, ...arguments]);
        return ProcessResult(0, 0, '', '');
      },
    );
    await remote.copy('192.0.2.7', 'root', '/public/file', '/destination');
    expect(commands.single, isNot(contains('')));
    expect(commands.single, isNot(contains('-i')));
    expect(
      commands.single,
      isNot(contains('IdentitiesOnly=yes')),
      reason: 'agent keys remain available when no identity is selected',
    );
    expect(commands.single, contains('StrictHostKeyChecking=yes'));
  });

  // Harm: a compromised host uses a forwarded agent or reaches the person's display.
  test('the pinned policy disables agent and display forwarding from SSH config', () async {
    final directory = await Directory.systemTemp.createTemp('ssh-forwarding-');
    addTearDown(() => directory.delete(recursive: true));
    final config = File('${directory.path}/config');
    await config.writeAsString('Host *\n    ForwardAgent yes\n    ForwardX11 yes\n');
    final ProcessResult result;
    try {
      result = await Process.run('ssh', <String>[
        '-G',
        '-F',
        config.path,
        ...pinnedHostSshOptions('${directory.path}/known_hosts', '${directory.path}/identity'),
        'someone@192.0.2.10',
      ]);
    } on ProcessException catch (error) {
      if (error.errorCode != 2) rethrow;
      markTestSkipped('No ssh binary is available to inspect its effective forwarding configuration.');
      return;
    }
    expect(result.exitCode, 0, reason: 'ssh -G must print effective settings: ${result.stderr}');
    final forwarding = <String, String>{};
    for (final line in (result.stdout as String).split('\n')) {
      final fields = line.trim().split(RegExp(r'\s+'));
      if (fields.length == 2 && const {'forwardagent', 'forwardx11'}.contains(fields.first)) {
        forwarding[fields.first] = fields.last;
      }
    }
    expect(forwarding, <String, String>{
      'forwardagent': 'no',
      'forwardx11': 'no',
    }, reason: 'host access must disable both forwarding channels despite permissive SSH config');
  });

  // Prevents trusting the person's keys through a shared but incorrect path helper.
  test('the trust file lives in the host command state directory on each platform', () {
    expect(
      poreloHostKnownHosts(
        environment: const <String, String>{'XDG_STATE_HOME': '/state', 'HOME': '/home/person'},
        windows: false,
      ),
      '/state/porelo-host/known_hosts',
    );
    expect(
      poreloHostKnownHosts(environment: const <String, String>{'HOME': '/home/person'}, windows: false),
      '/home/person/.local/state/porelo-host/known_hosts',
    );
    expect(
      poreloHostKnownHosts(
        environment: const <String, String>{'XDG_STATE_HOME': '', 'HOME': '/home/person'},
        windows: false,
      ),
      '/home/person/.local/state/porelo-host/known_hosts',
    );
    expect(
      poreloHostKnownHosts(
        environment: const <String, String>{'LOCALAPPDATA': r'C:\Users\person\AppData\Local'},
        windows: true,
      ),
      r'C:\Users\person\AppData\Local\porelo-host\known_hosts',
    );
  });

  // Prevents OpenSSH splitting the pinned trust path into several files in a profile with spaces.
  // Red: remove the config-syntax quotes from UserKnownHostsFile.
  test('a pinned trust path with spaces is one quoted OpenSSH config value', () {
    expect(pinnedHostSshOptions('C:/Users/A Person/host keys', '/keys/identity'), <String>[
      '-o',
      'StrictHostKeyChecking=yes',
      '-o',
      'UserKnownHostsFile="C:/Users/A Person/host keys"',
      '-o',
      'GlobalKnownHostsFile=none',
      '-o',
      'KnownHostsCommand=none',
      '-o',
      'VerifyHostKeyDNS=no',
      '-o',
      'UpdateHostKeys=no',
      '-o',
      'BatchMode=yes',
      '-o',
      'ForwardAgent=no',
      '-o',
      'ForwardX11=no',
      '-o',
      'IdentitiesOnly=yes',
      '-o',
      'ControlMaster=no',
      '-o',
      'ControlPath=none',
      '-i',
      '/keys/identity',
    ]);
  });

  // Harm: on Windows and macOS another ssh of the PATH, such as Git's, runs and does not reach the system's agent.
  test('ssh is the system’s own outside Linux, where the PATH chooses as before', () {
    expect(openSshOf('ssh', system: 'linux'), 'ssh');
    expect(openSshOf('scp', system: 'macos'), '/usr/bin/scp');
    expect(openSshOf('ssh', system: 'windows'), systemOpenSsh('ssh', windows: true));
  });

  // Prevents an earlier permissive option, config command, DNS or system keys overriding the pin.
  test('ssh and scp begin with the exact pinned trust policy without later trust options', () async {
    final commands = <List<String>>[];
    final ssh = OpenSsh(
      knownHosts: File('/trust/host_keys'),
      identity: '/keys/host identity',
      start: (executable, arguments) {
        commands.add(<String>[executable, ...arguments]);
        return Process.start(Platform.resolvedExecutable, <String>['--version']);
      },
      run: (executable, arguments) async {
        commands.add(<String>[executable, ...arguments]);
        return ProcessResult(0, 0, '', '');
      },
    );
    await ssh.run('host', 'account', 'true');
    await ssh.copy('host', 'account', '/from', '/to');
    expect(commands.map((c) => c.first), <String>[openSshOf('ssh'), openSshOf('scp')]);
    for (final command in commands) {
      expect(pinnedCommandProblems(command), isEmpty);
    }
  });

  // Harm: trimming the transport's stderr rewrites a host helper's refusal.
  test('a host refusal retains its complete stderr through SSH transport', () async {
    final ssh = OpenSsh(
      knownHosts: File('/trust/host_keys'),
      identity: '/keys/person',
      start: (_, _) =>
          Process.start('/bin/sh', ['-c', "printf 'porelo-host-person: account is locked.\\n' >&2; exit 65"]),
    );
    final answer = await ssh.run('203.0.113.7', 'root', '/usr/local/sbin/porelo-host-person lock alice');
    expect(answer.exitCode, 65);
    expect(answer.stderr, 'porelo-host-person: account is locked.\n');
    // Linux: the stand-in for ssh is /bin/sh.
  }, tags: 'linux');

  // Harm: an echoed stdin credential escapes through callbacks or refusal diagnostics.
  test('stdin credentials never escape through echoed output or diagnostics', () async {
    final output = <String>[];
    final credential = String.fromCharCodes([115, 121, 110, 116, 104, 101, 116, 105, 99, 45, 111, 110, 108, 121]);
    final ssh = OpenSsh(
      knownHosts: File('/trust/host_keys'),
      identity: '/keys/person',
      start: (executable, arguments) {
        expect([executable, ...arguments].join(' '), isNot(contains(credential)));
        expect(Platform.environment.values, isNot(contains(credential)));
        return Process.start('/bin/sh', ['-c', 'cat >&2; printf "public answer\\n"; exit 65']);
      },
    );
    final answer = await ssh.run(
      'host',
      'person',
      'porelo-host-push example',
      input: '$credential\n',
      onLine: output.add,
    );
    expect(answer.exitCode, 65);
    expect(answer.stderr.contains(credential), isFalse, reason: 'refusal diagnostics must redact stdin');
    expect(output, ['public answer']);
  }, tags: 'linux'); // Linux: /bin/sh stands in for the SSH process.

  for (final code in [0, 65, 255]) {
    // Harm: a successful, refused or disconnected host echoes the vault token into public output.
    test('vault delivery stays on stdin for host exit $code including chunked echoes', () async {
      final folder = await Directory.systemTemp.createTemp('transfer-');
      addTearDown(() => folder.delete(recursive: true));
      final vault = _SyntheticVault();
      final output = <String>[];
      final ssh = OpenSsh(
        knownHosts: File('${folder.path}/known_hosts'),
        identity: '${folder.path}/identity',
        start: (executable, arguments) {
          expect(executable, openSshOf('ssh'));
          expect(arguments.last, 'porelo-host-push --pull example api');
          expect(arguments.join(' ').contains(vault.value), isFalse);
          expect(Platform.environment.values.any((value) => value.contains(vault.value)), isFalse);
          // The stand-in sees only stdin, and deliberately echoes it on both channels.
          return Process.start('/bin/sh', [
            '-c',
            'IFS= read -r value; printf "%s" "\$value"; printf "\\n"; printf "%s" "\$value" >&2; exit $code',
          ]);
        },
      );
      final answer = await vault.deliver(
        (value) => ssh.run('alpha', '', 'porelo-host-push --pull example api', input: '$value\n', onLine: output.add),
      );
      expect(vault.reads, 1);
      expect(answer.exitCode, code);
      expect(output, ['[redacted]']);
      expect(answer.stderr, '[redacted]');
      expect(await folder.list().toList(), isEmpty, reason: 'delivery creates no credential or reply file');
    }, tags: 'linux'); // Linux: /bin/sh is the stand-in SSH command.
  }

  // Harm: a host refusal is lost when its stdin reader closes early.
  test('a broken stdin pipe preserves the host exit and refusal words', () async {
    final child = _EarlyRefusal();
    final ssh = OpenSsh(knownHosts: File('/trust/keys'), identity: '/keys/person', start: (_, _) async => child);
    final answer = await ssh.run('alpha', '', 'porelo-host-push example', input: 'fixture\n');
    expect(answer.exitCode, 65, reason: 'an early host refusal is confirmed');
    expect(answer.stderr, 'main is not approved\n');
    expect(child.killed, isFalse);
  });

  // Harm: CRLF or CR input echoes reveal the credential after line decoding.
  test('all input line endings redact decoded stdout and stderr', () async {
    final value = String.fromCharCodes([102, 105, 120, 116, 117, 114, 101]);
    for (final ending in ['\r\n', '\r', '\n']) {
      final output = <String>[];
      final ssh = OpenSsh(
        knownHosts: File('/trust/keys'),
        identity: '/keys/person',
        start: (_, _) => Process.start('/bin/sh', ['-c', 'cat; cat /dev/null >&2']),
      );
      final answer = await ssh.run('alpha', '', 'true', input: '$value$ending', onLine: output.add);
      expect(answer.exitCode, 0);
      expect(output.any((line) => line.contains(value)), isFalse, reason: 'decoded echoes must be public');
    }
  }, tags: 'linux'); // Linux: /bin/sh echoes the input bytes.

  // Harm: a progress callback Error leaks the owned SSH process after submission.
  test('a callback error kills the owned child and sanitizes diagnostics', () async {
    final child = _WaitingProcess();
    final ssh = OpenSsh(knownHosts: File('/trust/keys'), identity: '/keys/person', start: (_, _) async => child);
    final pending = ssh.run(
      'alpha',
      '',
      'true',
      input: 'fixture\n',
      onLine: (_) => throw StateError('private diagnostic'),
    );
    final checked = expectLater(pending, completion(isA<RemoteResult>().having((r) => r.exitCode, 'exit', 255)));
    child._out.add([111, 107, 10]);
    child._out.close();
    child._err.close();
    child._exit.complete(0);
    await checked;
    expect(child.killed, isTrue);
  });

  // Harm: process launch diagnostics can expose a credential and a hung write can be replayed.
  test('credential-bearing launch errors are sanitized pre-submission refusals', () async {
    final vault = _SyntheticVault();
    final ssh = OpenSsh(
      knownHosts: File('/trust/keys'),
      identity: '/keys/person',
      start: (_, _) async => throw ProcessException('ssh', [], vault.value),
    );
    await expectLater(
      vault.deliver((value) => ssh.run('alpha', '', 'porelo-host-push example', input: '$value\n')),
      throwsA(isA<RemoteNotStarted>()),
    );
  });

  // Harm: a timeout before process creation incorrectly blocks a safe retry.
  test('a launch timeout is a sanitized pre-submission refusal', () async {
    final ssh = OpenSsh(
      knownHosts: File('/trust/keys'),
      identity: '/keys/person',
      start: (_, _) async => throw TimeoutException('private launch diagnostic'),
    );
    await expectLater(ssh.run('alpha', '', 'true', input: 'fixture\n'), throwsA(isA<RemoteNotStarted>()));
  });

  // Harm: a hung owned process keeps a transfer running indefinitely.
  test('a command deadline kills only its owned process and reports uncertainty', () async {
    final child = _WaitingProcess();
    final ssh = OpenSsh(
      knownHosts: File('/trust/keys'),
      identity: '/keys/person',
      start: (_, _) async => child,
      deadline: Duration.zero,
    );
    final answer = await ssh.run('alpha', '', 'porelo-host-push example', input: 'synthetic\n');
    expect(child.killed, isTrue);
    expect(answer.exitCode, 255);
    expect(answer.stderr, contains('unconfirmed'));
  });

  // Marked linux: a card's config path is Unix-only so far. On Windows it lies under APPDATA, with the backslashes
  // `HostCardSsh` refuses in an ssh path, so `OpenSsh.sharedHost` cannot be made there.
  // Harm: a stalled copy to a host keeps the interface waiting without end.
  test('a shared-host copy that hangs is ended at its deadline and says so', tags: ['linux'], () async {
    const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
    final child = _WaitingProcess();
    final ssh = OpenSsh.sharedHost(
      card: HostCardSsh(
        name: 'alpha',
        address: 'alpha.example.org',
        sshPort: 22,
        hostKey: key,
        login: 'alice',
        publicKey: key,
        webPort: 18080,
        gitPort: 18081,
        matrixPort: 18082,
      ),
      config: '/config/porelo/ssh/alpha.conf',
      environment: {'XDG_CONFIG_HOME': '/config'},
      start: (_, _) async => child,
      deadline: Duration.zero,
    );
    final answer = await ssh.copy('alpha', '', '/from', '/to').timeout(const Duration(seconds: 10));
    expect(child.killed, isTrue, reason: 'the hung copy is ended');
    expect(answer.exitCode, 255, reason: 'an ended copy is a failure');
    expect(answer.stderr, contains('was ended'), reason: 'the sentence says it was stopped and what to do');
  });

  // Marked linux for the same reason as the test above.
  // Harm: scp's own ssh, left holding its output open, kept a copy waiting without end after scp itself had ended.
  for (final hangs in [false, true]) {
    test(
      'a copy whose output stays held open still answers ${hangs ? 'once ended' : 'when it ended'}',
      tags: ['linux'],
      () async {
        const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
        final child = _HeldPipes(exit: hangs ? null : 0);
        final ssh = OpenSsh.sharedHost(
          card: HostCardSsh(
            name: 'alpha',
            address: 'alpha.example.org',
            sshPort: 22,
            hostKey: key,
            login: 'alice',
            publicKey: key,
            webPort: 18080,
            gitPort: 18081,
            matrixPort: 18082,
          ),
          config: '/config/porelo/ssh/alpha.conf',
          environment: {'XDG_CONFIG_HOME': '/config'},
          start: (_, _) async => child,
          deadline: const Duration(milliseconds: 200),
        );
        final answer = await ssh.copy('alpha', '', '/from', '/to').timeout(const Duration(seconds: 10));
        expect(answer.exitCode, hangs ? 255 : 0);
        if (hangs) expect(child.signals.first, ProcessSignal.sigterm, reason: 'scp is asked first, so it ends its ssh');
      },
    );
  }

  // Harm: scp reads the colons of an IPv6 address as the end of its host, and copies somewhere else or fails.
  test('a copy to an IPv6 address names it in brackets, as scp reads it', () async {
    final commands = <List<String>>[];
    final remote = OpenSsh(
      knownHosts: File('/trust/keys'),
      identity: '/keys/person',
      run: (program, arguments) async {
        commands.add([program, ...arguments]);
        return ProcessResult(0, 0, '', '');
      },
    );
    await remote.copy('2001:db8::7', 'root', '/from', '/to');
    expect(commands.single.last, 'root@[2001:db8::7]:/to');
    await remote.copy('orchard.example.org', 'root', '/from', '/to');
    expect(commands.last.last, 'root@orchard.example.org:/to');
  });

  // Harm: a transfer switches accounts or falls back to a new connection outside its owned tunnel.
  test('shared-host transfers use only the imported config and captured admitted alias', () async {
    const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
    final card = HostCardSsh(
      name: 'alpha',
      address: 'alpha.example.org',
      sshPort: 2222,
      hostKey: key,
      login: 'alice',
      publicKey: key,
      webPort: 18080,
      gitPort: 18081,
      matrixPort: 18082,
    );
    final commands = <List<String>>[];
    final ssh = OpenSsh.sharedHost(
      card: card,
      config: '/config/porelo/ssh/alpha.conf',
      environment: {'XDG_CONFIG_HOME': '/config'},
      start: (executable, arguments) {
        commands.add([executable, ...arguments]);
        return Process.start('/bin/sh', ['-c', 'cat >/dev/null; printf "approved main pushed\\n"']);
      },
    );
    await expectLater(ssh.run('other', '', 'true'), throwsFormatException);
    await expectLater(ssh.run('alpha', 'root', 'true'), throwsFormatException);
    await expectLater(ssh.copy('other', '', '/from', '/to'), throwsFormatException);
    await expectLater(ssh.copy('alpha', 'root', '/from', '/to'), throwsFormatException);
    expect(commands, isEmpty);
    final answer = await ssh.run('alpha', '', inTheLoginShell('porelo host push example api'), input: 'synthetic\n');
    expect(answer.exitCode, 0);
    expect(commands.single, [
      openSshOf('ssh'),
      '-F',
      '/config/porelo/ssh/alpha.conf',
      '-o',
      'ControlMaster=no',
      '-o',
      'ProxyCommand=false',
      '-o',
      'ConnectTimeout=10',
      '-T',
      '--',
      'alpha',
      'exec "\${SHELL:-/bin/sh}" -lc \'porelo host push example api\'',
    ]);
  }, tags: 'linux'); // Linux: /bin/sh stands in for the shared-master SSH command.

  // Prevents an unsupported need from advertising a sign-in outside task start.
  // Red: print the per-agent ssh command again.
  test('an unknown agent need prints no sign-in command', () {
    final output = StringBuffer();
    final errors = StringBuffer();
    writeHostStep(
      const Step('person', StepState.waiting, needs: <String>['agent-login:pi']),
      output: output,
      errors: errors,
    );
    expect(errors.toString(), isNot(contains('ssh')));
    expect(Step.fromLine(output.toString().trim())!.needs, <String>['agent-login:pi']);
  });
}

class _RefusedCopyProcess implements Process {
  @override
  final IOSink stdin = _BrokenStream();
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => Stream.value('Remote copy refused.\n'.codeUnits);
  @override
  Future<int> get exitCode async => 65;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SyntheticVault {
  int reads = 0;
  String get value => String.fromCharCodes([115, 121, 110, 116, 104, 101, 116, 105, 99, 45, 111, 110, 108, 121]);
  Future<T> deliver<T>(Future<T> Function(String) use) {
    reads++;
    return use(value);
  }
}

class _WaitingProcess implements Process {
  _WaitingProcess() {
    final input = StreamController<List<int>>();
    input.stream.listen((_) {});
    _stdin = IOSink(input.sink);
  }
  late final IOSink _stdin;
  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();
  final _exit = Completer<int>();
  bool killed = false;
  @override
  IOSink get stdin => _stdin;
  @override
  Stream<List<int>> get stdout => _out.stream;
  @override
  Stream<List<int>> get stderr => _err.stream;
  @override
  Future<int> get exitCode => _exit.future;
  @override
  int get pid => 1;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    _out.close();
    _err.close();
    if (!_exit.isCompleted) _exit.complete(137);
    return true;
  }
}

class _BrokenStream implements IOSink {
  @override
  Future<void> addStream(Stream<List<int>> stream) async => throw const SocketException('Broken pipe');
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BrokenInput implements IOSink {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  void write(Object? object) {}
  @override
  Future<void> close() async => throw const SocketException('Broken pipe');
}

class _EarlyRefusal implements Process {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  bool killed = false;
  @override
  IOSink get stdin => _BrokenInput();
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => Stream.value('main is not approved\n'.codeUnits);
  @override
  Future<int> get exitCode async => 65;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    return true;
  }
}

/// A copy whose output a child keeps open: it ends with [exit], or only when signalled, but its pipes never close.
class _HeldPipes implements Process {
  _HeldPipes({int? exit}) {
    if (exit != null) _exit.complete(exit);
  }
  final _exit = Completer<int>();
  final signals = <ProcessSignal>[];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  IOSink get stdin => IOSink(StreamController<List<int>>()..stream.listen((_) {}));
  @override
  Stream<List<int>> get stdout => StreamController<List<int>>().stream;
  @override
  Stream<List<int>> get stderr => StreamController<List<int>>().stream;
  @override
  Future<int> get exitCode => _exit.future;
  @override
  int get pid => 1;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    signals.add(signal);
    if (!_exit.isCompleted) _exit.complete(143);
    return true;
  }
}
