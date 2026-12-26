import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../wire/backend.dart' show NotNow;
import '../wire/limit_factors.dart';

/// Runs `wsl.exe` with arguments and answers its exit code and the bytes it printed. Injectable,
/// so the distributions of a test are whatever it says.
typedef RunWsl = Future<({int code, List<int> printed})> Function(List<String> arguments);

/// A WSL distribution of the Windows user, as `wsl.exe` lists it.
class WslDistribution {
  /// Constructor taking each field as `wsl.exe` lists it.
  const WslDistribution({required this.name, required this.running, required this.version, this.isDefault = false});

  /// Its name, as `wsl.exe -d` takes it.
  final String name;

  /// Whether it runs now. **A stopped one is never started by the interface**: calling into it
  /// would start it, with its memory and its processors.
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
    final versions = _versions(verbose);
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

  /// The distribution with a Porelo in it, the default one first; null where there is none.
  ///
  /// One of a container program's own holds no person's Porelo and is passed over. One that is stopped is not asked,
  /// since asking would start it, and counts as having one: its page says that it is stopped.
  Future<String?> withPorelo() async {
    final all = [
      for (final each in await distributions())
        if (!_ofAContainerProgram.hasMatch(each.name)) each,
    ];
    for (final each in [...all.where((each) => each.isDefault), ...all.where((each) => !each.isDefault)]) {
      if (!each.running) return each.name;
      // Asked without a login shell, as every call into it runs. Only its own `no` is one: a call that failed, or a
      // wsl.exe that ended with an error of its own, says nothing.
      final found = await inside(each.name, const ['sh', '-c', 'command -v porelo >/dev/null && echo yes || echo no']);
      if (found.code != 0 || found.printed.trim() != 'no') return each.name;
    }
    return null;
  }

  static final _ofAContainerProgram = RegExp(r'^(?:docker-desktop|rancher-desktop|podman-)');

  /// Whether the distribution [name] runs now, asked in one call.
  Future<bool> runs(String name) async => (await _names(<String>['-l', '--running', '-q'])).contains(name);

  /// What [command] printed in the distribution [name], and its exit code; -1 where `wsl.exe` did not start. For a
  /// distribution that runs alone: any other is started by it.
  Future<({int code, String printed})> inside(String name, List<String> command) async {
    try {
      final answer = await _run(runIn(name, command).sublist(1));
      return (code: answer.code, printed: decodeWsl(answer.printed));
    } on ProcessException catch (failed) {
      return (code: -1, printed: failed.message);
    }
  }

  /// Why the distribution [name] is not to be called into now, or null when it runs as WSL2.
  ///
  /// **Asked before every call into it**, because `wsl.exe -d` starts a distribution that is stopped,
  /// and the interface never does: the person starts it.
  Future<NotNow?> notNow(String name) async {
    final found = await distribution(name);
    if (found == null) {
      return NotNow('There is no WSL distribution called $name for this Windows user, or WSL does not answer.');
    }
    if (!found.running) {
      return NotNow(
        '$name is stopped, and this window does not start it. Start it yourself, for example from the Start menu; '
        'it is then reached again by itself.',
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
  static List<String> relayTo(String name, {String? socket}) => runIn(name, <String>[
    'porelo',
    'daemon',
    'connect',
    if (socket != null) ...<String>['--socket', socket],
  ]);

  /// What runs [command] in the distribution [name]. **`--exec`, not `--`**: after `--`, `wsl.exe`
  /// hands the words to the distribution's shell, which splits them again, so a task's name with a
  /// space or a quote in it would arrive as something else. `--exec` runs the program with exactly
  /// these arguments.
  static List<String> runIn(String name, List<String> command) => <String>['wsl.exe', '-d', name, '--exec', ...command];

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

  static Map<String, int> _versions(String verbose) {
    final versions = <String, int>{};
    final lines = const LineSplitter().convert(verbose).skip(1);
    for (final line in lines) {
      final words = line.replaceFirst(RegExp(r'^\s*\*?\s*'), '').split(RegExp(r'\s+'));
      if (words.length < 3) continue;
      final version = int.tryParse(words.last);
      if (version != null) versions[words.first] = version;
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
