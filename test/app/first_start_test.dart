@TestOn('linux')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart' show Trial;
import 'package:porelo_frontend/src/app/first_start.dart';
import 'package:porelo_frontend/src/app/machines.dart' show Machine;

void main() {
  late Directory home;
  setUp(() async => home = await Directory.systemTemp.createTemp('first-start-'));
  tearDown(() => home.delete(recursive: true));

  /// A program of the machine's, as a script in the folder looked in first.
  Future<void> program(String name, String script) async {
    final file = await File('${home.path}/bin/$name').create(recursive: true);
    await file.writeAsString('#!/bin/sh\n$script\n');
    await Process.run('chmod', ['755', file.path]);
  }

  final asked = <String>[];
  setUp(asked.clear);

  Future<ProcessResult> there(String command, {String? input, void Function(String line)? onLine}) async {
    asked.add(command);
    final process = await Process.start(
      'sh',
      // The machine's own root folder is not a test's to read.
      ['-c', command.replaceAll('/root/', '${home.path}/root/')],
      environment: {
        'HOME': '${home.path}/account',
        'PATH': '${home.path}/bin:/usr/bin:/bin',
        'SSH_CONNECTION': '198.51.100.7 50022 203.0.113.10 22',
      },
    );
    process.stdin.write(input ?? '');
    await process.stdin.close();
    final out = utf8.decodeStream(process.stdout);
    final err = utf8.decodeStream(process.stderr);
    return ProcessResult(process.pid, await process.exitCode, await out, await err);
  }

  FirstStart starting({bool root = false, Trial? trial, int? slots = 1}) {
    final start = FirstStart(
      account: 'agents',
      asTheAccount: there,
      asRoot: root ? there : null,
      agents: const {'porelo-agent-pi': 'Pi'},
      machineFor: (uid) => Machine(name: 'build', socketPath: '/run/user/$uid/porelo/porelod.sock'),
      trying: (machine) async => trial ?? const Trial(reached: true, words: 'Reached it.'),
      countKeyslots: (machine) async => slots,
    );
    addTearDown(start.dispose);
    return start;
  }

  Future<(String, String)> key(String name) async {
    final path = '${home.path}/$name';
    await Process.run('ssh-keygen', ['-q', '-t', 'ed25519', '-N', '', '-C', name, '-f', path]);
    final print = await Process.run('ssh-keygen', ['-lf', '$path.pub']);
    return ((await File('$path.pub').readAsString()).trim(), '${print.stdout}'.split(' ')[1]);
  }

  Future<File> rootLetsIn(List<String> keys, String loggedIn) async {
    await (await File('${home.path}/root/.ssh/authorized_keys').create(recursive: true))
        .writeAsString('${keys.join('\n')}\n');
    await Directory('${home.path}/account').create();
    await program('runuser', r'while [ "$1" != -- ]; do shift; done; shift; exec "$@"');
    await program(
      'journalctl',
      "echo 'Accepted publickey for root from 198.51.100.7 port 50022 ssh2: ED25519 $loggedIn'\n"
          "echo 'Accepted publickey for root from 198.51.100.7 port 5002 ssh2: ED25519 SHA256:another'",
    );
    return File('${home.path}/account/.ssh/authorized_keys');
  }

  // Harm: everybody whose key root lets in, the server's provider among them, is let into the account with the vault.
  test('of the keys root lets in, the one that logged in alone is let in for the account, and once', () async {
    final (mine, print) = await key('mine');
    final (other, _) = await key('other');
    final let = await rootLetsIn([other, mine], print);
    final start = starting(root: true);
    await start.prepare();
    expect(start.problem, isNull);
    expect(await let.readAsString(), '$mine\n');
    expect((await let.stat()).modeString(), 'rw-------');
    await start.prepare();
    expect(await let.readAsString(), '$mine\n');
  });

  test('where the key that logged in cannot be told, nobody is let in', () async {
    final (other, _) = await key('other');
    final let = await rootLetsIn([other], 'SHA256:unknown');
    final start = starting(root: true);
    await start.prepare();
    expect(start.problem, contains('which key logged in'));
    expect(await let.exists(), isFalse);
    expect(start.machine, isNull);
  });

  test('a person who logs in as the account changes nothing there', () async {
    final start = starting();
    await start.prepare();
    expect(asked, ['id -u']);
    expect(start.machine?.socketPath, matches(r'^/run/user/\d+/porelo/porelod\.sock$'));
  });

  Future<void> answers({required String network, bool installed = true}) async {
    await program('dpkg-query', installed ? 'echo installed' : 'exit 1');
    await program('porelo', "cat <<'END'\n{\"findings\":[$network]}\nEND");
  }

  test('with every check passed it is done', () async {
    await answers(network: '{"check":"network block","state":"OK"}');
    final start = starting();
    await start.prepare();
    await start.check();
    expect(
      [for (final check in start.checks) check.title],
      ['Porelo is installed and runs', 'The vault is set up', 'Pi is installed', 'The network of a task is shut off'],
    );
    expect(start.isDone, isTrue);
  });

  // Harm: a person whose setup went well is left with an open question that asks nothing of them.
  test('before the first task image nothing is left to do about the network', () async {
    await answers(
      network: '{"check":"network block","state":"UNKNOWN","detail":"no task image is built here yet, so"}',
    );
    final start = starting();
    await start.prepare();
    await start.check();
    expect(start.checks.last.title, endsWith('when the first task image is built. There is nothing to do now.'));
    expect((start.checks.last.passed, start.checks.last.words, start.isDone), (null, '', true));
  });

  // Harm: a machine is called ready whose tasks reach the whole network, or whose vault nobody made.
  test('a check that failed keeps it from being done', () async {
    await answers(network: '{"check":"network block","state":"MISSING","detail":"no hook"}');
    final open = starting();
    await open.prepare();
    await open.check();
    expect(open.isDone, isFalse);
    expect(open.checks.last.words, 'no hook');

    await answers(network: '{"check":"network block","state":"OK"}', installed: false);
    final bare = starting(slots: 0);
    await bare.prepare();
    await bare.check();
    expect(bare.isDone, isFalse);
    expect([for (final check in bare.checks) check.passed], [true, false, false, true]);
  });

  // Harm: an agent the person chose stands there as installed though nobody could ask the machine.
  test('where the packages could not be asked for, no agent is said to be there', () async {
    await answers(network: '{"check":"network block","state":"OK"}');
    final start = FirstStart(
      account: 'agents',
      asTheAccount: (command, {input, onLine}) async =>
          command.startsWith('for p in') ? ProcessResult(0, 255, '', '') : there(command, input: input, onLine: onLine),
      agents: const {'porelo-agent-pi': 'Pi'},
      machineFor: (uid) => Machine(name: 'build', socketPath: '/run/user/$uid/porelo/porelod.sock'),
      trying: (machine) async => const Trial(reached: true, words: 'Reached it.'),
      countKeyslots: (machine) async => 1,
    );
    addTearDown(start.dispose);
    await start.prepare();
    await start.check();
    final pi = start.checks.singleWhere((check) => check.title.startsWith('Pi '));
    expect(pi.passed, isNull);
    expect(pi.words, contains('could not be asked'));
  });

  test('a network nobody can know before the first image keeps nobody from going on', () async {
    await answers(network: '{"check":"network block","state":"UNKNOWN","detail":"no task image is built here yet"}');
    final start = starting();
    await start.prepare();
    await start.check();
    expect(start.checks.last.passed, isNull);
    expect(start.isDone, isTrue);
  });

  test('a daemon that does not answer is the one thing said', () async {
    final start = starting(trial: const Trial(reached: false, words: 'Nothing answered.'));
    await start.prepare();
    await start.check();
    expect(start.checks, hasLength(1));
    expect(start.checks.single.words, 'Nothing answered.');
    expect(start.isDone, isFalse);
  });
}
