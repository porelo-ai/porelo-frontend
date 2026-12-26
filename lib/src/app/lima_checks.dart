import 'dart:async';

import 'package:flutter/foundation.dart';

import 'connection_trial.dart' show Trial;
import 'lima.dart';
import 'machines.dart' show Machine;
import 'run_here.dart' show Ran;
import 'settings.dart' show Settings;
import 'wsl_setup.dart' show OsRelease;

/// What is checked of a Lima VM that is there, in this order, before it is watched.
enum LimaCheck {
  /// `limactl` answering with its version.
  installed('Lima is installed'),

  /// The VM in Lima's list.
  there('There is a VM'),

  /// Its state.
  runs('The VM runs'),

  /// Its `/etc/os-release`.
  supported('The VM is one Porelo supports'),

  /// Porelo's version in it.
  porelo('Porelo is installed in it'),

  /// A Porelo daemon answering over this window's own connection.
  daemon('Its daemon answers');

  const LimaCheck(this.title);

  /// What is checked, in words.
  final String title;
}

/// What one check found: passed, or failed with why and what to do.
typedef LimaFinding = ({LimaCheck check, bool passed, String words});

/// The checks of one Lima VM, each an operation of its own, stopping at the first that fails. They start nothing, and
/// what comes in after another VM was chosen is dropped.
class LimaChecks extends ChangeNotifier {
  /// Constructor taking Lima and how a machine is tried before it is watched.
  LimaChecks({required Lima lima, required this.trying}) : lima = lima.own();

  /// The Lima VMs of this Mac, asked for these checks alone.
  final Lima lima;

  /// Tries a machine the way watching it would, and leaves nothing running.
  final Future<Trial> Function(Machine machine) trying;

  String? _chosen;
  int _asked = 0;
  bool _disposed = false;

  /// The VM the findings are of, or null while none is chosen.
  String? get chosen => _chosen;

  /// What was found so far.
  List<LimaFinding> get findings => List.unmodifiable(_findings);
  final _findings = <LimaFinding>[];

  /// Whether a check goes on.
  bool get busy => _busy;
  bool _busy = false;

  /// The VM and the host key every check passed with, or null.
  ({String vm, String hostKey})? get ready => _ready;
  ({String vm, String hostKey})? _ready;

  /// Whether the VM runs without a Porelo, or with one whose daemon does not run, which can be set up there. A VM that
  /// did not say is not one of them: over a Porelo that is there nothing is set up.
  bool get lacksPorelo => !_busy && _lacks;
  bool _lacks = false;

  /// The system in the VM, once read.
  OsRelease? get system => _system;
  OsRelease? _system;

  /// The user of a VM that [lacksPorelo], or empty while it is not known; [noUser] says why.
  String get user => _user;
  String _user = '';

  /// Why [user] is not known, or null.
  String? get noUser => _noUser;
  String? _noUser;

  /// Chooses [vm]: what was found of another one, or is still asked, no longer counts.
  void choose(String? vm) {
    _asked++;
    unawaited(lima.endPending());
    _chosen = vm;
    _busy = false;
    _forget();
    _changed();
  }

  // Nothing said of one VM, its user least of all, is left for the next.
  void _forget() {
    _ready = null;
    _findings.clear();
    _lacks = false;
    _system = null;
    _user = '';
    _noUser = null;
  }

  /// Checks the chosen VM from the start.
  Future<void> check() async {
    final vm = _chosen;
    if (vm == null) return;
    final asked = ++_asked;
    _forget();
    _busy = true;
    _changed();
    bool stands() => !_disposed && asked == _asked;
    String? key;
    OsRelease? system;
    var lacks = false;
    for (final check in LimaCheck.values) {
      LimaFinding found;
      try {
        final (passed, words) = await switch (check) {
          LimaCheck.installed => _version(),
          LimaCheck.there => _there(vm),
          LimaCheck.runs => _runs(vm),
          LimaCheck.supported => _supported(vm, (read) => system = read),
          LimaCheck.porelo => _porelo(vm, () => lacks = true),
          LimaCheck.daemon => _daemon(vm, (read) => key = read, () => lacks = true),
        };
        found = (check: check, passed: passed, words: words);
      } on Exception catch (failed) {
        found = (check: check, passed: false, words: '$failed');
      }
      if (!stands()) return;
      _findings.add(found);
      if (!found.passed) break;
      _changed();
    }
    if (lacks) {
      final (user, why) = await _whoRunsThere(vm);
      if (!stands()) return;
      _user = user;
      _noUser = why;
    }
    _busy = false;
    _system = system;
    _lacks = lacks;
    if (_findings.every((each) => each.passed) && key != null) _ready = (vm: vm, hostKey: key!);
    _changed();
  }

  Future<(bool, String)> _version() async => (true, 'version ${await lima.version()}');

  Future<LimaVm?> _found(String vm) async => (await lima.list()).where((each) => each.name == vm).firstOrNull;

  Future<(bool, String)> _there(String vm) async =>
      await _found(vm) == null ? (false, 'Lima lists none called $vm any more.') : (true, '');

  Future<(bool, String)> _runs(String vm) async => switch (await _found(vm)) {
    null => (false, 'Lima lists none called $vm any more.'),
    final found when found.running => (true, ''),
    final found when found.status == 'Stopped' => (false, '${Lima.stoppedWords(vm)}, then check it again.'),
    final found => (false, 'Lima lists $vm as ${found.status}. See to it with limactl, then check it again.'),
  };

  Future<(bool, String)> _supported(String vm, void Function(OsRelease read) take) async {
    final ran = await lima.asked(vm, const ['cat', '/etc/os-release']);
    if (ran.code != 0) return (false, 'It did not say which system it is: ${_said(ran)}');
    final system = OsRelease.parse(ran.out);
    take(system);
    return system.supported
        ? (true, system.name)
        : (false, '${system.name}. Porelo runs on Ubuntu 26.04 or later, Debian 13 and Fedora 43 or 44.');
  }

  Future<(bool, String)> _porelo(String vm, void Function() lacks) async {
    final ran = await lima.asked(vm, const ['sh', '-c', 'command -v porelo >/dev/null || exit 44; porelo --version']);
    if (ran.code == 44) {
      lacks();
      return (false, Lima.notInstalledWords);
    }
    final version = RegExp(r'\d+\.\d+\S*').stringMatch(ran.out);
    if (ran.code != 0 || version == null) return (false, 'It did not say its version: ${_said(ran)}');
    return (true, version);
  }

  Future<(bool, String)> _daemon(String vm, void Function(String key) take, void Function() lacks) async {
    final key = await lima.hostKey(await lima.running(vm));
    final trial = await trying(Machine.lima(name: 'check $vm', vm: vm, hostKey: key));
    if (trial.reached) take(key);
    if (trial.reached) return (true, '');
    if (!trial.nothingServing) return (false, trial.words);
    lacks();
    return (false, Lima.notSetUpWords);
  }

  /// The user every line runs as, or why there is none to name in one.
  Future<(String, String?)> _whoRunsThere(String vm) async {
    try {
      final ran = await lima.asked(vm, const ['id', '-un']);
      final name = ran.out.trim();
      if (ran.code != 0) return ('', 'The user of $vm could not be read: ${_said(ran)}');
      // It becomes part of a line that runs as root and is copied into a shell.
      if (!Settings.isUserName(name)) return ('', 'The user of $vm has a name Porelo is not set up for.');
      return (name, null);
    } on Exception catch (failed) {
      return ('', 'The user of $vm could not be read: $failed');
    }
  }

  static String _said(Ran ran) {
    final said = '${ran.err}\n${ran.out}'.trim();
    return said.isEmpty ? 'exit code ${ran.code}.' : said.split('\n').last;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(lima.endPending());
    super.dispose();
  }
}
