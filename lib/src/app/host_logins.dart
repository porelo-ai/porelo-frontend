import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../wire/backend.dart';
import '../wire/daemon_exception.dart';
import '../wire/limit_factors.dart';
import 'loopback_carrier.dart';
import 'ready_relays.dart';

/// Builds a relay's command, which writes the marker as a line of its own right before the relay.
typedef MarkedCommand = List<String> Function(String marker);

/// The logins of this window to one host, whatever they are for: each waits for one of the host's places, holds it until
/// it is done, and is ended where it takes too long. Why one failed is a [Disconnected].
class HostLogins {
  /// Takes what the machine is called, how ssh is told its host, the budget that bounds them, and the host's card, whose
  /// name ssh is told instead of where it leads.
  HostLogins(this.machine, String destination, this.budget, {HostCardSsh? card, this._start = Process.start})
    : _places = budget.loginsOf(_hostOf(destination, card)),
      services = budget.servicesOf(_hostOf(destination, card));

  /// The machine, as the window calls it.
  final String machine;

  /// The budget its places are of.
  final CarrierBudget budget;

  /// The places of the relays that stay open to the host's services.
  final ServiceRelays services;

  final LoginPlaces _places;
  final StartRelay _start;
  static final _random = Random.secure();

  // By address and port: every account and every entry of one host counts together, since its sshd does. A plain entry
  // names no port, so it stands for ssh's own.
  static String _hostOf(String destination, HostCardSsh? card) =>
      '${card?.address ?? destination.split('@').last}:${card?.sshPort ?? 22}'.toLowerCase();

  /// Starts the relay of [command] and answers at once: its output begins once the login is done, and it ends by itself
  /// where that takes too long. Once [abandoned] completed while it still waits, nothing is started.
  Future<WatchedRelay> start(MarkedCommand command, {Future<void>? abandoned}) => _begin(command, abandoned: abandoned);

  /// Starts the relay of [command] and answers once its login is done, or it ended before ([WatchedRelay.reached]). One
  /// that may be given up for another login names [giveWay], which completes `abandoned`.
  Future<WatchedRelay> relay(MarkedCommand command, {Future<void>? abandoned, void Function()? giveWay}) async {
    final WatchedRelay relay;
    try {
      relay = await _begin(command, abandoned: abandoned, giveWay: giveWay);
    } on ProcessException catch (failed) {
      throw Disconnected(
        '`${failed.executable}` could not be started: ${failed.message}',
        reason: DisconnectionReason.relayNotStarted,
      );
    }
    void left(Object? _) => relay.refuse(_notWanted);
    abandoned?.then<void>(left, onError: left);
    await relay.login;
    return relay;
  }

  /// Runs [command], an ssh whose last word is the far command line, to its end within [within] of its login, and answers its exit code and
  /// what it printed. More than [most] bytes of either output are refused, never cut.
  Future<({int code, String out, String err})> ask(
    List<String> command, {
    Future<void>? abandoned,
    required Duration within,
    int? most,
  }) async {
    final relay = await this.relay(_after(command), abandoned: abandoned);
    unawaited(relay.stdin.close().then<void>((_) {}, onError: (Object _) {}));
    final failed = Completer<Never>();
    failed.future.ignore();
    void fail(Disconnected why) {
      if (!failed.isCompleted) failed.completeError(why);
    }

    Future<List<int>> read(Stream<List<int>> from) async {
      final all = <int>[];
      await for (final bytes in from) {
        all.addAll(bytes);
        if (most != null && all.length > most) {
          fail(Disconnected('$machine answered more than $most bytes, so its answer was not read.'));
          break;
        }
      }
      return all;
    }

    final limit = Timer(
      within,
      () => fail(
        Disconnected(
          '$machine did not answer within ${within.inSeconds} seconds${relay.said.isEmpty ? '.' : ': ${relay.said}'}',
          reason: DisconnectionReason.timedOut,
        ),
      ),
    );
    void left(Object? _) => fail(_notWanted);
    abandoned?.then<void>(left, onError: left);
    try {
      final (out, err, code) = await Future.any([
        (read(relay.stdout), read(relay.stderr), relay.exitCode).wait,
        failed.future,
      ]);
      return (code: code, out: utf8.decode(out, allowMalformed: true), err: utf8.decode(err, allowMalformed: true));
    } finally {
      limit.cancel();
      relay.kill();
    }
  }

  // Before the far login shell: the login is done by then, whatever its profile does.
  static MarkedCommand _after(List<String> command) =>
      (marker) => [...command.take(command.length - 1), 'echo $marker; ${command.last}'];

  Disconnected get _notWanted =>
      Disconnected('The connection to $machine was no longer wanted.', reason: DisconnectionReason.noLongerWanted);

  Future<WatchedRelay> _begin(MarkedCommand command, {Future<void>? abandoned, void Function()? giveWay}) async {
    var gone = false;
    unawaited(abandoned?.then<void>((_) => gone = true, onError: (Object _) => gone = true));
    final place = await _places.enter(abandoned: abandoned, giveWay: giveWay);
    if (place == null) throw _notWanted;
    if (gone) {
      place.leave();
      throw _notWanted;
    }
    final marker =
        'porelo-${[for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join()}';
    final line = command(marker);
    final Process process;
    try {
      process = await _start(line.first, line.sublist(1));
    } on Object {
      place.leave();
      rethrow;
    }
    final relay = WatchedRelay(process, marker: marker);
    void left(Object? _) => place.leave();
    unawaited(process.exitCode.then<void>(left, onError: left));
    final limit = Timer(machineWait(budget.login, machine: machine), () {
      final words = relay.said;
      relay.refuse(
        Disconnected(
          '$machine did not finish the login in time${words.isEmpty ? '.' : ': $words'}',
          reason: DisconnectionReason.timedOut,
        ),
      );
    });
    unawaited(
      relay.login
          .then<void>((_) {
            // One that ended before holds its place until its process exited.
            if (relay.reached) place.leave();
          }, onError: (Object _) {})
          .whenComplete(limit.cancel),
    );
    return relay;
  }
}

/// Starts a relay of [command] over [logins] that waits ready, in a place of the host's services that it loses with its
/// process once somebody else needs it.
Future<PlacedRelay> startReadyOver(HostLogins logins, MarkedCommand command, Future<void> abandoned) async {
  final stop = Completer<void>();
  void stopIt([Object? _]) {
    if (!stop.isCompleted) stop.complete();
  }

  unawaited(abandoned.then<void>(stopIt, onError: stopIt));
  WatchedRelay? made;
  final place = logins.services.spare(() {
    stopIt();
    made?.kill();
  });
  if (place == null) throw Disconnected('There is no room for one more connection to ${logins.machine}.');
  final WatchedRelay relay;
  try {
    relay = await logins.relay(command, abandoned: stop.future, giveWay: stopIt);
  } on Object {
    place.leave();
    rethrow;
  }
  made = relay;
  void left(Object? _) => place.leave();
  unawaited(relay.exitCode.then<void>(left, onError: left));
  if (!relay.reached) throw Disconnected(await relay.lastWords);
  return (relay: relay, place: place);
}

/// The ssh relays of one machine's daemon.
///
/// What waits ready belongs to the machine's connection, which is its watches: some wait while one runs, every
/// [Backend] of the machine borrows them for its calls, and they end with the last watch, so on a disconnect, on a
/// replacement and with the window. A call without a watch makes none. A watch, a follow or a stream starts one of its
/// own.
class DaemonLogins {
  /// Takes the machine's logins and its relay's command.
  DaemonLogins(this._logins, this._command);

  final HostLogins _logins;
  final MarkedCommand _command;

  // By the command too, so an entry tried with another way in never borrows those of the machine it is to replace.
  static final _connected = <(CarrierBudget, String), _Connected>{};

  /// Hands out a relay for [use].
  Future<Process> open(RelayUse use, Future<void>? abandoned) async {
    final key = (_logins.budget, _command('').join('\u0000'));
    if (!use.long) {
      if (_connected[key]?.ready.take() case final waited?) {
        // The call holds a place of the daemon's own.
        waited.place?.leave();
        return waited.relay;
      }
    }
    final relay = await _logins.relay(_command, abandoned: abandoned);
    if (use.watch == null || relay.over) return relay;
    final connected = _connected[key] ??= _Connected(ReadyRelays(_logins.budget.ready));
    connected.watches++;
    connected.ready.hold((abandoned) => startReadyOver(_logins, _command, abandoned));
    relay.whenOver(() {
      if (--connected.watches > 0) return;
      connected.ready.letGo();
      _connected.remove(key);
    });
    return relay;
  }
}

class _Connected {
  _Connected(this.ready);

  final ReadyRelays ready;
  int watches = 0;
}
