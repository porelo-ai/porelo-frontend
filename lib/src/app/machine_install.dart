import 'package:flutter/foundation.dart';

import 'first_start.dart';
import 'install_run.dart';
import 'machine_setup.dart' show MachineSetupFailed;
import 'parts_there.dart' show PartsInstall;

/// Has `run` run the command that asks for the vault's passphrase on the machine, over the connection it may take, and
/// answers once that ended.
typedef PassphraseWay = Future<void> Function(Future<int?> Function(List<String> command) run);

/// What the installation on a machine consists of, once the machine is there.
/// `parts` installs what it gets besides, and `partsDone` says so once it did; each null where there is nothing.
typedef InstallParts = ({InstallRun run, FirstStart start, PassphraseWay way, PartsInstall? parts, String? partsDone});

/// Where the last step of adding a machine stands.
enum InstallMoment {
  /// It asks for the password `sudo` wants, or for nothing, and was not started.
  before,

  /// The VM is made.
  makingTheVm,

  /// Porelo is installed.
  installing,

  /// The connection was lost while it is installed.
  lost,

  /// It stopped; [MachineInstall.problem] says why.
  stopped,

  /// The account is reached for the first time.
  reaching,

  /// The person chooses the passphrase of the vault, in a terminal.
  passphrase,

  /// The checks at the end run.
  checking,

  /// A check failed.
  notReady,

  /// Porelo runs there.
  done,
}

/// The last step of adding a machine: its VM is made, Porelo installed, the person let in, the vault made and
/// everything checked. What was done is not done again when it is tried again.
class MachineInstall extends ChangeNotifier {
  /// Constructor taking what makes the VM, or null where there is none to make; it answers why it could not. The
  /// installation and the first start are made once the machine is there, since a VM's own account is known only then.
  MachineInstall({required this._parts, this._makeTheVm});

  final Future<String?> Function()? _makeTheVm;
  final Future<InstallParts> Function() _parts;
  bool _left = false;

  /// Whether a VM is made first.
  bool get makesAVm => _makeTheVm != null;

  /// Whether the VM was made here.
  bool get vmIsMade => _vmIsMade;
  bool _vmIsMade = false;

  /// The installation, once the machine is there.
  InstallRun? get run => _run;
  InstallRun? _run;

  /// The first start, once the machine is there.
  FirstStart? get start => _start;
  FirstStart? _start;

  PartsInstall? _wanted;
  String? _wantedDone;

  /// The way to the machine for the passphrase, once the machine is there.
  PassphraseWay? get way => _way;
  PassphraseWay? _way;

  /// Where it stands.
  InstallMoment get moment => _moment;
  InstallMoment _moment = InstallMoment.before;

  /// Why it stopped, or null.
  String? get problem => _problem;
  String? _problem;

  /// Whether closing the window now loses nothing: it is not started, or done.
  bool get mayBeLeft => _moment == InstallMoment.before || _moment == InstallMoment.done;

  /// Starts it, or goes on from what is not done yet.
  Future<void> goOn() async {
    if (_works) return;
    if (_makeTheVm case final make? when !_vmIsMade) {
      _at(InstallMoment.makingTheVm);
      final why = await make();
      if (why != null) return _at(InstallMoment.stopped, why);
      _vmIsMade = true;
    }
    if (_run == null) {
      final InstallParts parts;
      try {
        parts = await _parts();
      } on Exception catch (failed) {
        return _at(InstallMoment.stopped, failed is MachineSetupFailed ? failed.message : '$failed');
      }
      if (_left) {
        parts.run.dispose();
        parts.start.dispose();
        return;
      }
      _run = parts.run..addListener(_said);
      _start = parts.start..addListener(_said);
      _way = parts.way;
      _wanted = parts.parts;
      _wantedDone = parts.partsDone;
    }
    final run = _run!;
    if (run.stage != InstallStage.installed) {
      final lost = run.stage == InstallStage.lost || run.wasLeft;
      _at(InstallMoment.installing);
      await (lost ? run.goOn() : run.start());
      switch (run.stage) {
        case InstallStage.installed:
          break;
        case InstallStage.lost:
          return _at(InstallMoment.lost, run.problem);
        default:
          return _at(InstallMoment.stopped, run.problem);
      }
    }
    // A window closed meanwhile keeps nothing, so a run started from here on could not be found again.
    if (_left) return;
    final start = _start!;
    if (start.machine == null) {
      _at(InstallMoment.reaching);
      await start.prepare();
      if (start.problem != null) return _at(InstallMoment.stopped, start.problem);
      if (_left) return;
    }
    if (_wanted case final install?) {
      _at(InstallMoment.installing);
      try {
        await install(({now, line}) {
          run.progress.say(now: now, line: line);
          _said();
        });
      } on Exception catch (failed) {
        return _at(InstallMoment.stopped, failed is MachineSetupFailed ? failed.message : '$failed');
      }
      if (_wantedDone case final done?) {
        run.progress.didAlso(done);
      } else {
        run.progress.end(well: true);
      }
      _wanted = null;
    }
    _at(InstallMoment.passphrase);
  }

  /// Looks whether all is well, after the terminal ended or the person asks again.
  Future<void> check() async {
    final start = _start;
    if (_works || start == null) return;
    _at(InstallMoment.checking);
    await start.check();
    if (start.problem != null) return _at(InstallMoment.notReady, start.problem);
    _at(start.isDone ? InstallMoment.done : InstallMoment.notReady);
  }

  /// Opens the terminal for the passphrase once more, where a check says that there is no vault. Only the person asks
  /// for it: a command that ends at once would otherwise open it again and again.
  void askForThePassphrase() {
    if (_moment == InstallMoment.notReady) _at(InstallMoment.passphrase);
  }

  bool get _works => switch (_moment) {
    InstallMoment.makingTheVm || InstallMoment.installing || InstallMoment.reaching || InstallMoment.checking => true,
    _ => false,
  };

  void _at(InstallMoment moment, [String? problem]) {
    _moment = moment;
    _problem = problem;
    _said();
  }

  void _said() {
    if (!_left) notifyListeners();
  }

  @override
  void dispose() {
    _left = true;
    for (final part in [_run, _start]) {
      part
        ?..removeListener(_said)
        ..dispose();
    }
    super.dispose();
  }
}
