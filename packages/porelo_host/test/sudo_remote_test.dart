import 'dart:convert';
import 'dart:io';

import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

/// Records each run and copy, answering each as done.
class _Recorded implements Remote {
  final runs = <({String user, String command, String? input})>[];
  final copies = <({String user, String from, String to})>[];

  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String line)? onLine,
  }) async {
    runs.add((user: user, command: command, input: input));
    return const RemoteResult(0, '');
  }

  @override
  Future<RemoteResult> copy(String host, String user, String from, String to) async {
    copies.add((user: user, from: from, to: to));
    return const RemoteResult(0, '');
  }
}

void main() {
  // Harm: a root step on an admitted host logs in as root, which its admins' follow closed, or loses its input.
  test("root's step logs in as the admin's login and runs through sudo, its input passed on", () async {
    final inner = _Recorded();
    await SudoRemote(inner, 'hana').run('192.0.2.7', 'root', 'cat > /var/lib/x', input: 'marker');
    final ran = inner.runs.single;
    expect(ran.user, 'hana');
    expect(ran.command, bySudo("sh -c 'cat > /var/lib/x'"));
    expect(ran.input, 'marker');
  });

  // Harm: a step for another account is turned into root's.
  test("another account's step goes as it is", () async {
    final inner = _Recorded();
    await SudoRemote(inner, 'hana').run('192.0.2.7', 'porelo', 'id -u');
    expect(inner.runs.single, (user: 'porelo', command: 'id -u', input: null));
  });

  // Harm: a copy for root opens more SSH connections than root's own, so a host that limits them blocks the person's
  // address mid-setup; or the file is lost or changed on its way.
  test("a file for root is handed over on one login's standard input and installed as root's alone", () async {
    final folder = await Directory.systemTemp.createTemp('porelo-sudo-copy-');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/c.tgz');
    final bytes = List<int>.generate(300, (i) => (i * 7) % 256);
    await file.writeAsBytes(bytes);
    final inner = _Recorded();
    final result = await SudoRemote(inner, 'hana').copy('192.0.2.7', 'root', file.path, '/var/lib/w/c.tgz');
    expect(result.exitCode, 0);
    expect(inner.copies, isEmpty, reason: 'no second connection for scp');
    final ran = inner.runs.single;
    expect(ran.user, 'hana');
    expect(ran.command, startsWith(r'said=$(sudo -n true 2>&1) || '));
    expect(ran.command, contains('exec sudo -n -- sh -c '));
    expect(ran.command, contains("install -o root -g root -m 0600"));
    expect(ran.command, contains('/var/lib/w/c.tgz'));
    expect(base64.decode(ran.input!.replaceAll('\n', '')), bytes);
  });

  test('a file that cannot be read is said, and nothing reaches the host', () async {
    final inner = _Recorded();
    final result = await SudoRemote(inner, 'hana').copy('192.0.2.7', 'root', '/nonexistent/c.tgz', '/var/lib/w/c.tgz');
    expect(result.exitCode, 1);
    expect(result.stderr, contains('/var/lib/w/c.tgz'));
    expect(inner.runs, isEmpty);
  });

  // Harm: the step's shell does not write the file it was handed, or leaves its folder behind.
  test("the copy's step writes exactly the bytes it is handed and leaves no folder", () async {
    final folder = await Directory.systemTemp.createTemp('porelo-sudo-step-');
    addTearDown(() => folder.delete(recursive: true));
    final bin = Directory('${folder.path}/bin')..createSync();
    final work = Directory('${folder.path}/work')..createSync();
    // Stand-ins: sudo runs what it is given as this account, install copies its file, mktemp makes a folder here.
    File('${bin.path}/sudo').writeAsStringSync('#!/bin/sh\n[ "\$2" = true ] && exit 0\nshift 2\nexec "\$@"\n');
    File('${bin.path}/install').writeAsStringSync('#!/bin/sh\nshift 6\nexec cp "\$1" "\$2"\n');
    File('${bin.path}/mktemp').writeAsStringSync('#!/bin/sh\nexec /usr/bin/mktemp -d "${work.path}/t.XXXXXX"\n');
    await Process.run('chmod', ['700', '${bin.path}/sudo', '${bin.path}/install', '${bin.path}/mktemp']);
    final source = File('${folder.path}/source')..writeAsBytesSync(List<int>.generate(500, (i) => i % 256));
    final target = '${folder.path}/target';
    final inner = _Recorded();
    await SudoRemote(inner, 'hana').copy('192.0.2.7', 'root', source.path, target);
    final ran = inner.runs.single;
    final process = await Process.start(
      '/bin/sh',
      ['-c', ran.command],
      environment: {'PATH': '${bin.path}:/usr/bin:/bin'},
    );
    process.stdin.write(ran.input);
    await process.stdin.close();
    expect(await process.exitCode, 0, reason: await process.stderr.transform(const SystemEncoding().decoder).join());
    expect(File(target).readAsBytesSync(), source.readAsBytesSync());
    expect(work.listSync(), isEmpty);
  });

  test('root, or a name no login has, is no admin login', () {
    for (final login in ['root', 'Hana', '-hana', 'a' * 33, 'hana;id']) {
      expect(() => SudoRemote(_Recorded(), login), throwsFormatException, reason: login);
    }
  });

  // Harm: the wrapped step's shell syntax or its standard input does not survive sudo and sh -c.
  test('a wrapped step keeps its shell syntax and reads its standard input', () async {
    final folder = await Directory.systemTemp.createTemp('porelo-sudo-remote-');
    addTearDown(() => folder.delete(recursive: true));
    final stub = File('${folder.path}/sudo');
    await stub.writeAsString('#!/bin/sh\n[ "\$2" = true ] && exit 0\nshift 2\nexec "\$@"\n');
    await Process.run('chmod', ['700', stub.path]);
    final line = bySudo('sh -c ${quoteForAShell("read word; printf '%s|%s\\n' \"\$word\" done")}');
    final process = await Process.start('/bin/sh', ['-c', line], environment: {'PATH': '${folder.path}:/usr/bin:/bin'});
    process.stdin.writeln('marker');
    await process.stdin.close();
    final out = await process.stdout.transform(const SystemEncoding().decoder).join();
    expect(await process.exitCode, 0);
    expect(out.trim(), 'marker|done');
  });
}
