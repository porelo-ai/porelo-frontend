import 'dart:async';
import 'dart:io';

import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart' show Trial;
import 'package:porelo_frontend/src/app/first_start.dart';
import 'package:porelo_frontend/src/app/install_run.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart';
import 'package:porelo_frontend/src/app/machine_install.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart' show MachineSetupFailed;
import 'package:porelo_frontend/src/app/machines.dart' show Machine;
import 'package:porelo_frontend/src/app/parts_there.dart' show PartsInstall;
import 'package:porelo_frontend/src/app/root_there.dart' show ToRoot;
import 'package:porelo_frontend/src/app/setup_on_machine.dart';
import 'package:porelo_frontend/src/app/setup_options.dart';

/// The setup on a machine that prints what a test says.
class SetupStandIn extends SetupOnMachine {
  SetupStandIn() : super(asRoot: _never, asTheAccount: _never);

  static Future<ProcessResult> _never(String command, {String? input, void Function(String line)? onLine}) async =>
      throw StateError('nothing runs here');

  /// Held until a test completes it, before the script ends.
  Completer<void>? held;

  final _answers = <(List<String>, int?)>[];
  final started = <String>[];
  final followedFrom = <int>[];
  SetupThere? there = SetupThere.runs;

  void prints(List<String> lines, int? code) => _answers.add((lines, code));

  @override
  Future<void> start(String run, String script, SetupOptions options) async => started.add(run);

  @override
  Future<SetupThere> state(String run) async => there ?? (throw const MachineSetupFailed('It does not answer.'));

  @override
  Future<int?> follow(String run, {required void Function(String line) onLine, int seen = 0}) async {
    followedFrom.add(seen);
    final (lines, code) = _answers.removeAt(0);
    lines.forEach(onLine);
    await held?.future;
    return code;
  }
}

/// The installation on a machine that is not there: the script prints what [setup] says, and the checks at the end find
/// what a test sets.
class InstallStandIn {
  /// What the setup script prints there.
  final setup = SetupStandIn();

  /// What `porelo doctor` says of the network block there.
  String network = '"state":"OK"';

  /// How many ways into the vault there are.
  int slots = 0;

  /// How the machine was asked for: by whom, how that becomes root, and what `sudo` was told.
  final asked = <({String login, ToRoot toRoot, String password})>[];

  /// The memory of the VMs asked for; null for one that was there.
  final vms = <int?>[];

  /// Installs what the machine gets besides, or null for nothing.
  PartsInstall? parts;

  /// Why the VM cannot be made, or null.
  String? noVm;

  Future<ProcessResult> _there(String command, {String? input, void Function(String line)? onLine}) async =>
      ProcessResult(
        0,
        0,
        command == 'id -u'
            ? '1000\n'
            : command.startsWith('porelo doctor')
            ? '{"findings":[{"check":"network block",$network}]}'
            : 'porelo-agent-pi\n',
        '',
      );

  static Future<void> _way(Future<int?> Function(List<String> command) run) => run(const ['echo', 'marker']);

  Future<InstallParts> _parts(AddMachine adding, String login) async => (
    run: InstallRun(
      setup: setup,
      options: SetupOptions.of(adding, login: login),
      script: () async => 'echo marker\n',
      run: adding.runLeftFor('there'),
      remember: (run) => adding.startsRun(run, forWhat: 'there'),
    ),
    start: FirstStart(
      account: login,
      asTheAccount: _there,
      agents: const {'porelo-agent-pi': 'Pi'},
      machineFor: (uid) => Machine(name: adding.name, socketPath: '/run/user/$uid/porelo/porelod.sock'),
      trying: (machine) async => const Trial(reached: true, words: 'Reached it.'),
      countKeyslots: (machine) async => slots,
    ),
    way: _way,
    parts: parts,
    partsDone: parts == null ? null : 'Chat is installed',
  );

  /// The installation on a machine.
  MachineInstall onMachine(
    AddMachine adding, {
    required String login,
    required ToRoot toRoot,
    required String Function() password,
  }) => MachineInstall(
    parts: () async {
      asked.add((login: login, toRoot: toRoot, password: password()));
      return _parts(adding, login);
    },
  );

  /// The installation in a VM.
  MachineInstall inTheVm(AddMachine adding, LimaSetup setup, {int? memoryGb}) {
    vms.add(memoryGb);
    return MachineInstall(makeTheVm: memoryGb == null ? null : () async => noVm, parts: () => _parts(adding, 'rowan'));
  }
}
