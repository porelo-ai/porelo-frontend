import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'machine_setup.dart' show MachineSetupFailed;
import 'setup_on_machine.dart';
import 'setup_options.dart';
import 'setup_progress.dart';

/// Where the installation of Porelo on a machine stands.
enum InstallStage {
  /// Not started.
  notStarted,

  /// The setup script runs.
  running,

  /// The connection was lost. The script goes on there, or may.
  lost,

  /// It ended badly; [InstallRun.problem] says how.
  failed,

  /// The script is through. What only the person can do is left: the passphrase of the vault.
  installed,
}

/// The installation of Porelo on a machine that is added, from its start to where only the person can go on.
class InstallRun extends ChangeNotifier {
  /// Constructor taking the setup on the machine, its options and the carried script. With `run` it goes on with one that
  /// was left. `remember` keeps the name of a run before it starts, so that a closed window finds it again.
  InstallRun({required this.setup, required this.options, required this._script, this._run, this._remember})
    : progress = SetupProgressRead(options.agents);

  /// The setup script on the machine.
  final SetupOnMachine setup;

  /// What it is called with.
  final SetupOptions options;

  final Future<String> Function() _script;
  final Future<void> Function(String run)? _remember;
  String? _run;
  bool _left = false;

  /// Whether the machine may run what [_run] names, so nothing but the machine itself can say that it does not.
  bool _mayRun = false;

  /// Whether the answer to its start was lost, so it may never have begun.
  bool _unanswered = false;

  /// What it printed, and how far it is.
  SetupProgressRead progress;

  /// Where it stands.
  InstallStage get stage => _stage;
  InstallStage _stage = InstallStage.notStarted;

  /// How it ended, where it ended badly, or why it is not followed.
  String? get problem => _problem;
  String? _problem;

  /// Whether it was started before this window was opened, and was not followed yet.
  bool get wasLeft => _run != null && _stage == InstallStage.notStarted;

  /// Starts it, or starts it again after it failed.
  Future<void> start() => _working(_begin);

  Future<void> _begin() async {
    _mayRun = false;
    progress = SetupProgressRead(options.agents);
    final script = await _script();
    // A window closed meanwhile keeps no name, so nothing could find the run again.
    if (_left) return;
    final run = SetupOnMachine.newRun();
    // Kept before it starts: a window that closes in between looks for a run that never was, which says so.
    try {
      await _remember?.call(run);
    } on Exception catch (failed) {
      throw MachineSetupFailed(
        'This computer could not keep which setup is started, so nothing was started: ${_words(failed)}',
      );
    }
    if (_left) return;
    _run = run;
    try {
      await setup.start(run, script, options);
    } on SetupUnanswered {
      _unanswered = true;
      rethrow;
    }
    _mayRun = true;
    await _follow(run);
  }

  /// Reads on after the connection was lost, or in a window opened anew. It starts nothing, unless the answer to the
  /// start was lost and the machine knows no such run.
  Future<void> goOn() => _working(() async {
    final run = _run;
    if (run == null) throw const MachineSetupFailed('No setup was started from here.');
    _mayRun = true;
    final SetupThere there;
    try {
      there = await setup.state(run);
    } on MachineSetupFailed catch (failed) {
      _stop(InstallStage.lost, failed.message);
      return;
    }
    final neverBegan = _unanswered && there == SetupThere.none;
    _unanswered = false;
    if (neverBegan) return _begin();
    if (there == SetupThere.none) {
      throw const MachineSetupFailed(
        'The setup is no longer there, as after a restart of the machine, so how it ended is not known. '
        'Started again, it leaves what is there and adds what is missing.',
      );
    }
    await _follow(run);
  });

  Future<void> _follow(String run) async {
    final code = await setup.follow(
      run,
      seen: progress.lines.length,
      onLine: (line) {
        progress.take(line);
        _said();
      },
    );
    if (code == null) {
      return _stop(
        InstallStage.lost,
        'The connection to the machine was lost. The setup goes on there without this window.',
      );
    }
    progress.end(well: code == 0);
    if (code == 0) return _stop(InstallStage.installed, null);
    throw MachineSetupFailed(SetupOnMachine.meaning(code, progress.lines));
  }

  Future<void> _working(Future<void> Function() work) async {
    if (_stage == InstallStage.running) return;
    _stop(InstallStage.running, null);
    try {
      await work();
    } on SetupUnanswered catch (lost) {
      _stop(InstallStage.lost, lost.message);
    } on MachineSetupFailed catch (failed) {
      _stop(InstallStage.failed, failed.message);
    } on Exception catch (failed) {
      _stop(_mayRun ? InstallStage.lost : InstallStage.failed, _words(failed));
    }
  }

  static String _words(Exception failed) => switch (failed) {
    ProcessException(:final executable) => '$executable could not be run on this computer.',
    FileSystemException(:final message, :final osError) => osError?.message ?? message,
    _ => '$failed',
  };

  void _stop(InstallStage stage, String? problem) {
    _stage = stage;
    _problem = problem;
    _said();
  }

  void _said() {
    if (!_left) notifyListeners();
  }

  @override
  void dispose() {
    _left = true;
    super.dispose();
  }
}
