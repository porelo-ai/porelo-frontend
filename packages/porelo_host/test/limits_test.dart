// Linux: a card's ssh config path and the desktop keyring are Unix-only so far.
@Tags(['linux'])
library;

import 'dart:io';

import 'package:porelo_host/porelo_host.dart';
import 'package:porelo_host/src/secret_store_linux.dart';
import 'package:test/test.dart';

import '../bin/porelo_host.dart' as cli;

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

HostCardSsh _card() => HostCardSsh(
  name: 'alpha',
  address: 'alpha.example.org',
  sshPort: 2222,
  hostKey: _key,
  login: 'alice',
  publicKey: _key,
  webPort: 18080,
  gitPort: 18081,
  matrixPort: 18082,
);

void main() {
  late StringBuffer output;
  late StringBuffer errors;

  setUp(() {
    output = StringBuffer();
    errors = StringBuffer();
  });
  tearDown(() => hostLimits = LimitFactors.standard);

  Future<int> run(List<String> arguments) =>
      cli.runHostCommand(arguments, output: output, errors: errors, version: '1.2.3');

  group('the limits line', () {
    // Harm: a slow machine's Porelo gives longer limits, and porelo-host gives up on it as soon as on a fast one.
    test('is taken before the verb, and its factors govern the run', () async {
      expect(await run(['--limits', 'services=2.0,machines=3.0', '--version']), Exit.done);
      expect(output.toString().trim(), '1.2.3');
      expect(hostLimits, LimitFactors.parse('services=2.0,machines=3.0'));
    });

    // Harm: a run without a line inherits the factors of one before it.
    test('left out keeps the limits as they are', () async {
      hostLimits = LimitFactors.parse('machines=3.0');
      expect(await run(['--version']), Exit.done);
      expect(hostLimits, LimitFactors.standard);
      expect(hostCheckLimit, const Duration(minutes: 3));
    });

    // Harm: a line given in the wrong place is read as something else, or quietly ignored.
    test('is refused after the verb', () async {
      expect(await run(['--version', '--limits', 'machines=2.0']), Exit.usage);
      expect(
        await run(['find', '--project', 'demo', '--scaleway-project', 'p', '--limits', 'machines=2.0']),
        Exit.usage,
      );
      expect(hostLimits, LimitFactors.standard);
    });

    // Harm: a malformed line runs with limits nobody asked for, or after work has begun.
    test('is refused with a usage error when malformed, before any work', () async {
      expect(await run(['--limits', 'machines=0', '--version']), Exit.usage);
      expect(errors.toString(), contains('machines 0 lies outside 0.1 to 100'));
      expect(output.toString(), isEmpty);
      expect(await run(['--limits']), Exit.usage);
      expect(hostLimits, LimitFactors.standard);
    });
  });

  group('each limit follows its factor', () {
    setUp(() => hostLimits = LimitFactors.parse('services=2.0,machines=3.0'));

    // Harm: a check of a slow machine reads as not having answered.
    test('the host check: machines', () {
      expect(hostCheckLimit, const Duration(minutes: 9));
    });

    // Harm: a rental on a slow provider or machine is given up while it is still being made, or asked too often.
    test('a rental: machines for its waits, polling for how often it asks, services for the key check', () async {
      hostLimits = LimitFactors.parse('services=2.0,machines=3.0,polling=2.0');
      final run = HostRun(provider: _Unused(), remote: _Unused(), emit: (_) {});
      expect(
        (run.pollEvery, run.readyWithin, run.sshWithin, run.sshEvery),
        (
          const Duration(seconds: 30),
          const Duration(minutes: 120),
          const Duration(minutes: 60),
          const Duration(seconds: 20),
        ),
      );
      final given = HostRun(
        provider: _Unused(),
        remote: _Unused(),
        emit: (_) {},
        pollEvery: const Duration(seconds: 1),
        readyWithin: const Duration(seconds: 2),
        sshWithin: const Duration(seconds: 3),
        sshEvery: const Duration(seconds: 4),
      );
      expect(
        (given.pollEvery, given.readyWithin, given.sshWithin, given.sshEvery),
        (
          const Duration(seconds: 1),
          const Duration(seconds: 2),
          const Duration(seconds: 3),
          const Duration(seconds: 4),
        ),
      );
      // The key check gives Scaleway twice its time: one that answers after one and a half times it is heard.
      final answer = await checkScalewayKey(
        '01234567-89ab-cdef-0123-456789abcdef',
        exchange: (_) =>
            (method, path, {body}) =>
                Future.delayed(const Duration(milliseconds: 300), () => const ApiAnswer(200, <String, Object?>{})),
        within: const Duration(milliseconds: 200),
      );
      expect(answer.code, Exit.done, reason: answer.message);
    });

    // Harm: the keyring prompt is given up while the desktop is still slow to put it up.
    test('the keyring prompt: services', () {
      expect(SecretServiceStore().promptWithin, const Duration(minutes: 4));
      expect(SecretServiceStore(promptWithin: const Duration(seconds: 1)).promptWithin, const Duration(seconds: 1));
    });

    // Harm: ssh gives up connecting to a slow host, and a shared host's command is ended while it still works.
    test('ssh to a host: machines', () async {
      final commands = <List<String>>[];
      final ssh = OpenSsh.sharedHost(
        card: _card(),
        config: '/config/porelo/ssh/alpha.conf',
        environment: {'XDG_CONFIG_HOME': '/config'},
        start: (executable, arguments) {
          commands.add([executable, ...arguments]);
          return Process.start('/bin/sh', ['-c', 'cat >/dev/null']);
        },
      );
      expect(ssh.deadline, const Duration(minutes: 15));
      await ssh.run('alpha', '', 'true');
      expect(commands.single, containsAllInOrder(['-o', 'ConnectTimeout=30']));
    });

    // Harm: giving the organization its token gives up connecting to a slow host.
    test('the organization refresh: machines', () {
      final script = organizationRefreshFeedCommand(
        card: _card(),
        config: '/config/porelo/ssh/alpha.conf',
        token: SecretsFile('/home/alice/secrets.kdbx'),
        environment: {'XDG_CONFIG_HOME': '/config'},
      ).last;
      expect(script, contains('-o ConnectTimeout=30 '));
    });
  });
}

/// Anything a test hands on that is never asked.
class _Unused implements HostProvider, Remote {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('not asked: ${invocation.memberName}');
}
