import 'dart:convert';

import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_host/porelo_host.dart' show inTheLoginShell, quoteForAShell;

import '../wire/daemon_exception.dart';
import '../wire/limit_factors.dart';
import 'desk.dart';
import 'host_logins.dart';
import 'machines.dart';
import 'ready_relays.dart';
import 'service_relays.dart';

/// The way from a block to a service on a machine of a host card, on Windows, whose ssh can neither keep a connection
/// nor listen for one: each relay is `porelo daemon connect` over a login of its own, joined to the service's socket.
/// Nothing listens on this computer, so there is nothing to prove here.
class HostServiceWay extends RelayWay {
  /// Takes the machine, its logins, and whether its connection is up.
  HostServiceWay(this._machine, this._logins, {required this._isUp});

  final Machine _machine;
  final HostLogins _logins;
  final bool Function() _isUp;

  static const _mostAnswered = 64 * 1024;

  /// The connection of the machine to [service].
  RelayConnection connection(String machine, BlockService service) =>
      RelayConnection(machine, service, this, ready: _logins.budget.ready);

  /// Asks in one login for the account's number, each step of the way to the socket, and whether it takes a connection.
  @override
  Future<String> prove(BlockService service, Future<void> abandoned) async {
    if (!RegExp(r'^[A-Za-z0-9._/-]+$').hasMatch(service.socket)) {
      throw BlockConnectRefused(
        BlockConnectFailure.wrongUse,
        'wrongUse',
        "The service's socket '${service.socket}' must be a plain path: letters, digits, '.', '_', '-' and '/'.",
      );
    }
    _refuseLetGo();
    final ({int code, String out, String err}) asked;
    try {
      asked = await _logins.ask(
        _sshRunning('sh -c ${quoteForAShell(_steps)} sh ${service.socket.split('/').map(quoteForAShell).join(' ')}'),
        abandoned: abandoned,
        within: machineWait(_logins.budget.login, machine: _machine.name),
        most: _mostAnswered,
      );
    } on Disconnected catch (failed) {
      throw unreachableService(failed.message);
    }
    final lines = const LineSplitter().convert(asked.out);
    final uid = lines.map((each) => RegExp(r'^uid (\d+)$').firstMatch(each)?[1]).nonNulls.firstOrNull;
    if (asked.code != 0 || uid == null) {
      throw unreachableService(
        '${_machine.name} could not be asked for ${service.socket} (exit code ${asked.code})'
        '${asked.err.trim().isEmpty ? '.' : ': ${asked.err.trim()}'}',
      );
    }
    final path = provenSocket(asked.out, service, uid: int.parse(uid), on: _machine.name, at: 'on ${_machine.name}');
    if (lines.contains('answers')) return path;
    if (lines.contains('refuses')) {
      throw BlockConnectRefused(
        BlockConnectFailure.refused,
        'refused',
        'The service at $path on ${_machine.name} is there but does not take a connection.',
      );
    }
    throw unreachableService(
      'Whether the service at $path on ${_machine.name} takes a connection could not be tried: there is no python3 '
      'there, and nothing is seen listening at it.',
    );
  }

  // Run by `sh` with the steps below the runtime directory as its arguments. It stops at the first step that another
  // account owns, may write or has linked elsewhere, so nothing is connected to before its way is the account's own; why
  // is then said by [provenSocket]. Without python3 only the kernel's own list of listening sockets can say that one
  // answers, compared as it is written there; what it does not list is not known to.
  static const _steps =
      r'u=$(id -u) || exit 4; echo "uid $u"; p=/run/user/$u; l=$(stat -c "%f %u %n" -- "$p"); echo "$l"; '
      r'for s in "$@"; do case "$l" in 4?[02468ace][014589cd]" $u "*) ;; *) exit 0;; esac; '
      r'd=$l; p="$p/$s"; l=$(stat -c "%f %u %n" -- "$p"); echo "$l"; done; '
      r'case "$d" in "41c0 $u "*) ;; *) exit 0;; esac; case "$l" in "c180 $u "*) ;; *) exit 0;; esac; '
      r'if command -v python3 >/dev/null 2>&1; then '
      r'if python3 -I -c "import socket,sys;socket.socket(socket.AF_UNIX).connect(sys.argv[1])" "$p" 2>/dev/null; '
      r'then echo answers; else echo refuses; fi; '
      r'else a=untried; while read -r _ _ _ f _ _ _ n; do '
      r'if [ "$f" = 00010000 ] && [ "$n" = "$p" ]; then a=answers; fi; '
      r'done 2>/dev/null </proc/net/unix; echo "$a"; fi';

  void _refuseLetGo() {
    if (!_isUp()) throw unreachableService('${_machine.name} is not connected in this window.');
  }

  /// The ssh that runs [line] there, never over a kept connection, which this system's ssh has none of.
  List<String> _sshRunning(String line) => [
    openSsh('ssh'),
    ..._machine.loginSshOptionsOn(environment: desk.environment, windows: desk.isWindows),
    '-T',
    for (final option in [
      'BatchMode=yes',
      'ControlMaster=no',
      'ControlPath=none',
      // One whose network went would stay open without end.
      'ServerAliveInterval=${machineSeconds(15, machine: _machine.name)}',
    ]) ...['-o', option],
    '--',
    _machine.host,
    line,
  ];

  List<String> _relay(String path, String marker) =>
      _sshRunning(inTheLoginShell("echo $marker; porelo daemon connect --socket '$path'"));

  @override
  Future<bool> stillHolds(String path) async {
    _refuseLetGo();
    return true;
  }

  @override
  Future<PlacedRelay> start(String path, Future<void> abandoned) async {
    final place = await _logins.services.enter(abandoned: abandoned);
    if (place == null) throw unreachableService('The way to $path on ${_machine.name} was let go.');
    final WatchedRelay relay;
    try {
      relay = await _logins.relay((marker) => _relay(path, marker), abandoned: abandoned);
    } on Object catch (failed) {
      place.leave();
      if (failed is Disconnected) throw unreachableService(failed.message);
      rethrow;
    }
    void left(Object? _) => place.leave();
    relay.exitCode.then<void>(left, onError: left).ignore();
    if (relay.reached) return (relay: relay, place: place);
    final words = await relay.lastWords;
    throw unreachableService(
      words.isEmpty ? 'The login to ${_machine.name} ended before its connection began.' : words,
    );
  }

  @override
  Future<PlacedRelay> startReady(String path, Future<void> abandoned) {
    _refuseLetGo();
    return startReadyOver(_logins, (marker) => _relay(path, marker), abandoned);
  }

  @override
  String wordsOf(List<int> said) => utf8.decode(said, allowMalformed: true);
}
