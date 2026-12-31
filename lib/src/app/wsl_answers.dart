import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:porelo_contracts_daemon/setup.dart' show OperatingSystem;

import 'add_machine.dart';
import 'lima.dart' show PoreloElsewhere, PoreloInVm;
import 'machine_install.dart';
import 'quiet_after_dispose.dart';
import 'wsl.dart';
import 'wsl_setup.dart';
import 'wsl_there.dart';

/// Makes the installation in a WSL distribution, whose own user is `login`.
typedef InstallInWsl = MachineInstall Function(
  AddMachine adding, {
  required String distribution,
  required String login,
});

/// What adding a machine needs on Windows: WSL, the checks of a distribution, the installation in one, and the
/// distributions on the list of machines already, which are not offered again. `told` are those whose Porelo in another
/// account the person was told of, and chose to set up a new one.
typedef WslWay = ({
  Wsl wsl,
  WslSetup Function(String distribution) setupFor,
  InstallInWsl install,
  Set<String> watched,
  Set<String> told,
});

/// What a person answers about WSL on this computer: which of its distributions Porelo runs in. **Nothing is installed
/// here**; only systemd is turned on, after a yes of its own.
class WslAnswers extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking how WSL and its distributions are reached.
  WslAnswers(this.way) : _told = {...way.told};

  /// How WSL and its distributions are reached.
  final WslWay way;

  List<WslDistribution>? _found;
  WslSetup? _setup;
  bool _reading = false;
  bool _works = false;
  bool _restarts = false;
  String _user = '';
  String _processor = '';
  String? _problem;
  final _turnedOn = <String>{};
  final Set<String> _told;
  PoreloElsewhere? _elsewhere;
  bool _knowsAnotherAccount = false;

  /// Whether WSL has any distribution, or null while it was not asked.
  bool? get hasAny => _found?.isNotEmpty;

  /// The distributions that can be chosen.
  List<WslDistribution> get offered => [
    for (final each in _found ?? const <WslDistribution>[])
      if (!way.watched.contains(each.name)) each,
  ];

  /// The distribution chosen, or null.
  String? get chosen => _setup?.distribution;

  /// The checks of the distribution chosen, or null.
  WslSetup? get setup => _setup;

  /// Whether WSL or the distribution is asked, or it is restarted.
  bool get busy => _reading || _works;

  /// Whether it is restarted with systemd now.
  bool get restarts => _restarts;

  /// Whether systemd was turned on in the distribution chosen.
  bool get turnedSystemdOn => _turnedOn.contains(chosen);

  /// The user Porelo is installed for, or empty while not known.
  String get user => _user;

  /// The distribution chosen and its own user, where Porelo is installed in it and not set up for that user; null where
  /// it is, and once the person chose to set up a new one. For root none can be, so there it is always said.
  PoreloElsewhere? get elsewhere => busy || _user != 'root' && _told.contains(chosen) ? null : _elsewhere;

  /// Has a new Porelo set up in the distribution chosen, for a person who knows that another account may have one.
  void setUpANewOne() {
    if (chosen case final name?) _told.add(name);
    notifyListeners();
  }

  bool get _lookedAt => _setup?.findings.isNotEmpty ?? false;

  /// Whether Porelo runs in the distribution chosen, so it is only added.
  bool get ready => !busy && (_setup?.ready ?? false);

  /// Whether systemd is off in it.
  bool get asksForSystemd => !busy && (_setup?.asksForSystemd ?? false);

  /// Whether it was looked at and cannot be used as it is.
  bool get refused =>
      !busy && (_problem != null || _lookedAt && !ready && !asksForSystemd && !(_setup?.offersTheSetup ?? false)) ||
      whyNoUser != null ||
      elsewhere != null;

  /// Why Porelo cannot be installed for the user of the distribution and what to do, or null; null for root too where
  /// [elsewhere] is said and another account is known to be there, since that one can be used.
  String? get whyNoUser => busy || !(_setup?.offersTheSetup ?? false)
      ? null
      : switch (_user) {
          '' => 'The user of $chosen is not known.',
          'root' when !_knowsAnotherAccount => rootIsTheUserOf(chosen!),
          _ => null,
        };

  /// Why WSL could not be asked, or null.
  String? get problem => _problem;

  /// Why this cannot be gone on with, or null.
  String? get whyNot => chosen == null ? 'Choose a distribution.' : null;

  /// What the distribution chosen runs, or null while it did not say.
  OperatingSystem? get system => switch (_setup?.system) {
    null => null,
    final said => OperatingSystem(
      id: said.id,
      version: said.version,
      name: said.name,
      processor: _processor.isEmpty ? 'an unknown one' : _processor,
    ),
  };

  /// Asks WSL which distributions there are; the only one there is no choice.
  Future<void> look() async {
    _reading = true;
    notifyListeners();
    _found = await way.wsl.distributions();
    _reading = false;
    if (isDisposed) return;
    final names = [for (final each in offered) each.name];
    if (!names.contains(chosen)) choose(names.length == 1 ? names.single : null);
    notifyListeners();
  }

  /// Chooses the distribution [name]; what was found of another one no longer counts.
  void choose(String? name) {
    if (name == chosen) return;
    _setup
      ?..removeListener(notifyListeners)
      ..dispose();
    _setup = name == null ? null : (way.setupFor(name)..addListener(notifyListeners));
    _works = false;
    _restarts = false;
    _forget();
    notifyListeners();
  }

  void _forget() {
    _user = '';
    _processor = '';
    _elsewhere = null;
    _knowsAnotherAccount = false;
    _problem = null;
  }

  /// Looks at the distribution chosen, and changes nothing in it.
  Future<void> lookAtIt() => _working(_look);

  /// Whether the next step can be shown, once the distribution was looked at.
  Future<bool> goOn() async {
    final setup = _setup;
    await lookAtIt();
    return !isDisposed && setup == _setup && !busy && (setup?.offersTheSetup ?? false) && !refused;
  }

  /// Turns systemd on in the distribution chosen and restarts it, which ends everything running there. Only the person
  /// asks for it.
  Future<void> turnSystemdOn() async {
    if (!asksForSystemd) return;
    _restarts = true;
    await _working((setup) async {
      await setup.turnOnSystemdAndRestart(
        wslExe: (_) async {
          // It is asked for only once the line that turns systemd on ended well.
          _turnedOn.add(setup.distribution);
          return (await way.wsl.terminate(setup.distribution)).code;
        },
      );
      if (setup.stopped != null) return null;
      // The restart the person said yes to: the checks themselves start no distribution.
      await way.wsl.inside(setup.distribution, const ['true']);
      return setup == _setup ? await _look(setup) : null;
    });
  }

  // Answers why it cannot be gone on with, or null.
  Future<String?> _look(WslSetup setup) async {
    await setup.check();
    if (!setup.offersTheSetup || setup != _setup) return null;
    final user = await _firstLine(setup, const ['id', '-un']);
    final processor = await _firstLine(setup, const ['uname', '-m']);
    // One whose daemon only does not run is set up there; one installed and never set up may be in another account.
    final asks = setup.failed?.check == WslCheck.daemon && user.isNotEmpty;
    final has = asks ? await way.wsl.poreloIn(setup.distribution) : null;
    if (setup != _setup) return null;
    final another = has == PoreloInVm.installed && user == 'root' && await _namesAnotherAccount(setup.distribution);
    if (setup != _setup) return null;
    _user = user;
    _processor = processor;
    if (has == PoreloInVm.installed) _elsewhere = (vm: setup.distribution, account: user);
    _knowsAnotherAccount = another;
    if (asks && has == null) return '${setup.distribution} did not say whether Porelo is set up in the account $user.';
    return null;
  }

  // Only its list of accounts is read. One that could not be read names none, so what to do without one stays said.
  Future<bool> _namesAnotherAccount(String distribution) async {
    try {
      return (await way.wsl.otherAccounts(distribution)).isNotEmpty;
    } on Exception {
      return false;
    }
  }

  // wsl.exe's own warnings follow what the program said.
  Future<String> _firstLine(WslSetup setup, List<String> command) async {
    final ran = await way.wsl.inside(setup.distribution, command);
    return ran.code == 0 ? const LineSplitter().convert(ran.printed).firstOrNull?.trim() ?? '' : '';
  }

  Future<void> _working(Future<String?> Function(WslSetup setup) work) async {
    final setup = _setup;
    if (setup == null || _works) return;
    _works = true;
    _forget();
    notifyListeners();
    String? problem;
    try {
      problem = await work(setup);
    } on ProcessException catch (failed) {
      problem = '${failed.executable} could not be run on this computer.';
    }
    // Another one was chosen meanwhile.
    if (setup != _setup) return;
    _problem = problem;
    _works = false;
    _restarts = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _setup
      ?..removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }
}
