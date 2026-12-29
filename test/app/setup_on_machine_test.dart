@TestOn('linux')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart' show MachineSetupFailed;
import 'package:porelo_frontend/src/app/setup_on_machine.dart';
import 'package:porelo_frontend/src/app/setup_options.dart';

/// Runs the real commands in a real shell of this account; only systemd is stood in for, by a program that starts what
/// it is given in the background and one that says whether it still runs.
void main() {
  late Directory scratch;
  late String folder;

  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('setup-on-machine');
    folder = '${scratch.path}/run';
    Future<void> program(String name, String text) async {
      await File('${scratch.path}/bin/$name').writeAsString(text);
      await Process.run('chmod', ['755', '${scratch.path}/bin/$name']);
    }

    await Directory('${scratch.path}/bin').create();
    await program('systemd-run', '''#!/bin/sh
while [ "\${1#--}" != "\$1" ]; do shift; done
"\$@" > /dev/null 2>&1 < /dev/null &
echo \$! > ${scratch.path}/pid
''');
    await program('systemctl', '''#!/bin/sh
[ -f ${scratch.path}/pid ] && kill -0 "\$(cat ${scratch.path}/pid)" 2>/dev/null
''');
  });
  tearDown(() => scratch.delete(recursive: true));

  /// The connection of the last command, so that a test can lose it.
  Process? connection;

  Future<ProcessResult> there(String command, {String? input, void Function(String line)? onLine}) async {
    final process = connection = await Process.start(
      'sh',
      ['-c', command],
      environment: {'PATH': '${scratch.path}/bin:${Platform.environment['PATH']}'},
    );
    final out = <String>[];
    final read = process.stdout.transform(utf8.decoder).transform(const LineSplitter()).forEach((line) {
      out.add(line);
      onLine?.call(line);
    });
    final err = process.stderr.transform(utf8.decoder).join();
    try {
      if (input != null) process.stdin.write(input);
      await process.stdin.close();
    } on SocketException {
      // It ended before it took all of it, as the real run allows.
    }
    await read;
    return ProcessResult(process.pid, await process.exitCode, out.join('\n'), await err);
  }

  SetupOnMachine setupThere([RunThere? asRoot]) =>
      SetupOnMachine(asRoot: asRoot ?? there, asTheAccount: there, folder: folder, unit: 'stand-in');
  final run = SetupOnMachine.newRun();

  /// Waits for [file] in the script, but not for ever: a test that failed before must leave nothing running.
  String waitFor(File file) =>
      r'n=0; while [ ! -f '
      "${file.path}"
      r' ] && [ $n -lt 100 ]; do n=$((n + 1)); sleep 0.1; done';
  const options = SetupOptions(user: 'rowan', agents: ['porelo-agent-pi']);

  test('what the script prints arrives in its order, with its options and its exit code', () async {
    final setup = setupThere();
    await setup.start(run, 'echo "options: \$*"\necho two >&2\nprintf three\nexit 5\n', options);
    final lines = <String>[];
    expect(await setup.follow(run, onLine: lines.add), 5);
    expect(lines.first, startsWith('options: --user rowan --with porelo-agent-pi'));
    expect(lines.skip(1), ['two', 'three']);
    expect(await setup.state(run), SetupThere.ended);
  });

  // Harm: a setup gone on with takes the end of an earlier one for its own, and Porelo counts as installed.
  test('a run is never taken for another one', () async {
    final setup = setupThere();
    await setup.start(run, 'exit 0\n', options);
    expect(await setup.follow(run, onLine: (_) {}), 0);
    final other = SetupOnMachine.newRun();
    expect(await setup.state(other), SetupThere.none);
    expect(await setup.follow(other, onLine: (_) {}), isNull);
    await expectLater(setup.state('x; echo marker'), throwsA(isA<MachineSetupFailed>()));
  });

  // Harm: a lost connection ends an installation halfway, or the person never learns how it ended.
  test('a lost connection leaves the script running, and it is read on from the line seen last', () async {
    final go = File('${scratch.path}/go');
    final setup = setupThere();
    await setup.start(run, 'echo one\n${waitFor(go)}\necho two\n', options);
    final lines = <String>[];
    final seenOne = Completer<void>();
    final following = setup.follow(
      run,
      onLine: (line) {
        lines.add(line);
        if (!seenOne.isCompleted) seenOne.complete();
      },
    );
    await seenOne.future;
    connection!.kill(ProcessSignal.sigkill);
    expect(await following, isNull);
    expect(await setup.state(run), SetupThere.runs);

    await go.create();
    expect(await setup.follow(run, onLine: lines.add, seen: lines.length), 0);
    expect(lines, ['one', 'two']);
  });

  // Harm: two setups at the same time, the second over the files of the first.
  test('a second one is refused while the first runs', () async {
    final go = File('${scratch.path}/go');
    final setup = setupThere();
    await setup.start(run, '${waitFor(go)}\n', options);
    await expectLater(
      setup.start(run, 'echo marker\n', options),
      throwsA(isA<MachineSetupFailed>().having((e) => e.message, 'message', contains('still runs'))),
    );
    await go.create();
    expect(await setup.follow(run, onLine: (_) {}), 0);
  });

  // Harm: half a script runs as root.
  test('a script that did not arrive whole does not run', () async {
    final setup = setupThere(
      (command, {input, onLine}) => there(command, input: input?.substring(0, input.length ~/ 2), onLine: onLine),
    );
    await expectLater(
      setup.start(run, 'echo marker\necho marker\n', options),
      throwsA(isA<MachineSetupFailed>().having((e) => e.message, 'message', contains('did not arrive whole'))),
    );
    expect(await setup.state(run), SetupThere.none);
  });

  // Harm: another account of the machine changes what root runs.
  test('only its owner can write where the script lies', () async {
    final setup = setupThere();
    await setup.start(run, 'exit 0\n', options);
    expect(await setup.follow(run, onLine: (_) {}), 0);
    expect((await Directory(folder).stat()).modeString(), 'rwxr-xr-x');
    for (final file in ['porelo-setup.sh', 'out', 'run', 'code']) {
      expect((await File('$folder/$file').stat()).modeString(), 'rw-r--r--', reason: file);
    }
  });
}
