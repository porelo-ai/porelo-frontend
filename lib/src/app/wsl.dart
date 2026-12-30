import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../wire/backend.dart' show NotNow;
import '../wire/limit_factors.dart';
import 'lima.dart' show Lima, PoreloElsewhere, PoreloInVm;

/// Runs `wsl.exe` with arguments and answers its exit code and the bytes it printed. Injectable,
/// so the distributions of a test are whatever it says.
typedef RunWsl = Future<({int code, List<int> printed})> Function(List<String> arguments);

/// A WSL distribution of the Windows user, as `wsl.exe` lists it.
class WslDistribution {
  /// Constructor taking each field as `wsl.exe` lists it.
  const WslDistribution({required this.name, required this.running, required this.version, this.isDefault = false});

  /// Its name, as `wsl.exe -d` takes it.
  final String name;

  /// Whether it runs now. Calling into a stopped one starts it, so that needs the person's press.
  final bool running;

  /// 2 for WSL2, 1 for WSL1, 0 where `wsl.exe` did not say.
  final int version;

  /// Whether `wsl.exe` marks it as the default, the one `wsl` alone starts.
  final bool isDefault;

  @override
  bool operator ==(Object other) =>
      other is WslDistribution &&
      other.name == name &&
      other.running == running &&
      other.version == version &&
      other.isDefault == isDefault;

  @override
  int get hashCode => Object.hash(name, running, version, isDefault);

  @override
  String toString() => '$name (${running ? 'running' : 'stopped'}, WSL$version)';
}

/// The WSL distributions of the Windows user, read without starting any of them.
///
/// **Only the parts of `wsl.exe`'s answers that do not depend on Windows' language are read**: the
/// names from `-l -q`, which ones run from `-l --running -q`, and the version from the last column
/// of `-l -v`. The state column of `-l -v` is translated ("Running", "Wird ausgeführt"), and a
/// German Windows must not read as one where every distribution is stopped.
class Wsl {
  /// Constructor taking, for a test, how `wsl.exe` is run.
  Wsl({RunWsl? run}) : _run = run ?? runWslExe;

  final RunWsl _run;

  /// The distributions, or an empty list where WSL is not installed or answers nothing.
  Future<List<WslDistribution>> distributions() async {
    final all = await _names(<String>['-l', '-q']);
    if (all.isEmpty) return const <WslDistribution>[];
    final running = (await _names(<String>['-l', '--running', '-q'])).toSet();
    final verbose = await _text(<String>['-l', '-v']);
    final versions = _versions(verbose, names: all);
    final standard = _default(verbose);
    return <WslDistribution>[
      for (final name in all)
        WslDistribution(
          name: name,
          running: running.contains(name),
          version: versions[name] ?? 0,
          isDefault: name == standard,
        ),
    ];
  }

  /// The one named [name], or null when there is none of that name.
  Future<WslDistribution?> distribution(String name) async {
    for (final each in await distributions()) {
      if (each.name == name) return each;
    }
    return null;
  }

  /// The distribution's state, read on Windows without starting it; a failed query stays a failure.
  Future<WslDistribution> checkedDistribution(String name) async {
    Future<String> checked(List<String> arguments) async {
      try {
        final answer = await _run(arguments);
        final said = decodeWsl(answer.printed).trim();
        if (answer.code != 0) {
          throw NotNow(
            'WSL could not list its distributions: ${said.isEmpty ? 'exit ${answer.code}' : said}. '
            'Try again, or check WSL in PowerShell.',
          );
        }
        return said;
      } on ProcessException catch (failed) {
        throw NotNow('WSL could not be started: ${failed.message}. Check WSL in PowerShell and try again.');
      }
    }

    final names = const LineSplitter().convert(await checked(['-l', '-q'])).map((each) => each.trim());
    if (!names.contains(name)) throw NotNow('WSL does not list $name. Check its name in PowerShell with wsl --list.');
    final running = const LineSplitter().convert(await checked(['-l', '--running', '-q']));
    final verbose = await checked(['-l', '-v']);
    return WslDistribution(
      name: name,
      running: running.any((each) => each.trim() == name),
      version: _versions(verbose, names: names)[name] ?? 0,
    );
  }

  /// The distribution whose own user set Porelo up, the default one first; null where there is none. Where none was set
  /// up, those with a Porelo installed are answered, each with that user, since Porelo may be set up in another account;
  /// no other account is looked at for that.
  ///
  /// One of a container program's own holds no person's Porelo and is passed over. One that is stopped is not asked,
  /// since asking would start it, and counts as set up: its page says that it is stopped. So does one that did not say.
  /// Beside one found with a Porelo installed a stopped one no longer counts.
  Future<({String? setUp, List<PoreloElsewhere> elsewhere})> lookForPorelo() async {
    final all = [
      for (final each in await distributions())
        if (!_ofAContainerProgram.hasMatch(each.name)) each,
    ];
    final elsewhere = <PoreloElsewhere>[];
    for (final each in [...all.where((each) => each.isDefault), ...all.where((each) => !each.isDefault)]) {
      final has = await poreloIn(each.name);
      if (has == PoreloInVm.none) continue;
      if (has == null && elsewhere.isNotEmpty && !each.running) continue;
      final user = has == PoreloInVm.installed ? await ownUser(each.name) : null;
      if (user == null) return (setUp: each.name, elsewhere: const <PoreloElsewhere>[]);
      elsewhere.add((vm: each.name, account: user));
    }
    return (setUp: null, elsewhere: elsewhere);
  }

  /// How far Porelo is in the distribution [name] for its own user or [account]; null where it did not say or does not
  /// run, looked at right before, so one just stopped stays stopped. Asked without a login shell, as every call into it
  /// runs.
  Future<PoreloInVm?> poreloIn(String name, {String account = ''}) async {
    if (!await runs(name)) return null;
    final asked = await inside(name, const ['sh', '-c', Lima.whetherSetUp], account: account);
    if (asked.code != 0) return null;
    return switch (_lastLine(asked.printed)) {
      'none' => PoreloInVm.none,
      'installed' => PoreloInVm.installed,
      'set up' => PoreloInVm.setUp,
      _ => null,
    };
  }

  /// Why no Porelo answers a call into the distribution [name] as its own user or [account], where that is because none
  /// is set up there; null for any other reason, and where the distribution does not run, which a question would start.
  Future<NotNow?> whyNoPorelo(String name, {String account = ''}) async {
    if (await notNow(name) != null) return null;
    final has = await poreloIn(name, account: account);
    if (account.isEmpty) {
      final user = has == PoreloInVm.installed ? await ownUser(name) : null;
      return user == null
          ? null
          : NotNow(notSetUpWords((vm: name, account: user)), neverSetUp: true, otherAccount: true);
    }
    if (has == PoreloInVm.setUp) return null;
    // It did not say: only an account the distribution names no more is told.
    if (has == null && !await _lacksAccount(name, account)) return null;
    return NotNow('Porelo is not set up in the account $account of $name any more.', otherAccount: true);
  }

  // Whether the distribution [name] named its accounts, and [account] is none of them.
  Future<bool> _lacksAccount(String name, String account) async {
    if (!await runs(name)) return false;
    final said = await inside(name, Lima.accountsQuestion);
    final lines = const LineSplitter().convert(said.printed);
    return said.code == 0 &&
        lines.any((line) => line.startsWith('root:')) &&
        !lines.any((line) => line.startsWith('$account:'));
  }

  /// What is said where Porelo is installed in a distribution and not set up for its own user, as [found].
  static String notSetUpWords(PoreloElsewhere found) =>
      'Porelo is installed in the WSL distribution ${found.vm}, but not set up in the account ${found.account}, which '
      'WSL starts with.\n'
      'Did you set it up there in another account? Then use that one.'
      // Porelo is never set up for root.
      '${found.account == 'root' ? '' : ' Or set up a new one in ${found.account}: it starts empty, and the other one '
                'stays as it is.'}';

  /// The user the distribution [name] runs programs as by itself, or null where it did not say or does not run.
  Future<String?> ownUser(String name) async {
    if (!await runs(name)) return null;
    final said = await inside(name, const ['id', '-un']);
    final user = _lastLine(said.printed);
    return said.code == 0 && user.isNotEmpty ? user : null;
  }

  /// The ordinary accounts of the distribution [name], which runs, but for its own user: those of a person, never root
  /// nor a system account. Read from its list of accounts alone; nothing in any of them is looked at.
  Future<List<String>> otherAccounts(String name) async {
    if (await notNow(name) case final why?) throw why;
    final said = await inside(name, Lima.accountsQuestion);
    return Lima.accountsSaid(name, (code: said.code, out: said.printed, err: ''));
  }

  static String _lastLine(String printed) =>
      const LineSplitter().convert(printed).map((line) => line.trim()).where((line) => line.isNotEmpty).lastOrNull ??
      '';

  static final _ofAContainerProgram = RegExp(r'^(?:docker-desktop|rancher-desktop|podman-)');

  /// Whether the distribution [name] runs now, asked in one call.
  Future<bool> runs(String name) async => (await _names(<String>['-l', '--running', '-q'])).contains(name);

  /// What [command] printed in the distribution [name], and its exit code; -1 where `wsl.exe` did not start. For a
  /// distribution that runs alone: any other is started by it.
  Future<({int code, String printed})> inside(String name, List<String> command, {String account = ''}) async {
    try {
      final answer = await _run(runIn(name, command, account: account).sublist(1));
      return (code: answer.code, printed: decodeWsl(answer.printed));
    } on ProcessException catch (failed) {
      return (code: -1, printed: failed.message);
    }
  }

  /// Stops just this distribution after the person confirms it, keeping WSL's own answer.
  Future<({int code, String printed})> terminate(String name) async {
    final answer = await _run(['--terminate', name]);
    return (code: answer.code, printed: decodeWsl(answer.printed));
  }

  /// Why the distribution [name] is not to be called into now, or null when it runs as WSL2.
  ///
  /// **Asked before every call into it**, because `wsl.exe -d` starts a distribution that is stopped,
  /// and the interface does so only when the person presses Start.
  Future<NotNow?> notNow(String name) async {
    final WslDistribution found;
    try {
      found = await checkedDistribution(name);
    } on NotNow catch (refused) {
      return refused;
    }
    if (!found.running) {
      final quoted = "'${name.replaceAll("'", "''")}'";
      return NotNow(
        '$name is stopped. Start it in PowerShell with wsl.exe -d $quoted --exec true. Its files and settings stay.',
        stopped: true,
      );
    }
    if (found.version == 1) {
      return NotNow(
        '$name runs under WSL1, which runs neither podman nor systemd. '
        '`wsl --set-version $name 2` converts it; the interface does not run that.',
      );
    }
    return null;
  }

  /// The words of [notNow], for what only says them.
  Future<String?> whyNotNow(String name) async => (await notNow(name))?.message;

  /// What reaches the daemon of the distribution [name]: `porelo daemon connect` in it, its standard
  /// input and output joined to the daemon's socket. **Started as a process of its own, never
  /// through a shell**: Windows PowerShell re-encodes text in its pipes, and every byte
  /// of a call must arrive as it was sent.
  ///
  /// With [socket] it is joined to that socket of another service in the distribution.
  static List<String> relayTo(String name, {String? socket, String account = ''}) => runIn(name, <String>[
    'porelo',
    'daemon',
    'connect',
    if (socket != null) ...<String>['--socket', socket],
  ], account: account);

  /// What runs [command] in the distribution [name]. **`--exec`, not `--`**: after `--`, `wsl.exe`
  /// hands the words to the distribution's shell, which splits them again, so a task's name with a
  /// space or a quote in it would arrive as something else. `--exec` runs the program with exactly
  /// these arguments. It runs as [account], for none as the distribution's own user, or [asRoot].
  static List<String> runIn(String name, List<String> command, {bool asRoot = false, String account = ''}) => <String>[
    'wsl.exe',
    '-d',
    name,
    if (asRoot) ...<String>['-u', 'root'] else if (account.isNotEmpty) ...<String>['-u', account],
    '--exec',
    ...command,
  ];

  Future<List<String>> _names(List<String> arguments) async => <String>[
    for (final line in const LineSplitter().convert(await _text(arguments)))
      if (line.trim().isNotEmpty) line.trim(),
  ];

  Future<String> _text(List<String> arguments) async {
    try {
      final answer = await _run(arguments);
      return answer.code == 0 ? decodeWsl(answer.printed) : '';
    } on ProcessException {
      return '';
    }
  }

  /// The distribution `wsl.exe -l -v` marks with `*`, or null.
  static String? _default(String verbose) {
    for (final line in const LineSplitter().convert(verbose).skip(1)) {
      final marked = RegExp(r'^\s*\*\s*(\S+)').firstMatch(line);
      if (marked != null) return marked.group(1);
    }
    return null;
  }

  static Map<String, int> _versions(String verbose, {required Iterable<String> names}) {
    final versions = <String, int>{};
    final longestFirst = names.toList()..sort((a, b) => b.length.compareTo(a.length));
    final lines = const LineSplitter().convert(verbose).skip(1);
    for (final line in lines) {
      final row = line.replaceFirst(RegExp(r'^\s*\*?\s*'), '');
      final words = row.split(RegExp(r'\s+'));
      if (words.length < 3) continue;
      final version = int.tryParse(words.last);
      final name = longestFirst.where((each) => RegExp('^${RegExp.escape(each)}\\s+').hasMatch(row)).firstOrNull;
      if (version != null && name != null) versions[name] = version;
    }
    return versions;
  }

  /// Runs `wsl.exe` with [arguments] and answers what it printed, its standard error after its
  /// standard output. `WSL_UTF8=1` asks for UTF-8, which older `wsl.exe` ignores; [decodeWsl] reads
  /// either.
  ///
  /// **Bounded, with nothing on its input**: where WSL is not installed, `wsl.exe` can be a stub that
  /// prints a notice and waits for a key. Its input is closed at once, and after [within] it is
  /// ended and answered as having failed, so nothing here waits for ever.
  static Future<({int code, List<int> printed})> runWslExe(
    List<String> arguments, {
    Duration within = const Duration(seconds: 20),
  }) async {
    final process = await Process.start('wsl.exe', arguments, environment: const <String, String>{'WSL_UTF8': '1'});
    unawaited(process.stdin.close());
    final out = <int>[];
    final err = <int>[];
    final reading = Future.wait(<Future<void>>[process.stdout.forEach(out.addAll), process.stderr.forEach(err.addAll)]);
    final code = await process.exitCode.timeout(
      machineWait(within),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    await reading.timeout(const Duration(seconds: 2), onTimeout: () => <void>[]);
    return (code: code, printed: <int>[...out, ...err]);
  }
}

/// What `wsl.exe` printed, as text. **It prints UTF-16 unless told otherwise**, so the bytes are
/// read as UTF-16 little-endian where every second byte of the start is zero, and as UTF-8 else.
String decodeWsl(List<int> printed) {
  var bytes = printed;
  if (bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xfe) bytes = bytes.sublist(2);
  final looksWide =
      bytes.length >= 2 &&
      bytes.length.isEven &&
      Iterable<int>.generate(bytes.length ~/ 2 < 8 ? bytes.length ~/ 2 : 8).every((i) => bytes[2 * i + 1] == 0);
  if (!looksWide) return utf8.decode(bytes, allowMalformed: true).replaceAll('\r', '');
  final units = <int>[for (var i = 0; i + 1 < bytes.length; i += 2) bytes[i] | bytes[i + 1] << 8];
  return String.fromCharCodes(units).replaceAll('\r', '').replaceAll('\u0000', '');
}
