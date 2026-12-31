import 'dart:convert';
import 'dart:io' show File, Platform, ProcessException;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'connections.dart' show onTheMachine;
import 'desk.dart';
import 'login_forward.dart' show cardMaster;
import 'machines.dart';
import 'run_here.dart';
import 'wsl.dart';

/// Runs one program like [runHere], reading its output in [encoding].
typedef RunIn = Future<Ran> Function(
  String program,
  List<String> arguments, {
  String? inDirectory,
  Map<String, String> environment,
  String? input,
  Encoding encoding,
});

/// The command that answers for the organization and the person's identity on every system, with no Porelo beside it.
const poreloClient = 'porelo-client';

/// Where [poreloClient] is taken to be while tests run, so that none starts the one installed on that computer; null in
/// the window.
@visibleForTesting
String? poreloClientInTests;

/// Where [poreloClient] is on [system]: on Linux found as `porelo` itself is, an install for one account included; on
/// Windows and macOS the one the app brings, by its full path beside [app], the window's own program.
String poreloClientHere({String? system, String? app}) {
  final inTests = poreloClientInTests;
  if (inTests != null && system == null && app == null) return inTests;
  final own = File(app ?? Platform.resolvedExecutable).parent.path;
  return switch (system ?? Platform.operatingSystem) {
    'windows' => '$own\\$poreloClient.exe',
    'macos' => '${File(own).parent.path}/Helpers/$poreloClient',
    _ => poreloClient,
  };
}

/// Runs [poreloClient] on this computer, the same on every system; its words and answers are UTF-8, whatever this
/// computer's own code page. One that is not there is refused as not started, with what to update.
Future<Ran> runPoreloClient(
  String program,
  List<String> arguments, {
  String? inDirectory,
  Map<String, String> environment = const <String, String>{},
  String? input,
}) => poreloClientRunner()(program, arguments, inDirectory: inDirectory, environment: environment, input: input);

/// [runPoreloClient] over [run], for the program [client] names; [poreloClientHere] by default.
RunHere poreloClientRunner({RunIn run = runHere, String Function()? client}) =>
    (
      String program,
      List<String> arguments, {
      String? inDirectory,
      Map<String, String> environment = const <String, String>{},
      String? input,
    }) async {
      if (program != poreloClient) throw ArgumentError.value(program, 'program', 'only $poreloClient runs here');
      final Ran ran;
      try {
        ran = await run(
          (client ?? poreloClientHere)(),
          arguments,
          inDirectory: inDirectory,
          environment: environment,
          input: input,
          encoding: utf8,
        );
      } on ProcessException catch (failed) {
        // 2 and 3 are no such file and no such folder; another failure leaves the caller's own words.
        if (failed.errorCode == 2 || failed.errorCode == 3) throw PoreloNotStarted(poreloClientMissing());
        rethrow;
      }
      if (_doesNotKnow(ran)) throw PoreloNotStarted(poreloClientTooOld());
      return ran;
    };

/// Whether [ran] is [poreloClient] refusing a command or an option it does not know, before it did anything: 2 for its
/// first word, 64 below it. A value it refuses has the same reason, so its words tell the two apart.
bool _doesNotKnow(Ran ran) {
  if (ran.code != 2 && ran.code != 64) return false;
  try {
    return switch (jsonDecode(ran.out)) {
      {'reason': 'usage', 'words': final String words} => RegExp(
        r"^'.*' (is not an option of|has no command called) '.*'$",
      ).hasMatch(words),
      _ => false,
    };
  } on FormatException {
    return false;
  }
}

/// What to do where [poreloClient] is missing.
String poreloClientMissing({String? system}) => (system ?? Platform.operatingSystem) == 'linux'
    ? 'The command $poreloClient is not installed here, so nothing was asked. Install the package '
          '$poreloClient. If an older Porelo is installed here, update it too.'
    : 'The command $poreloClient is missing beside this app, so nothing was asked. Install the app again.';

/// What to do where [poreloClient] does not know what this window asks it.
String poreloClientTooOld({String? system}) =>
    'The command $poreloClient here is older than this window needs, so nothing was done. '
    '${(system ?? Platform.operatingSystem) == 'linux' ? 'Update the package $poreloClient.' : 'Install the app again.'}';

final _command = RegExp(r'(^|\s)(porelo|ssh|git)(-[a-z]+)*( [a-z-]+)*$');

/// What a program said, as a sentence: a capital letter first and a period last. A first or last word that may be of an
/// address, a path or a command stays as it is, and so does the first of one that [goesOn] behind a colon.
String asSentence(String said, {bool goesOn = false}) {
  final words = said.trim();
  final last = RegExp(r'''(^|[\s("'])([A-Za-z]+|\d+)[)"']?$''').hasMatch(words) && !_command.hasMatch(words);
  final first = !goesOn && RegExp(r'^[a-z]+[ ,]').hasMatch(words) && !RegExp(r'^(porelo|ssh|git)\b').hasMatch(words);
  final begun = first ? words[0].toUpperCase() + words.substring(1) : words;
  return last ? '$begun.' : begun;
}

/// How a command of [poreloClient] takes the forge's token at its terminal, asked for only where the forge needs one:
/// from the person's KeePassXC file [secrets], where one is declared, or typed.
List<String> forgeTokenOption(String? secrets) =>
    secrets == null ? const ['--ask-token'] : ['--token-from-keepassxc', secrets];

/// Who asks for the password of a KeePassXC file in a terminal [poreloClient] runs in: on Windows Porelo asks and hands it
/// to KeePassXC, elsewhere KeePassXC asks by itself.
String get asksForKeePassXc => desk.isWindows ? 'Porelo' : 'KeePassXC';

/// What a person is told before such a terminal opens.
String get keePassXcTerminalOpens => desk.isWindows
    ? 'A terminal opens where Porelo asks for the master password of your KeePassXC file.'
    : 'A terminal opens where KeePassXC asks for its master password.';

/// What stands above such a terminal about that password.
String get keePassXcTerminalAsks => desk.isWindows
    ? 'Porelo asks for the master password of your KeePassXC file in this terminal, gives it to KeePassXC and keeps it '
          'nowhere.'
    : 'KeePassXC asks for its master password in this terminal. It goes to KeePassXC and never through this program.';

/// What the explanation above a terminal adds for the forge's token [command] may ask for; empty where it asks for none.
String forgeTokenWords(List<String> command) {
  final from = command.indexOf('--token-from-keepassxc');
  if (from >= 0) {
    return ' To enter the key in the organization, the forge may ask for your token: $asksForKeePassXc then asks for the '
        'password of ${command[from + 1]} here too.';
  }
  return command.contains('--ask-token')
      ? ' To enter the key in the organization, the forge may ask for your token: type it here too.'
      : '';
}

/// [command] as a terminal here runs it: [poreloClient] by its place on this computer.
List<String> poreloClientCommandHere(List<String> command) =>
    command.first == poreloClient ? <String>[poreloClientHere(), ...command.skip(1)] : command;

/// Runs Porelo's command line where Porelo is: here on Linux, on Windows in the WSL distribution that is this computer,
/// through `wsl.exe`, and on macOS in the Lima VM that is this computer, over this window's connection to it, since
/// neither has a `porelo`.
Future<Ran> runPorelo(
  String program,
  List<String> arguments, {
  String? inDirectory,
  Map<String, String> environment = const <String, String>{},
  String? input,
}) => poreloRunner()(program, arguments, inDirectory: inDirectory, environment: environment, input: input);

/// Why a distribution is not to be called into now, or null when it may be.
typedef WhyNotNow = Future<String?> Function(String name);

/// [runPorelo] over [run], for the distribution [distribution] names; the one that is this computer by default.
/// [whyNotNow] is asked before every command.
RunHere poreloRunner({RunIn run = runHere, String? Function()? distribution, WhyNotNow? whyNotNow}) =>
    (
      String program,
      List<String> arguments, {
      String? inDirectory,
      Map<String, String> environment = const <String, String>{},
      String? input,
    }) async {
      if (desk.isMac) {
        if (inDirectory != null || environment.isNotEmpty) {
          throw ArgumentError('Porelo in a Lima VM is run with no directory and no environment of this computer.');
        }
        final command = _inTheVm(<String>[program, ...arguments], terminal: false);
        return run(command.first, command.skip(1).toList(), input: input, encoding: utf8);
      }
      if (!desk.isWindows) {
        return run(program, arguments, inDirectory: inDirectory, environment: environment, input: input);
      }
      // Neither reaches the distribution through wsl.exe, so a caller asking for one is refused, not quietly ignored.
      if (inDirectory != null || environment.isNotEmpty) {
        throw ArgumentError('Porelo in WSL is run with no directory and no environment of this computer.');
      }
      final command = await _inTheDistribution(run, distribution, whyNotNow, <String>[program, ...arguments]);
      // What Linux prints is UTF-8, whatever this Windows' own code page.
      return run(command.first, command.skip(1).toList(), input: input, encoding: utf8);
    };

/// [command] as it runs Porelo where Porelo is: as it is on Linux, and on Windows in the WSL distribution that is this
/// computer, its Windows paths named as the distribution reaches them, or on macOS in the Lima VM that is this
/// computer, for a terminal the person sees.
Future<List<String>> poreloCommandHere(
  List<String> command, {
  RunIn run = runHere,
  String? Function()? distribution,
  WhyNotNow? whyNotNow,
}) async => desk.isWindows
    ? await _inTheDistribution(run, distribution, whyNotNow, command)
    : desk.isMac
    ? _inTheVm(command, terminal: true)
    : command;

/// [command] in the Lima VM that is this computer, over the connection this window holds to it.
List<String> _inTheVm(List<String> command, {required bool terminal}) {
  final machine = Machine.thisComputersVm;
  if (machine == null) throw const PoreloNotStarted(noPoreloHere);
  final line = machine.whyNotReachableHere == null && cardMaster(machine.controlSocket!) != null
      ? onTheMachine(machine, command, terminal: terminal)
      : null;
  if (line == null) throw PoreloNotStarted('${machine.name} is not connected in this window, so nothing was asked.');
  return line;
}

Future<List<String>> _inTheDistribution(
  RunIn run,
  String? Function()? distribution,
  WhyNotNow? whyNotNow,
  List<String> command,
) async {
  final name = (distribution ?? () => Machine.thisComputersDistribution)();
  if (name == null || name.isEmpty) {
    throw const PoreloNotStarted(noPoreloHere);
  }
  // `wsl.exe -d` starts a distribution that is stopped, and the window never does; `wslpath` below is such a call too.
  if (await (whyNotNow ?? Wsl().whyNotNow)(name) case final why?) throw PoreloNotStarted(why);
  final account = distribution == null ? Machine.thisComputersAccount : '';
  return Wsl.runIn(name, <String>[
    for (final each in command) await _named(run, name, account, each),
  ], account: account);
}

/// Porelo's command line was not started, so nothing was done: no distribution or VM to run it in, one that is
/// stopped or not connected, or a path it cannot reach. Said with its words, and never taken for a run whose outcome is
/// unknown.
class PoreloNotStarted extends WorkspaceRefused {
  /// Keeps a sentence that is safe to show.
  const PoreloNotStarted(super.words);
}

/// A Windows path as [distribution] names it, by `wslpath -a` run there; any other argument as it is.
///
/// A path is what Windows' own file dialogs answer: a drive and a backslash, or a share. A forge address such as
/// `g:/owner/repository.git` has a forward slash and stays as it is.
Future<String> _named(RunIn run, String distribution, String account, String argument) async {
  if (!RegExp(r'^([A-Za-z]:\\|\\\\)').hasMatch(argument)) return argument;
  final command = Wsl.runIn(distribution, <String>['wslpath', '-a', argument], account: account);
  final ran = await run(command.first, command.skip(1).toList(), encoding: utf8);
  final named = ran.out.trim();
  if (ran.code != 0 || named.isEmpty) {
    throw PoreloNotStarted('$distribution cannot reach $argument. Choose a file on a drive it reaches.');
  }
  return named;
}
