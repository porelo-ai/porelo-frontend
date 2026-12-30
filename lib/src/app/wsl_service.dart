import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_block/porelo_block.dart';

import 'loopback_carrier.dart';
import 'machines.dart' show noPoreloHere;
import 'ready_relays.dart';
import 'service_relays.dart';
import 'wsl.dart';

/// Starts a relay; stood in for in tests.
typedef StartWslRelay = Future<Process> Function(String program, List<String> arguments);

/// The way from a block to a service in this computer's WSL distribution, on Windows: `porelo daemon connect` there,
/// joined to the service's socket, which is first proven the account's own. The relay checks nothing of the socket it
/// is given, so this proof is the only one.
class WslServiceWay extends RelayWay {
  /// Takes the distribution, and the budget that says how many relays wait ready.
  WslServiceWay(this.distribution, {this.user = '', Wsl? wsl, this._start = Process.start, CarrierBudget? budget})
    : _wsl = wsl ?? Wsl(),
      _budget = budget ?? CarrierBudget.window;

  /// The distribution's name, or empty where Windows has none.
  final String distribution;

  /// The account a person chose there, or empty for the distribution's own user.
  final String user;

  final Wsl _wsl;
  final StartWslRelay _start;
  final CarrierBudget _budget;
  int? _uid;

  /// The connection of [machine] to [service] in the distribution.
  RelayConnection connection(String machine, BlockService service) =>
      RelayConnection(machine, service, this, ready: _budget.ready);

  /// The uid of the account `wsl.exe` runs a program as. **Nothing is called in a distribution that does not run**,
  /// which would start it: that is refused as unreachable, in words saying why.
  Future<int> account() async {
    if (distribution.isEmpty) throw unreachableService(noPoreloHere);
    if (_uid == null || !await _wsl.runs(distribution)) {
      // What was read before a stop may be another account's after it.
      _uid = null;
      if (await _wsl.whyNotNow(distribution) case final why?) throw unreachableService(why);
    }
    if (_uid case final known?) return known;
    final said = await _wsl.inside(distribution, const ['id', '-u'], account: user);
    final first = const LineSplitter().convert(said.printed).firstOrNull?.trim() ?? '';
    final uid = said.code == 0 && RegExp(r'^\d+$').hasMatch(first) ? int.tryParse(first) : null;
    if (uid == null) {
      throw unreachableService('$distribution did not say which account this window reaches there.');
    }
    return _uid = uid;
  }

  /// What runs [argv] in the distribution, as [account], with that account's runtime directory.
  Future<List<String>> commandFor(List<String> argv) async {
    // `env` would read such a first word as an option or a variable of its own.
    if (argv.first.isEmpty || argv.first.startsWith('-') || argv.first.contains('=')) {
      throw BlockRefusal('NoProgram', '"${argv.first}" names no program, so none was run.');
    }
    return Wsl.runIn(distribution, ['env', 'XDG_RUNTIME_DIR=/run/user/${await account()}', ...argv], account: user);
  }

  @override
  Future<String> prove(BlockService service, Future<void> abandoned) async {
    final uid = await account();
    final steps = <String>['/run/user/$uid'];
    for (final segment in service.socket.split('/')) {
      steps.add('${steps.last}/$segment');
    }
    final said = await _wsl.inside(distribution, ['stat', '-c', '%f %u %n', '--', ...steps], account: user);
    return provenSocket(said.printed, service, uid: uid, on: distribution, at: 'in $distribution');
  }

  /// A relay's start would start a stopped distribution, so it is asked first. One started again may run programs as
  /// another account, which the proof was not made for.
  @override
  Future<bool> stillHolds(String path) async => path.startsWith('/run/user/${await account()}/');

  @override
  Future<PlacedRelay> start(String path, Future<void> abandoned) async {
    final command = Wsl.relayTo(distribution, socket: path, account: user);
    try {
      return (relay: WatchedRelay(await _start(command.first, command.sublist(1))), place: null);
    } on ProcessException catch (failed) {
      throw unreachableService('`${command.first}` could not be started: ${failed.message}');
    }
  }

  @override
  Future<PlacedRelay> startReady(String path, Future<void> abandoned) async {
    if (!await stillHolds(path)) throw unreachableService('$distribution runs programs as another account now.');
    return start(path, abandoned);
  }

  @override
  String wordsOf(List<int> said) => decodeWsl(said);
}
