import 'dart:io';

import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

/// Runs [line] in a POSIX shell here, where `sudo` is the stand-in [sudo] prints and exits with.
Future<ProcessResult> _runWith(String line, {required String sudo}) async {
  final folder = await Directory.systemTemp.createTemp('porelo-sudo-');
  addTearDown(() => folder.delete(recursive: true));
  final stub = File('${folder.path}/sudo');
  await stub.writeAsString('#!/bin/sh\n$sudo\n');
  await Process.run('chmod', ['700', stub.path]);
  return Process.run('/bin/sh', ['-c', line], environment: {'PATH': '${folder.path}:/usr/bin:/bin'});
}

void main() {
  // Harm: a root step on a card host logs in as root, or waits for a password nobody sees.
  test('a root step runs the command through sudo that never asks', () {
    final line = bySudo(poreloHostCommand('org status --json'));
    expect(line, startsWith(r'said=$(sudo -n true 2>&1) || '));
    expect(line, endsWith('exec sudo -n -- ${poreloHostCommand('org status --json')}'));
    expect(line, isNot(contains('root@')));
  });

  // Harm: a refused sudo is shown as the command's own failure, or without what sudo said.
  test("a refused sudo is said with sudo's own words, naming the host and the login", () async {
    final ran = await _runWith(bySudo('echo marker'), sudo: 'echo "sudo: a password is required" >&2; exit 1');
    expect(ran.exitCode, 1);
    expect(ran.stdout, isEmpty, reason: 'nothing ran after sudo refused');
    expect(
      sudoRefusal('orchard', 'hana', ran.exitCode, '${ran.stderr}'),
      'orchard refused root to hana: sudo said: sudo: a password is required',
    );
  });

  // Harm: the command's own failure after sudo let it run is blamed on sudo.
  test("the command's own failure is no refusal by sudo", () async {
    final ran = await _runWith(
      bySudo(r"sh -c 'echo it failed >&2; exit 1'"),
      sudo: r'[ "$2" = true ] && exit 0; shift 2; exec "$@"',
    );
    expect(ran.exitCode, 1);
    expect(sudoRefusal('orchard', 'hana', ran.exitCode, '${ran.stderr}'), isNull);
  });

  // Harm: the stand-in hides a real run's output, so the test proves nothing about a run sudo lets through.
  test('a run sudo lets through gives its own output and exit', () async {
    final ran = await _runWith(bySudo('echo marker'), sudo: r'[ "$2" = true ] && exit 0; shift 2; exec "$@"');
    expect(ran.exitCode, 0);
    expect('${ran.stdout}'.trim(), 'marker');
    expect(sudoRefusal('orchard', 'hana', ran.exitCode, '${ran.stderr}'), isNull);
  });

  // Harm: a terminal that shows only its last line, as the token's does, loses what sudo said.
  test("the marker line alone says sudo's words", () {
    expect(
      sudoRefusal('orchard', 'hana', 1, '$sudoRefusedMarker sudo: a password is required'),
      'orchard refused root to hana: sudo said: sudo: a password is required',
    );
  });

  test('a refusal that said nothing still names the refusal', () {
    expect(
      sudoRefusal('orchard', 'hana', 1, '$sudoRefusedMarker\n'),
      'orchard refused root to hana: sudo said: nothing',
    );
  });
}
