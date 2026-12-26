// Linux: HostRun uses chmod.
@Tags(['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:porelo_host/porelo_host.dart';
import 'package:porelo_host/src/identity_on_server.dart';
import 'package:test/test.dart';

import '../bin/porelo_host.dart' show runHostCommand;
import 'host_run_test.dart' show ScriptedRemote;
import 'server_contract_test.dart' show sshKey;

/// The brought identity's ed25519 host key, other than the one the person confirmed.
const _identityKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
const _thirdKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgIC';

final _digest = 'ab' * 32;

/// A server that answers with [key] alone, on which [lies] says what the check of the identity finds.
class _Server extends ScriptedRemote {
  _Server(super.lines, {required this.key, this.lies = 0, this.failing});

  /// The key it answers with; the play changes it where [changes] is set.
  String key;
  int lies;
  String? changes;

  /// The part of a command that fails with key material in its words.
  final String? failing;
  String? pinned;
  final removals = <int>[];

  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String line)? onLine,
  }) async {
    if (pinned != key) return const RemoteResult(255, 'Host key verification failed.');
    final answered = await super.run(host, user, command, input: input, onLine: onLine);
    if (command == identityCheck(_digest)) return RemoteResult(lies, 'OPENSSH');
    if (command == identityRemovalOf(_digest)) removals.add(commands.length);
    if (command.contains('ansible-playbook')) key = changes ?? key;
    if (failing case final part? when command.contains(part)) return const RemoteResult(1, 'OPENSSH');
    return answered;
  }
}

void main() {
  late Directory scratch;
  late File collection;
  late File machineFile;
  late StringBuffer output;
  late List<String> pins;

  List<String> finished(String key) => [
    jsonEncode({'v': 1, 'state': 'ok', 'task': 'finished', 'text': 'Host ready'}),
    jsonEncode({
      'v': 1,
      'state': 'host',
      'host': {
        'address': '192.0.2.7',
        'ssh_host_key': key,
        'homeserver': 'orchard',
        'services': [
          {'name': 'forge-web', 'port': 3000, 'opens': 'browser', 'socket': '/run/porelo-forge/web.sock'},
          {'name': 'forge-git', 'port': 3001, 'opens': 'git', 'socket': '/run/porelo-forge/git.sock'},
        ],
      },
    }),
  ];

  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('brought-identity-');
    collection = await File('${scratch.path}/collection.tar.gz').writeAsBytes([0, 128, 255, 10]);
    machineFile = await File('${scratch.path}/machine.yml').writeAsString('organization:\n  pin: "hank key\\n"\n');
    output = StringBuffer();
    pins = [];
  });
  tearDown(() => scratch.delete(recursive: true));

  Future<int> run(_Server remote, String verb, List<String> more) async => runHostCommand(
    [
      verb,
      '--given',
      '192.0.2.7',
      '--host-key',
      sshKey,
      '--host-name',
      'orchard',
      if (verb == 'up') ...[
        '--public-key',
        sshKey,
        '--collection',
        collection.path,
        '--collection-sha256',
        sha256.convert(await collection.readAsBytes()).toString(),
        '--machine-file',
        machineFile.path,
      ],
      ...more,
    ],
    remote: remote,
    trust: (address, key) async => pins.add(remote.pinned = key),
    output: output,
    errors: output,
    environment: {'XDG_STATE_HOME': scratch.path, 'LOCALAPPDATA': scratch.path},
  );

  Future<int> up(_Server remote) => run(remote, 'up', ['--identity-sha256', _digest, '--identity-key', _identityKey]);

  List<Step> steps() => LineSplitter.split('$output').map(Step.fromLine).whereType<Step>().toList();

  // Harm: the lost server's name goes to a server with another key, or the identity passes through the window again.
  test('a brought identity is checked in its place, none is sent, and the server ends with its key', () async {
    final remote = _Server(finished(_identityKey), key: sshKey);
    expect(await up(remote), Exit.done, reason: '$output');
    expect(pins, [_identityKey, sshKey, _identityKey], reason: 'the brought key is tried first and kept last');
    expect(remote.inputs.where((input) => input.contains('ssh_host_keys')), isEmpty);
    expect(remote.removals, isEmpty);
  });

  // Harm: a setup that stopped after the import can never go on, as its file is gone and its key is another.
  test('a server that already answers with the brought key is set up further without the file', () async {
    final remote = _Server(finished(_identityKey), key: _identityKey, lies: identityMissing);
    expect(await up(remote), Exit.done, reason: '$output');
    expect(pins, everyElement(_identityKey));
  });

  // Harm: a server is set up as a new one though it was to be the lost one, or with what another window brought.
  test('a missing or another identity is refused before the first change', () async {
    for (final (key, lies, bringsAgain) in [
      (sshKey, identityMissing, true),
      (sshKey, identityAnother, true),
      (_identityKey, identityAnother, false),
      (sshKey, identityFolderForeign, false),
    ]) {
      output.clear();
      final remote = _Server(finished(_identityKey), key: key, lies: lies);
      expect(await up(remote), Exit.refused);
      expect(remote.commands, ['true', identityCheck(_digest), identityRemovalOf(_digest)]);
      expect(steps().last.fix, bringsAgain ? contains(identityNotThere) : isNot(contains(identityNotThere)));
      expect('$output', isNot(contains('OPENSSH')));
    }
  });

  // Harm: a third server is set up, or taken down, in place of the one the person confirmed.
  test('a server that answers with a third key is not touched', () async {
    final remote = _Server(finished(_identityKey), key: _thirdKey);
    expect(await up(remote), Exit.unreachable);
    expect(await run(remote, 'down', ['--identity-key', _identityKey]), isNot(Exit.done));
    expect(remote.commands, isEmpty);
    expect(pins.toSet(), {_identityKey, sshKey});
  });

  // Harm: a setup that stopped leaves private keys on the server, or its words show a key.
  for (final failing in ['inventory.yml', 'ansible-galaxy', 'ansible-playbook']) {
    test('after a failure at $failing the identity is removed and no word of the server is said', () async {
      final remote = _Server(
        [
          jsonEncode({'v': 1, 'state': 'failed', 'task': 'import', 'text': 'Import', 'msg': 'OPENSSH'}),
        ],
        key: sshKey,
        failing: failing,
      )..changes = _identityKey;
      expect(await up(remote), Exit.refused);
      expect(remote.removals, hasLength(1), reason: 'under whichever key the server answers then');
      expect('$output', isNot(contains('OPENSSH')));
      expect(steps().where((step) => step.state == StepState.refused).last.fix, isNotEmpty);
      expect(steps().where((step) => step.state == StepState.note), isEmpty);
    });
  }

  // Harm: keys that stay on the server are not mentioned.
  test('a removal that fails is said', () async {
    final remote = _Server(finished(sshKey), key: sshKey, failing: 'then rm -f "\$file"');
    expect(await up(remote), Exit.refused, reason: 'the server kept its old key');
    expect(
      steps().singleWhere((step) => step.state == StepState.note).words,
      contains('may still lie in $identityPlace'),
    );
  });

  // Harm: the window leaves the clean-up to `up` once it started, so a refusal before its run leaves the private keys.
  for (final (what, more, reachable) in [
    ('a distribution there is none of', ['--distribution', 'odd'], true),
    ('a setting that is none', ['--people', '0'], true),
    ('a server name that is none', ['--host-name', '../odd'], false),
  ]) {
    test('an up refused for $what takes the identity away, or says that it stays', () async {
      final remote = _Server([], key: sshKey);
      final code = await run(remote, 'up', ['--identity-sha256', _digest, '--identity-key', _identityKey, ...more]);
      expect(code, isNot(Exit.done));
      expect(remote.commands, reachable ? [identityRemovalOf(_digest)] : isEmpty);
      expect('$output'.contains('may still lie in'), !reachable);
    });
  }

  // Harm: a second window's refused start takes away the identity that the first one's setup is about to use.
  test('an up refused while another run holds the server takes nothing away', () async {
    final owner = await Process.start(
      Platform.resolvedExecutable,
      ['test/support/host_lock_process.dart', scratch.path, 'owner', 'down', 'orchard', 'hold'],
      environment: {'XDG_STATE_HOME': scratch.path, 'LOCALAPPDATA': scratch.path},
    );
    unawaited(owner.stdout.drain<void>());
    final errors = owner.stderr.transform(utf8.decoder).join();
    addTearDown(() async {
      owner.kill();
      await owner.exitCode;
    });
    final limit = DateTime.now().add(const Duration(seconds: 45));
    while (!await File('${scratch.path}/owner-ssh').exists()) {
      if (DateTime.now().isAfter(limit)) {
        owner.kill();
        fail('The other run did not start: ${await errors}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final remote = _Server(finished(_identityKey), key: sshKey);
    final brought = ['--identity-sha256', _digest, '--identity-key', _identityKey];
    expect(await run(remote, 'up', brought), Exit.waiting);
    expect(await run(remote, 'up', [...brought, '--distribution', 'odd']), Exit.usage);
    expect(remote.commands, isEmpty);
  });

  // Harm: two identities for one server, of which the wrong one wins; or half of one is taken for none.
  test('options that do not go together are wrong usage, before any connection', () async {
    final remote = _Server([], key: sshKey);
    for (final (verb, more) in [
      ('up', ['--identity-sha256', _digest, '--identity-key', _identityKey, '--identity-stdin']),
      ('up', ['--identity-sha256', _digest]),
      ('up', ['--identity-key', _identityKey]),
      ('up', ['--identity-sha256', 'ab', '--identity-key', _identityKey]),
      ('down', ['--identity-sha256', _digest, '--identity-key', _identityKey]),
      ('down', ['--identity-key', 'ssh-ed25519 odd']),
    ]) {
      expect(await run(remote, verb, more), Exit.usage, reason: '$more');
    }
    expect(pins, isEmpty);
  });

  // Harm: a server whose setup broke off after the import keeps Porelo for good.
  test('down takes a server that answers with either key', () async {
    for (final key in [_identityKey, sshKey]) {
      final remote = _Server([], key: key);
      expect(await run(remote, 'down', ['--identity-key', _identityKey]), Exit.done, reason: '$output');
      expect(await run(remote, 'down', ['--memberships', '--identity-key', _identityKey]), Exit.done);
    }
  });

  // Harm: the check on the server breaks in its shell, so no identity is ever found, or any file passes for it.
  test("the check's script tells the identity, none, another one and a foreign folder apart", () async {
    final place = Directory('${scratch.path}/etc/porelo-host/setup');
    final file = File('${place.path}/identity.json');
    Future<int> check(String digest) async {
      const stubs = 'stat() { printf "0:%s" "\$(command stat -c %a "\$3")"; }\n';
      final script = identityCheck(digest).replaceAll('/etc/porelo-host', '${scratch.path}/etc/porelo-host');
      return (await Process.run('sh', ['-c', '$stubs$script'])).exitCode;
    }

    Future<void> chmod(String mode, String path) async =>
        expect((await Process.run('/bin/chmod', [mode, path])).exitCode, 0);

    expect(await check(_digest), identityMissing);
    await place.create(recursive: true);
    await chmod('700', place.path);
    expect(await check(_digest), identityMissing);
    await file.writeAsString('kept');
    await chmod('600', file.path);
    final digest = sha256.convert(utf8.encode('kept')).toString();
    expect(await check(digest), 0);
    expect(await check(_digest), identityAnother);
    await chmod('644', file.path);
    expect(await check(digest), identityAnother, reason: 'others may have read or placed it');
    await chmod('600', file.path);
    await chmod('755', place.path);
    expect(await check(digest), identityFolderForeign);
  });
}
