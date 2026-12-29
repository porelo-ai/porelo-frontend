import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/root_way.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../support/entry_process.dart';
import '../support/kept_host.dart';

const _overSsh = Machine(
  name: 'build',
  socketPath: '/unused/build.sock',
  host: 'runner@203.0.113.10',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);
const _hostKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
const _personKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

void main() {
  late EntryProcess process;
  Future<RootEnded> run(RootWay way, {String? password, int code = 0, String prints = '', String says = ''}) {
    final ended = way.run(
      ['/bin/sh', '/a file', "it's"],
      most: 8,
      password: password,
      start: (command) async {
        process = EntryProcess(command)
          ..raw(utf8.encode(prints))
          ..say(says)
          ..end(code);
        return process;
      },
    );
    return ended;
  }

  // Harm: a word of the command is split or run by the far shell, as root.
  test('over ssh sudo runs the program where it asks nothing, each word quoted', () async {
    final way = RootWay.to(_overSsh).way!;
    final ended = await run(way, code: RootWay.wantsPassword);
    expect(process.command.sublist(process.command.length - 2).first, 'runner@203.0.113.10');
    expect(process.command.last, endsWith(r"porelo /bin/sh '/a file' 'it'\''s'"));
    expect(process.command, containsAllInOrder(['-o', 'BatchMode=yes']));
    expect(way.asksForPassword(ended, given: false), isTrue);
  });

  // Harm: a server set up as root is reached as the account that runs work, which has no sudo and no password.
  test('the login that becomes root there is taken, where the machine keeps one', () async {
    final way = RootWay.to(_overSsh.withRootLogin('root@203.0.113.10')).way!;
    await run(way);
    expect(process.command[process.command.length - 2], 'root@203.0.113.10');
    expect(RootWay.to(_overSsh.withRootLogin('-oProxyCommand=x')).way, isNotNull);
    await run(RootWay.to(_overSsh.withRootLogin('-oProxyCommand=x')).way!);
    expect(process.command.join(' '), isNot(contains('ProxyCommand')));
  });

  // Harm: a password is asked for that nobody has.
  test('an account in no group of sudo is not asked for a password, but for another login', () async {
    final way = RootWay.to(_overSsh).way!;
    final ended = await run(way);
    final folder = Directory.systemTemp.createTempSync('porelo-groups-');
    addTearDown(() => folder.deleteSync(recursive: true));
    Future<int> endsWith(String groups) async {
      for (final MapEntry(key: name, value: says) in {
        'id': 'if [ "\$1" = -u ]; then echo 1000; else echo "$groups"; fi',
        'sudo': 'exit 1',
      }.entries) {
        final file = File('${folder.path}/$name')..writeAsStringSync('#!/bin/sh\n$says\n');
        Process.runSync('chmod', ['700', file.path]);
      }
      final there = await Process.run(
        '/bin/sh',
        ['-c', process.command.last],
        environment: {'PATH': '${folder.path}:/usr/bin:/bin'},
      );
      return there.exitCode;
    }

    expect(await endsWith('agents'), RootWay.wantsALogin);
    expect(await endsWith('rowan sudo'), RootWay.wantsPassword);
    expect(way.asksForALogin(ended), isFalse);
    expect(way.asksForALogin((code: RootWay.wantsALogin, printed: const [], said: '')), isTrue);
    expect(way.asksForALogin((code: 255, printed: const [], said: 'x: Permission denied (publickey).')), isTrue);
    expect(way.asksForALogin((code: 255, printed: const [], said: 'Connection timed out')), isFalse);
  }, testOn: '!windows');

  // Harm: the administrator password stands in the process list of both computers.
  test('the password goes on standard input alone', () async {
    final way = RootWay.to(_overSsh).way!;
    final ended = await run(way, password: 'open sesame', code: 1, says: 'sudo: 1 incorrect password attempt\n');
    expect(process.command.join(' '), isNot(contains('sesame')));
    expect(process.command.last, startsWith("sudo -S -p '' -- "));
    expect(utf8.decode(process.given), 'open sesame\n');
    expect(way.asksForPassword(ended, given: true), isTrue);
    expect(way.asksForPassword((code: 1, printed: const [1], said: 'sudo: x'), given: true), isFalse);
  });

  // Harm: more than an answer can be is cut to something that reads as one.
  test('what is printed is kept byte for byte, and one byte more than the most shows that there was more', () async {
    final ended = await run(RootWay.to(_overSsh).way!, prints: '0123456789', says: 'a word\n');
    expect(utf8.decode(ended.printed), '012345678');
    expect(ended.said, 'a word');
  });

  // Harm: a server set up here is reached over a key nobody checked, or with a login that is not root's.
  test('a server set up here is reached as root by the host keys its setup kept', () async {
    const record = HostUpRecord(
      hostName: 'orchard',
      givenAddress: '203.0.113.7',
      givenHostKey: _hostKey,
      publicKey: _personKey,
    );
    const server = Machine(
      name: 'orchard',
      kind: 'host',
      hostProject: 'orchard',
      host: 'anna@203.0.113.7',
      remoteSocket: '/run/user/1000/porelo/porelod.sock',
      socketPath: '/unused/o.sock',
    );
    final way = RootWay.to(server, record: record).way!;
    String? known;
    await way.run(
      const ['id'],
      most: 8,
      start: (command) async {
        final option = command.firstWhere((each) => each.startsWith('UserKnownHostsFile='));
        known = File(option.split('=').last.replaceAll('"', '')).readAsStringSync();
        return process = EntryProcess(command)..end(0);
      },
    );
    expect(known, '203.0.113.7 $_hostKey\n');
    expect(process.command, containsAllInOrder(['root@203.0.113.7', 'id']));
    expect(process.command, contains('StrictHostKeyChecking=yes'));
    expect(RootWay.to(server).why, contains('nothing was kept'));
  });

  // Harm: a script runs as root on another machine than the card names, trusted by nothing the card pins.
  test('a row whose card and host disagree gets no way to root, in the words its connection refuses with', () {
    final card = HostCardSsh(
      name: 'orchard',
      address: '203.0.113.7',
      sshPort: 22,
      hostKey: _hostKey,
      login: 'anna',
      publicKey: _personKey,
    );
    final right = Machine.fromHostCard(card, socketPath: '/unused/orchard.sock', sshConfig: '/cards/orchard');
    expect(RootWay.to(right, rootOffered: true).way, isNotNull);
    final wrong = Machine.fromStored({...right.stored, 'host': 'other.example.org'});
    expect(wrong.whyNotReachableHere, isNotNull);
    for (final record in [null, signedSetup]) {
      final (:way, :why) = RootWay.to(wrong, record: record, rootOffered: true);
      expect(way, isNull);
      expect(why, wrong.whyNotReachableHere);
    }
  });

  // Harm: the button stands there on a machine nothing here can run a command on, and fails.
  test('there is no way over a socket somebody else forwards, nor to an address ssh reads as an option', () {
    final forwarded = RootWay.to(const Machine(name: 'far', socketPath: '/tmp/far.sock'));
    expect(forwarded.way, isNull);
    expect(forwarded.why, contains('somebody else forwards'));
    final option = RootWay.to(
      const Machine(name: 'odd', socketPath: '/unused', host: '-oProxyCommand=x', remoteSocket: '/r'),
    );
    expect(option.way, isNull);
  });

  test('this computer asks through pkexec', () async {
    final here = Machine.local(environment: const {'XDG_RUNTIME_DIR': '/run/user/1000'});
    if (!here.isThisComputer) return markTestSkipped('this computer is named another way here');
    await run(RootWay.to(here).way!);
    expect(process.command, ['pkexec', '/bin/sh', '/a file', "it's"]);
  }, testOn: 'linux');

  test('a program that cannot start is answered, not thrown', () async {
    final ended = await RootWay.to(_overSsh).way!
        .run(const ['id'], most: 8, start: (command) async => throw ProcessException('ssh', const [], 'not there'));
    expect(ended.code, isNull);
    expect(ended.said, 'not there');
  });
}
