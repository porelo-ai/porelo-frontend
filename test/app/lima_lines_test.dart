// Lima runs on a Mac alone, and this runs its lines through a POSIX shell.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/lima_lines.dart';
import 'package:porelo_frontend/src/app/setup_options.dart';

/// The lines a person runs on a Mac themselves, run in a real shell with programs that stand in for `limactl`, `sudo` and
/// `porelo-host`.
void main() {
  late Directory home;
  setUp(() => home = Directory.systemTemp.createTempSync('porelo-lines-'));
  tearDown(() => home.deleteSync(recursive: true));

  void program(String name, String script) {
    final file = File('${home.path}/bin dir/$name')..createSync(recursive: true);
    file.writeAsStringSync('#!/bin/sh\n$script\n');
    Process.runSync('chmod', ['700', file.path]);
  }

  ProcessResult run({required bool scriptComes}) {
    program('porelo-host', scriptComes ? r'''echo "printf '%s|' ran \"\$@\"; echo"''' : 'exit 69');
    Directory('${home.path}/root').createSync();
    // Root's own folder is one of the test.
    program(
      'sudo',
      r'for each; do shift; set -- "$@" "$(printf %s "$each" | sed "s#/root/#$HOME/root/#g")"; done; exec "$@"',
    );
    program('porelo', r'echo "porelo $*"');
    program('limactl', r'if [ "$1" = shell ]; then shift 4; exec "$@"; else echo "$*"; fi');
    final lines = linesOnThisMac(
      AddMachine(place: MachinePlace.here),
      vm: 'porelo',
      isNew: true,
      options: const SetupOptions(user: '', agents: ['porelo-agent-pi']),
      porelo: '${home.path}/bin dir/porelo-host',
    );
    return Process.runSync(
      'sh',
      ['-c', lines.join(' &&\n')],
      environment: {'HOME': home.path, 'PATH': '${home.path}/bin dir:/usr/bin:/bin'},
    );
  }

  // Harm: the person's lines do something else than the window's own installation, or ask for the passphrase before
  // Porelo is there.
  test('they make the VM, run the script this window carries with its options, and end with the passphrase', () {
    final ran = run(scriptComes: true);
    final me = '${Process.runSync('id', ['-un']).stdout}'.trim();
    final said = '${ran.stdout}'.trim().split('\n');
    expect(ran.exitCode, 0, reason: '${ran.stderr}');
    expect(said, hasLength(4));
    expect(said[0], startsWith('create --name=porelo'));
    expect(said[1], 'start porelo');
    expect(said[2], startsWith('ran|--user|$me|--with|porelo-agent-pi|'));
    expect(said[3], 'porelo setup');
    expect(File('${home.path}/porelo-setup.sh').existsSync(), isFalse, reason: 'root runs what only root can write');
  });

  // Harm: an empty script passes for one that ran.
  test('without the script nothing after it runs', () {
    final ran = run(scriptComes: false);
    expect(ran.exitCode, isNot(0));
    expect(ran.stdout, isNot(contains('porelo setup')));
  });
}
