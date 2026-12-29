import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_keys.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/noted_host_key.dart';

/// OpenSSH as far as these checks ask it: `ssh -G`, `ssh-keygen -F` and `-l`, `ssh-keyscan`.
class _Ssh {
  _Ssh({
    this.config = 'hostname build.example.test\nport 22\nuserknownhostsfile ~/.ssh/known_hosts ~/.ssh/known_hosts2\n',
  });

  final String config;

  /// Which `known_hosts` files know which hosts.
  final Map<String, Set<String>> knows = <String, Set<String>>{};

  /// The key those files hold for them.
  String knownKey = 'ssh-ed25519 AAAAC3Nza';

  String scanned = '|1|abc= ssh-ed25519 AAAAC3Nza\n# a comment ssh-keyscan prints\n';

  /// What it offers by the kind asked for, where a test sets it, in place of [scanned].
  Map<String, String>? offers;

  /// What `ssh-keyscan` says beside its keys.
  String scanSaid = '';
  final List<List<String>> ran = <List<String>>[];
  String? given;

  Future<ProcessResult> run(List<String> command, {String? input}) async {
    ran.add(command);
    ProcessResult answer(int code, [String out = '', String err = '']) => ProcessResult(0, code, out, err);
    switch (command) {
      case ['ssh', '-G', '--', _]:
        return answer(0, config);
      case ['ssh-keygen', '-F', final host, '-f', final file]:
        final found = (knows[file] ?? const <String>{}).contains(host);
        return answer(found ? 0 : 1, found ? '# Host $host found: line 3\n|1|old= $knownKey\n' : '');
      case ['ssh-keyscan', '-T', _, '-t', final kind, ...]:
        final offered = offers?[kind];
        if (offers != null) return answer(offered == null ? 1 : 0, '# build:22 SSH-2.0-OpenSSH\n${offered ?? ''}');
        return answer(scanned.isEmpty ? 1 : 0, scanned, scanSaid);
      case ['ssh-keygen', '-l', '-f', '-']:
        given = input;
        final kind = input!.contains('ssh-rsa') ? 'RSA' : 'ED25519';
        return answer(0, '256 SHA256:fingerprint build.example.test ($kind)\n');
      default:
        return answer(0);
    }
  }
}

void main() {
  knownWithAnotherTests();
  test('Windows host key checks and replacement use its OpenSSH instead of a program on PATH', () async {
    final home = Directory.systemTemp.createTempSync('host-keys-');
    addTearDown(() => home.deleteSync(recursive: true));
    final file = '${home.path}/known_hosts';
    File(file).writeAsStringSync('');
    final ssh = _Ssh(config: 'hostname build.example.test\nport 22\nuserknownhostsfile $file\n')
      ..knows[file] = <String>{'build.example.test'}
      ..knownKey = 'ssh-ed25519 AAAAoldmachine';
    final programs = <String>[windowsOpenSsh('ssh'), windowsOpenSsh('ssh-keygen')];
    final ran = <List<String>>[];
    final keys = SshHostKeys(
      home: home.path,
      on: Desk.of('windows', const <String, String>{'SystemRoot': r'D:\Windows'}),
      run: (command, {input}) async {
        ran.add(command);
        final index = programs.indexOf(command.first);
        if (index < 0) throw StateError('Unexpected executable: ${command.first}');
        if (command.last == 'exit') {
          noteTheKey(command, '|1|abc= ssh-ed25519 AAAAC3Nza');
          return ProcessResult(0, 255, '', 'Permission denied (publickey).');
        }
        return ssh.run(<String>[
          <String>['ssh', 'ssh-keygen'][index],
          ...command.skip(1),
        ], input: input);
      },
    );
    final check = await keys.check('build');
    expect(check.changed, isTrue);
    expect(check.fingerprints, isNotEmpty);
    await keys.accept(check);
    expect(ran.map((command) => command.first).toSet(), programs.toSet());
    expect(ran.where((command) => command.contains('-R')).single.first, programs[1]);
    expect(File(file).readAsStringSync(), contains(ssh.scanned.split('\n').first));
  });

  test('an unknown host is scanned on the port ssh will use, and its fingerprints are shown', () async {
    final ssh = _Ssh();

    final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('alice@build');

    expect(check.known, isFalse);
    expect(check.host, 'build.example.test', reason: 'the alias was not resolved');
    expect(
      ssh.ran,
      anyElement(
        equals(<String>['ssh-keyscan', '-T', '10', '-t', 'ed25519', '-H', '-p', '22', '--', 'build.example.test']),
      ),
    );
    expect(check.scanned, <String>['|1|abc= ssh-ed25519 AAAAC3Nza'], reason: 'a comment would be written');
    expect(check.fingerprints.single, contains('SHA256:fingerprint'));
    expect(ssh.given, contains('ssh-ed25519 AAAAC3Nza'), reason: 'the fingerprints are of other keys');
  });

  test('a host known in any of the files ssh reads, with the key it shows, is not asked about', () async {
    final ssh = _Ssh()..knows['/home/somebody/.ssh/known_hosts2'] = <String>{'build.example.test'};

    final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('build');

    expect(check.known, isTrue);
    expect(check.changed, isFalse);
  });

  // A rented server's address given to a new machine: the old key is known, and it is not this one.
  test('a known host showing another key is said to have changed, and nothing is decided', () async {
    final ssh = _Ssh()
      ..knows['/home/somebody/.ssh/known_hosts'] = <String>{'build.example.test'}
      ..knownKey = 'ssh-ed25519 AAAAoldmachine';

    final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('build');

    expect(check.known, isFalse);
    expect(check.changed, isTrue);
    expect(check.knownIn, <String>['/home/somebody/.ssh/known_hosts']);
    expect(check.fingerprints.single, contains('SHA256:fingerprint'));
  });

  test('off port 22 the host is named the way known_hosts names it', () async {
    final ssh = _Ssh(config: 'hostname 203.0.113.10\nport 2222\nuserknownhostsfile ~/.ssh/known_hosts\n')
      ..knows['/home/somebody/.ssh/known_hosts'] = <String>{'203.0.113.10'};

    final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('rented');

    expect(check.host, '[203.0.113.10]:2222');
    expect(check.known, isFalse, reason: 'the key for port 22 stood in for port 2222');
    expect(
      ssh.ran,
      anyElement(
        equals(<String>['ssh-keyscan', '-T', '10', '-t', 'ed25519', '-H', '-p', '2222', '--', '203.0.113.10']),
      ),
    );
  });

  test('a host that offers no key says so, and there is nothing to trust', () async {
    final ssh = _Ssh()..scanned = '';

    final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('build');

    expect(
      check.problem,
      'No SSH host key came back from build.example.test. Is it reachable, and is ssh running there?',
    );
    expect(check.scanned, isEmpty);
  });

  // Harm: a person is told that a machine which is up cannot be reached, and looks for the fault in the wrong place.
  test('where ssh-keyscan says why no key came, its words are shown and nothing is guessed', () async {
    final ssh = _Ssh()
      ..scanned = ''
      ..scanSaid = 'build.example.test: Connection closed by remote host\n';

    final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('build');

    expect(
      check.problem,
      'No SSH host key came back from build.example.test. '
      'ssh-keyscan said: build.example.test: Connection closed by remote host',
    );
  });

  // Harm: a machine trusted long ago by its RSA or ECDSA key is asked about again, or said to have changed.
  test('a machine trusted by another kind of key is recognized by that kind, in one connection', () async {
    const offered = {
      'ed25519': '|1|a= ssh-ed25519 AAAAnew\n',
      'ecdsa': '|1|a= ecdsa-sha2-nistp256 AAAAsame\n',
      'rsa': '|1|a= ssh-rsa AAAAsame\n',
    };
    for (final (key, kind) in [('ssh-rsa AAAAsame', 'rsa'), ('ecdsa-sha2-nistp256 AAAAsame', 'ecdsa')]) {
      final ssh = _Ssh()
        ..knows['/home/somebody/.ssh/known_hosts'] = <String>{'build.example.test'}
        ..knownKey = key
        ..offers = offered;

      final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('build');

      expect((check.known, check.changed, check.problem), (true, false, null), reason: kind);
      expect([for (final each in ssh.ran.where((each) => each.first == 'ssh-keyscan')) each[4]], [kind]);
    }
  });

  // Harm: a server that has no Ed25519 key cannot be trusted at all.
  test('a server without an Ed25519 key is asked about with the kind it has', () async {
    final ssh = _Ssh()..offers = const {'rsa': '|1|a= ssh-rsa AAAAonly\n'};

    final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('build');

    expect((check.known, check.changed, check.problem), (false, false, null));
    expect(check.scanned, ['|1|a= ssh-rsa AAAAonly']);
    expect(check.fingerprints.single, endsWith('(RSA)'));
    expect(check.keyFile, '/etc/ssh/ssh_host_rsa_key.pub');
  });

  // Harm: a machine trusted by its RSA key is said to have changed, as a line for an authority or a revoked key of
  // another kind stands beside it, and replacing the key takes that line away too.
  test('a marked line does not choose the kind that is asked for', () async {
    for (final mark in ['@cert-authority', '@revoked']) {
      final ssh = _Ssh()
        ..knows['/home/somebody/.ssh/known_hosts'] = <String>{'build.example.test'}
        ..knownKey = 'ssh-rsa AAAAsame\n$mark |1|old= ssh-ed25519 AAAAother'
        ..offers = const {'ed25519': '|1|a= ssh-ed25519 AAAAnew\n', 'rsa': '|1|a= ssh-rsa AAAAsame\n'};

      final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('build');

      expect((check.known, check.changed), (true, false), reason: mark);
    }
  });

  // Harm: the key a person trusted is one their ssh never takes for this machine, so the login still fails.
  test('only a kind the ssh configuration allows is asked for', () async {
    final ssh = _Ssh(config: 'hostname build.example.test\nport 22\nhostkeyalgorithms rsa-sha2-512,rsa-sha2-256\n')
      ..offers = const {'ed25519': '|1|a= ssh-ed25519 AAAAnew\n', 'rsa': '|1|a= ssh-rsa AAAAonly\n'};

    final check = await SshHostKeys(run: ssh.run, home: '/home/somebody').check('build');

    expect(check.scanned, ['|1|a= ssh-rsa AAAAonly']);
  });

  test('accepting appends exactly what was scanned, owner-only', () async {
    final home = Directory.systemTemp.createTempSync('host-keys-');
    addTearDown(() => home.deleteSync(recursive: true));
    File('${(Directory('${home.path}/.ssh')..createSync()).path}/known_hosts').writeAsStringSync('existing line\n');

    await SshHostKeys(home: home.path).accept(
      const HostKeyCheck(
        destination: 'build',
        host: 'build.example.test',
        known: false,
        scanned: <String>['|1|abc= ssh-ed25519 AAAAC3Nza'],
      ),
    );

    expect(File('${home.path}/.ssh/known_hosts').readAsStringSync(), 'existing line\n|1|abc= ssh-ed25519 AAAAC3Nza\n');
  });

  // Linux only: it reads the file's mode, which Windows does not keep.
  test('a first known_hosts is made owner-only', () async {
    final home = Directory.systemTemp.createTempSync('host-keys-');
    addTearDown(() => home.deleteSync(recursive: true));

    await SshHostKeys(home: home.path).accept(
      const HostKeyCheck(
        destination: 'build',
        host: 'build.example.test',
        known: false,
        scanned: <String>['|1|abc= ssh-ed25519 AAAAC3Nza'],
      ),
    );

    expect(FileStat.statSync('${home.path}/.ssh').mode & 0x1FF, 0x1C0); // 700
    expect(FileStat.statSync('${home.path}/.ssh/known_hosts').mode & 0x1FF, 0x180); // 600
  }, tags: 'linux');

  test('replacing a changed key takes the old one out first, then keeps the new one', () async {
    final home = Directory.systemTemp.createTempSync('host-keys-');
    addTearDown(() => home.deleteSync(recursive: true));
    final file = File('${(Directory('${home.path}/.ssh')..createSync()).path}/known_hosts')
      ..writeAsStringSync('203.0.113.10 ssh-ed25519 AAAAoldmachine\nother.example ssh-ed25519 AAAAkeep\n');

    await SshHostKeys(home: home.path).accept(
      HostKeyCheck(
        destination: 'root@203.0.113.10',
        host: '203.0.113.10',
        known: false,
        changed: true,
        knownIn: <String>[file.path],
        scanned: const <String>['203.0.113.10 ssh-ed25519 AAAAnewmachine'],
      ),
    );

    final now = file.readAsStringSync();
    expect(now, isNot(contains('AAAAoldmachine')));
    expect(now, contains('other.example ssh-ed25519 AAAAkeep'), reason: 'another host was taken out');
    expect(now, contains('AAAAnewmachine'));
  });

  test('a trusted key goes where ssh will look for it, not always into ~/.ssh/known_hosts', () async {
    // A UserKnownHostsFile of its own is honored when checking, so it is where accepting writes too.
    final home = Directory.systemTemp.createTempSync('host-keys-');
    addTearDown(() => home.deleteSync(recursive: true));
    final own = '${home.path}/keys/hosts';
    final ssh = _Ssh(config: 'hostname build.example.test\nport 22\nuserknownhostsfile $own ~/.ssh/known_hosts\n');
    final keys = SshHostKeys(run: ssh.run, home: home.path);

    await keys.accept(await keys.check('build'));

    expect(File(own).readAsStringSync(), '|1|abc= ssh-ed25519 AAAAC3Nza\n');
    expect(File('${home.path}/.ssh/known_hosts').existsSync(), isFalse);
  });

  // Harm: a person whose folder is named after their full name has the key looked up in the wrong files, and written
  // to a file named after their first name, or not at all.
  for (final (named, files) in const <(String, List<String>)>[
    ('/home/Max Muster/.ssh/known_hosts', ['/home/Max Muster/.ssh/known_hosts']),
    ('~/my keys/known_hosts', ['/home/somebody/my keys/known_hosts']),
    ('C:/Users/Max Muster/.ssh/known_hosts', ['C:/Users/Max Muster/.ssh/known_hosts']),
    (r'C:\Users\Max Muster/.ssh/known_hosts', [r'C:\Users\Max Muster/.ssh/known_hosts']),
    ('/k/known_hosts /k/known_hosts2', ['/k/known_hosts', '/k/known_hosts2']),
    (
      'C:/Users/Max Muster/.ssh/known_hosts C:/Users/Max Muster/.ssh/known_hosts2 ~/a b /c d',
      ['C:/Users/Max Muster/.ssh/known_hosts', 'C:/Users/Max Muster/.ssh/known_hosts2', '/home/somebody/a b', '/c d'],
    ),
  ]) {
    test('the files ssh names as "$named" are asked whole, and the first is written to', () async {
      final ssh = _Ssh(config: 'hostname 192.0.2.7\nport 22\nuserknownhostsfile $named\n')
        ..knows[files.last] = <String>{'192.0.2.7'}
        ..knownKey = 'ssh-ed25519 AAAAoldserver';
      final keys = SshHostKeys(run: ssh.run, home: '/home/somebody');
      List<String> asked() => [
        for (final command in ssh.ran)
          if (command case ['ssh-keygen', '-F', _, '-f', final file]) file,
      ];

      final check = await keys.check('build');
      expect(asked(), files);
      expect(check.writeTo, files.first);
      expect(check.knownIn, [files.last]);

      ssh.ran.clear();
      final known = await keys.knownWithAnother('192.0.2.7', 'ssh-ed25519 AAAAnewserver');
      expect(asked(), files);
      expect(known?.files, [files.last]);
    });
  }

  // Harm: as above, seen in the file the accepted key lands in.
  test('a trusted key lands in the file whose folder has a blank', () async {
    final home = Directory.systemTemp.createTempSync('host keys-');
    addTearDown(() => home.deleteSync(recursive: true));
    final own = '${home.path}/Max Muster/known_hosts';
    final ssh = _Ssh(config: 'hostname build.example.test\nport 22\nuserknownhostsfile $own ${own}2\n');
    final keys = SshHostKeys(run: ssh.run, home: home.path);

    await keys.accept(await keys.check('build'));

    expect(File(own).readAsStringSync(), '|1|abc= ssh-ed25519 AAAAC3Nza\n');
    expect(
      [for (final each in home.listSync(recursive: true).whereType<File>()) each.path.replaceAll(r'\', '/')],
      [own.replaceAll(r'\', '/')],
    );
  });

  // Harm: a key accepted by a slip stays, or taking it out takes another machine's line or loses the key it replaced.
  test('an accepted key is dropped alone, and what it replaced is there again', () async {
    final home = Directory.systemTemp.createTempSync('host-keys-');
    addTearDown(() => home.deleteSync(recursive: true));
    final file = File('${home.path}/known_hosts')..writeAsStringSync('other.example.test ssh-ed25519 AAAAother\n');
    final ssh = _Ssh(config: 'hostname build.example.test\nport 22\nuserknownhostsfile ${file.path}\n')
      ..knows[file.path] = <String>{'build.example.test'}
      ..knownKey = 'ssh-ed25519 AAAAbefore';
    final keys = SshHostKeys(run: ssh.run, home: home.path);
    final check = await keys.check('build');
    expect(check.changed, isTrue);
    await keys.accept(check);
    expect(file.readAsStringSync(), contains('AAAAC3Nza'));
    await keys.drop(check);
    expect(file.readAsStringSync(), 'other.example.test ssh-ed25519 AAAAother\n|1|old= ssh-ed25519 AAAAbefore\n');
  });
}

// Harm: an address given again to a new server is known with the old server's key, nothing says so, and the first
// login from the person's own terminal fails, or the old line is removed before anything was compared.
void knownWithAnotherTests() {
  group('an address known with another key', () {
    // Harm: a provider's reused address runs into the deleted server's key with no word of why, or the old line is
    // taken out before the new key was compared.
    test('is found, with the other key\'s fingerprint and the file that holds it', () async {
      final ssh = _Ssh(config: 'hostname 192.0.2.7\nport 22\nuserknownhostsfile /k/known_hosts /k/known_hosts2\n')
        ..knows['/k/known_hosts'] = <String>{'192.0.2.7'}
        ..knownKey = 'ssh-ed25519 AAAAoldserver';
      final keys = SshHostKeys(run: ssh.run, home: '/home/tester');
      final known = await keys.knownWithAnother('192.0.2.7', 'ssh-ed25519 AAAAnewserver');
      expect(known, isNotNull);
      expect(known!.files, ['/k/known_hosts']);
      expect(known.fingerprints, ['256 SHA256:fingerprint build.example.test (ED25519)']);
      expect(ssh.given, contains('AAAAoldserver'));
      expect(ssh.ran.where((each) => each.contains('-R')), isEmpty, reason: 'finding removes nothing');
      await keys.forget(known);
      expect(ssh.ran.last, ['ssh-keygen', '-R', '192.0.2.7', '-f', '/k/known_hosts']);
    });

    // Harm: the person is told of another server, and their entry is taken out, when the server is the one they know.
    test('the same key known is no other key', () async {
      final ssh = _Ssh(config: 'hostname 192.0.2.7\nport 22\nuserknownhostsfile /k/known_hosts\n')
        ..knows['/k/known_hosts'] = <String>{'192.0.2.7'}
        ..knownKey = 'ssh-ed25519 AAAAsame';
      expect(
        await SshHostKeys(run: ssh.run, home: '/home/tester').knownWithAnother('192.0.2.7', 'ssh-ed25519 AAAAsame'),
        isNull,
      );
    });

    // Harm: the same server's key of another type reads as another server, and every line for it is taken out.
    test('a key of another type is no other key', () async {
      final ssh = _Ssh(config: 'hostname 192.0.2.7\nport 22\nuserknownhostsfile /k/known_hosts\n')
        ..knows['/k/known_hosts'] = <String>{'192.0.2.7'}
        ..knownKey = 'ssh-rsa AAAArsaofthesameserver';
      expect(
        await SshHostKeys(run: ssh.run, home: '/home/tester').knownWithAnother('192.0.2.7', 'ssh-ed25519 AAAAsame'),
        isNull,
      );
    });
  });

  // Harm: a server that shows its key and then says nothing leaves the check of a machine waiting for good.
  test('a program that never ends is ended, and reads as no answer', () async {
    final clock = Stopwatch()..start();
    final ran = await SshHostKeys.runBounded(['sleep', '60'], limit: const Duration(milliseconds: 200));
    expect(ran.exitCode, isNot(0));
    expect(ran.stdout, isEmpty);
    expect(clock.elapsed, lessThan(const Duration(seconds: 30)));
  }, testOn: '!windows');

  test('a program is given its input and answers what it printed', () async {
    final ran = await SshHostKeys.runBounded(['cat'], input: 'marker');
    expect((ran.exitCode, ran.stdout), (0, 'marker'));
  }, testOn: '!windows');
}
