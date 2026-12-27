import 'machines.dart';
import 'porelo_setup.dart';
import 'wsl.dart';

export 'porelo_setup.dart';

/// Runs a command in a WSL distribution, as its user or as root, and answers its exit code and
/// what it printed. Injectable, so a test's distribution is whatever it says.
typedef RunInWsl = Future<({int code, String said})> Function(String distribution, List<String> command, {bool asRoot});

/// One check before a WSL distribution is connected to, and what it found.
enum WslCheck {
  /// Windows' build, read here.
  windows('Windows is new enough for WSL2'),

  /// `wsl.exe` answering.
  installed('WSL is installed'),

  /// The distribution's WSL version.
  wsl2('The distribution runs under WSL2'),

  /// Its `/etc/os-release`.
  supported('The distribution is one Porelo supports'),

  /// Whether systemd is its init.
  systemd('systemd runs in it'),

  /// Whether `porelo` is on its path.
  porelo('Porelo is installed in it'),

  /// Whether its daemon answers through the relay.
  daemon('Its daemon answers');

  const WslCheck(this.title);

  /// What is checked, in words.
  final String title;
}

/// What one check found: passed, or failed with why and what to do.
class WslFinding {
  /// Constructor taking the check, whether it passed, and what it found.
  const WslFinding(this.check, {required this.passed, this.words = ''});

  /// The check this is the finding of.
  final WslCheck check;

  /// Whether it passed.
  final bool passed;

  /// Why it failed and what to do, or what was found, in words.
  final String words;
}

/// The Windows build number from `Platform.operatingSystemVersion`, as `"Windows 10 Pro" 10.0
/// (Build 19045)` says it, or null where it says none.
int? windowsBuild(String operatingSystemVersion) =>
    int.tryParse(RegExp(r'Build (\d+)').firstMatch(operatingSystemVersion)?.group(1) ?? '');

/// WSL2 needs Windows 10 version 2004, build 19041, or later; every Windows 11 is later.
const int firstWsl2Build = 19041;

/// The checks before a WSL distribution is connected to, and the offer to set Porelo up in one that
/// lacks it.
///
/// **Nothing runs as root but the lines a person said yes to, after they were shown**, and every one
/// of them is recorded with what it answered. A distribution that is stopped is never started, and
/// one without systemd is restarted only after a question of its own, whose answer is no unless
/// the person changes it.
class WslSetup extends PoreloSetup {
  /// Constructor taking the distribution, Windows' version, and, for a test, how WSL is reached and
  /// a line run.
  WslSetup({
    required this.distribution,
    required this.operatingSystemVersion,
    Wsl? wsl,
    RunInWsl? run,
    this.answers,
    this.record,
  }) : _wsl = wsl ?? Wsl(),
       _run = run ?? _runForReal;

  /// The distribution's name, as `wsl.exe -d` takes it.
  final String distribution;

  /// `Platform.operatingSystemVersion`, from which the Windows build is read.
  final String operatingSystemVersion;

  final Wsl _wsl;
  final RunInWsl _run;

  /// Whether a machine's daemon answers; null where nothing can ask.
  final Future<bool> Function(Machine machine)? answers;

  @override
  final void Function(String line, String said)? record;

  /// What each check found so far, in order; the last one is where it stopped, when it failed.
  final List<WslFinding> findings = <WslFinding>[];

  /// The machine to watch, once every check passed.
  Machine get machine => Machine(name: distribution, socketPath: '', kind: 'wsl', distribution: distribution);

  /// Whether every check passed.
  bool get ready => findings.length == WslCheck.values.length && findings.every((each) => each.passed);

  /// The check that failed, or null.
  WslFinding? get failed {
    for (final each in findings) {
      if (!each.passed) return each;
    }
    return null;
  }

  /// Whether the failure is one the setup offer answers: Porelo missing, or its daemon silent.
  @override
  bool get offersTheSetup => failed?.check == WslCheck.porelo || failed?.check == WslCheck.daemon;

  /// Whether the failure is systemd, answered by the separate question with the restart.
  bool get asksForSystemd => failed?.check == WslCheck.systemd;

  /// Runs the checks in order and stops at the first that fails.
  Future<void> check() async {
    findings.clear();
    stopped = null;
    busy = true;
    notifyListeners();
    try {
      for (final each in WslCheck.values) {
        final found = await _check(each);
        findings.add(found);
        notifyListeners();
        if (!found.passed) return;
      }
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<WslFinding> _check(WslCheck check) async {
    switch (check) {
      case WslCheck.windows:
        final build = windowsBuild(operatingSystemVersion);
        return build != null && build < firstWsl2Build
            ? WslFinding(
                check,
                passed: false,
                words:
                    'This Windows is build $build. WSL2 needs Windows 10 '
                    'version 2004 (build $firstWsl2Build) or later, or Windows 11; there is no WSL way here.',
              )
            : WslFinding(check, passed: true, words: build == null ? '' : 'build $build');
      case WslCheck.installed:
        final all = await _wsl.distributions();
        return all.isEmpty
            ? WslFinding(
                check,
                passed: false,
                words:
                    'WSL answers with no distribution. Install WSL '
                    'and a distribution from a terminal: wsl --install -d Ubuntu-26.04 — then come back here.',
              )
            : WslFinding(check, passed: true);
      case WslCheck.wsl2:
        final why = await _wsl.whyNotNow(distribution);
        return WslFinding(check, passed: why == null, words: why ?? '');
      case WslCheck.supported:
        final read = await _run(distribution, const <String>['cat', '/etc/os-release'], asRoot: false);
        final release = OsRelease.parse(read.said);
        system = release;
        return release.supported
            ? WslFinding(check, passed: true, words: release.name)
            : WslFinding(
                check,
                passed: false,
                words:
                    '$distribution is ${release.name}. Porelo supports '
                    'Ubuntu 26.04 or later, Debian 13, and Fedora 43 and 44, so nothing is offered to set it up here.',
              );
      case WslCheck.systemd:
        final state = await _run(distribution, const <String>['systemctl', 'is-system-running'], asRoot: false);
        final running = <String>{'running', 'degraded', 'starting'}.contains(state.said.trim());
        return running
            ? WslFinding(check, passed: true, words: state.said.trim())
            : WslFinding(
                check,
                passed: false,
                words:
                    'systemd does not run in it. Porelo runs as a '
                    'user service, so systemd must be turned on, and the distribution restarted.',
              );
      case WslCheck.porelo:
        final version = await _run(distribution, const <String>['porelo', '--version'], asRoot: false);
        return version.code == 0
            ? WslFinding(check, passed: true, words: version.said.trim())
            : WslFinding(check, passed: false, words: 'Porelo is not installed in it.');
      case WslCheck.daemon:
        final answering = await (answers?.call(machine) ?? Future<bool>.value(false));
        return answering
            ? WslFinding(check, passed: true)
            : WslFinding(
                check,
                passed: false,
                words:
                    'Porelo is installed, and its daemon does not '
                    'answer. Setting it up as its user starts it.',
              );
    }
  }

  @override
  Future<void> checkAfterSetup() => check();

  /// The user the distribution runs as by default: the one Porelo is set up for.
  Future<String> user() async => (await _run(distribution, const <String>['id', '-un'], asRoot: false)).said.trim();

  @override
  Future<({int code, String said})> runLine(
    List<String> command, {
    required bool asRoot,
    void Function(String words)? onSaid,
  }) => _run(distribution, command, asRoot: asRoot);

  /// The line that turns systemd on, shown before it runs, as root.
  static const turnSystemdOn = SetupLine(
    <String>['sh', '-c', "printf '[boot]\\nsystemd=true\\n' >> /etc/wsl.conf"],
    asRoot: true,
    why: 'Turns systemd on for the next start of the distribution.',
  );

  /// Turns systemd on and restarts the distribution, after its own yes: everything running in it
  /// ends. The next call into it starts it again, the one time the interface starts a distribution.
  Future<void> turnOnSystemdAndRestart({required Future<int> Function(List<String> arguments) wslExe}) async {
    await runSetup(const <SetupLine>[turnSystemdOn]);
    if (stopped != null) return;
    final ended = await wslExe(<String>['--terminate', distribution]);
    record?.call('wsl.exe --terminate $distribution', 'exit $ended');
    if (ended != 0) stopped = 'wsl.exe --terminate $distribution ended with $ended.';
    notifyListeners();
  }

  static Future<({int code, String said})> _runForReal(
    String distribution,
    List<String> command, {
    bool asRoot = false,
  }) async {
    final arguments = <String>[
      '-d',
      distribution,
      if (asRoot) ...<String>['-u', 'root'],
      '--exec',
      ...command,
    ];
    final result = await Wsl.runWslExe(arguments);
    return (code: result.code, said: decodeWsl(result.printed));
  }
}
