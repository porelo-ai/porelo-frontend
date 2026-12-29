import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/install_run.dart';
import 'package:porelo_frontend/src/app/run_here.dart' show WorkspaceRefused;
import 'package:porelo_frontend/src/app/setup_on_machine.dart';
import 'package:porelo_frontend/src/app/setup_options.dart';
import 'package:porelo_frontend/src/app/setup_progress.dart';

import '../support/install_stand_in.dart';

void main() {
  const options = SetupOptions(user: 'rowan', agents: ['porelo-agent-pi']);

  InstallRun installing(SetupStandIn setup, {String? run, List<String>? kept}) {
    final install = InstallRun(
      setup: setup,
      options: options,
      script: () async => 'echo marker\n',
      run: run,
      remember: (run) async => kept?.add('kept before ${setup.started.length} started'),
    );
    addTearDown(install.dispose);
    return install;
  }

  test('what is done and what happens now is read from the script’s own headings', () {
    final read = SetupProgressRead(options.agents);
    for (final line in ['', '== preparing Debian 13 ==', '== the packages Porelo shells out to ==', '   note']) {
      read.take(line);
    }
    expect(read.now, 'Installing the packages Porelo needs');
    expect(read.done, isEmpty);
    ['== Porelo ==', '== what you asked for =='].forEach(read.take);
    expect(read.now, 'Installing Pi');
    expect(read.done, ['The packages Porelo needs are installed', 'Porelo is installed']);
    // Harm: a later script's step is not seen at all.
    read.take('== a step of a later script ==');
    expect(read.now, 'a step of a later script');
  });

  // Harm: a step that failed stands there as done.
  test('what a failed script was at is not done', () async {
    final setup = SetupStandIn()..prints(['== Porelo =='], 5);
    final install = installing(setup);
    await install.start();
    expect(install.stage, InstallStage.failed);
    expect(install.problem, contains('not usable as it stands'));
    expect(install.progress.done, isEmpty);
  });

  // Harm: Porelo is installed a second time, over a setup that still runs, because the connection broke.
  test('a lost connection is read on where it stopped, and nothing is started again', () async {
    final setup = SetupStandIn()
      ..prints(['== Porelo =='], null)
      ..prints(['== what you asked for =='], 0);
    final install = installing(setup);
    await install.start();
    expect(install.stage, InstallStage.lost);
    await install.goOn();
    expect(install.stage, InstallStage.installed);
    expect(setup.started, hasLength(1));
    expect(setup.followedFrom, [0, 1]);
    expect(install.progress.done, ['Porelo is installed', 'Pi is installed']);
  });

  test('its name is kept before it starts, so that a closed window finds it again', () async {
    final kept = <String>[];
    await installing(SetupStandIn()..prints([], 0), kept: kept).start();
    expect(kept, ['kept before 0 started']);
  });

  test('one that is gone from the machine says so and is not called installed', () async {
    final install = installing(SetupStandIn()..there = SetupThere.none, run: SetupOnMachine.newRun());
    await install.goOn();
    expect(install.stage, InstallStage.failed);
    expect(install.problem, contains('no longer there'));
  });

  // Harm: a machine that does not answer for a moment reads as an installation that failed.
  test('a machine that does not answer leaves it lost, to be asked again', () async {
    final setup = SetupStandIn()
      ..there = null
      ..prints([], 0);
    final install = installing(setup, run: SetupOnMachine.newRun());
    await install.goOn();
    expect(install.stage, InstallStage.lost);
    setup.there = SetupThere.ended;
    await install.goOn();
    expect(install.stage, InstallStage.installed);
  });

  /// A machine whose answer to the first start is lost, and which then says [stands] of the run.
  ({SetupOnMachine setup, List<String> started}) unanswered(String stands) {
    final started = <String>[];
    final setup = SetupOnMachine(
      asRoot: (command, {input, onLine}) async {
        started.add(RegExp('echo ([0-9a-f]{32}) >').firstMatch(command)!.group(1)!);
        return ProcessResult(0, started.length == 1 ? 255 : 0, '', 'Connection closed');
      },
      asTheAccount: (command, {input, onLine}) async {
        if (onLine == null) return ProcessResult(0, 0, '$stands\n', '');
        onLine('porelo-setup-window ended with 0');
        return ProcessResult(0, 0, '', '');
      },
    );
    return (setup: setup, started: started);
  }

  InstallRun over(SetupOnMachine setup, {Future<String> Function()? script, Future<void> Function(String)? remember}) =>
      InstallRun(setup: setup, options: options, script: script ?? () async => 'echo marker\n', remember: remember);

  // Harm: a second setup starts over the one that runs, whose name is lost, because the answer to its start was.
  test('a start whose answer was lost is lost, and going on follows the run it named', () async {
    final machine = unanswered('runs');
    final install = over(machine.setup);
    addTearDown(install.dispose);
    await install.start();
    expect(install.stage, InstallStage.lost);
    await install.goOn();
    expect(install.stage, InstallStage.installed);
    expect(machine.started, hasLength(1));
  });

  // Harm: a start that never reached the machine is waited for without end.
  test('a start whose answer was lost starts anew where the machine knows no such run', () async {
    final machine = unanswered('none');
    final install = over(machine.setup);
    addTearDown(install.dispose);
    await install.start();
    expect(install.stage, InstallStage.lost);
    await install.goOn();
    expect(install.stage, InstallStage.installed);
    expect(machine.started.toSet(), hasLength(2));
  });

  // Harm: a machine that cannot be reached for a moment leaves the window waiting without end, or starts a second setup.
  test('a way to the machine that is refused while its run may go on leaves it lost', () async {
    final install = InstallRun(
      setup: SetupOnMachine(
        asRoot: (command, {input, onLine}) async => throw StateError('nothing starts'),
        asTheAccount: (command, {input, onLine}) async => throw const WorkspaceRefused('The VM was not reached.'),
      ),
      options: options,
      script: () async => 'echo marker\n',
      run: SetupOnMachine.newRun(),
    );
    addTearDown(install.dispose);
    await install.goOn();
    expect((install.stage, install.problem), (InstallStage.lost, 'The VM was not reached.'));
  });

  // Harm: a person cancels, and Porelo is installed all the same by a run no window can find again.
  test('one closed while the script is read starts nothing', () async {
    final setup = SetupStandIn()..prints([], 0);
    final script = Completer<String>();
    final install = over(setup, script: () => script.future);
    final starting = install.start();
    install.dispose();
    script.complete('echo marker\n');
    await starting;
    expect(setup.started, isEmpty);
  });

  // Harm: a setup runs whose name is nowhere, so a window opened anew starts a second one beside it.
  test('where its name cannot be kept, nothing is started and the person is told why', () async {
    final setup = SetupStandIn()..prints([], 0);
    final install = over(setup, remember: (_) async => throw const FileSystemException('No space left on device'));
    addTearDown(install.dispose);
    await install.start();
    expect(setup.started, isEmpty);
    expect(install.stage, InstallStage.failed);
    expect(install.problem, contains('No space left on device'));
  });

  // Harm: a person looks for a fault in the machine where a package could not be installed.
  for (final (what, lines, code) in [
    (
      'a package that cannot be had',
      ['== the message filter ==', 'porelo-setup: porelo-filter cannot be installed; what is wrong stands above'],
      5,
    ),
    ('a package manager that failed', ['== Porelo ==', r'   $ apt-get install -y -qq porelo', 'E: broken'], 100),
  ]) {
    test('$what is said as that, not as a check', () async {
      final install = installing(SetupStandIn()..prints(lines, code));
      await install.start();
      expect(install.stage, InstallStage.failed);
      expect(install.problem, matches('(cannot|could not) be installed'));
      expect(install.problem, isNot(contains('check failed')));
    });
  }
}
