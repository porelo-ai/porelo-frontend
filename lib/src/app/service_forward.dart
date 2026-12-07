import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh, HostFilesRefused;

import 'forward_records.dart' show HeldSocket, removeSocketIfStill;
import 'login_forward.dart' show StartLoginForward, cardMaster, startLoginForward;
import 'machines.dart';
import 'own_sockets.dart' show madeBy, removeLeftover;
import '../wire/limit_factors.dart';

/// Runs one command to its end within [limit], ending it and throwing a [TimeoutException] past it. Injectable, so a
/// test answers in place of the machine.
typedef RunToTheEnd = Future<ProcessResult> Function(List<String> command, Duration limit);

/// What asks the machine whether the service's socket is there: the command as it is, without a shell here.
@visibleForTesting
RunToTheEnd askTheMachine = _runToTheEnd;

Future<ProcessResult> _runToTheEnd(List<String> command, Duration limit) async {
  final started = await Process.start(command.first, command.skip(1).toList());
  final out = started.stdout.transform(utf8.decoder).join();
  final err = started.stderr.transform(utf8.decoder).join();
  final int code;
  try {
    code = await started.exitCode.timeout(limit);
  } on TimeoutException {
    started.kill(ProcessSignal.sigkill);
    rethrow;
  }
  return ProcessResult(started.pid, code, await out, await err);
}

/// The far socket of [service] in the runtime directory of the account with [uid]: `/run/user/<uid>/<socket>`.
String farServiceSocket(int uid, BlockService service) => '/run/user/$uid/${service.socket}';

/// Where the card's master listens here for the service at [far] on [machine]: beside the machine's own socket, in the
/// account's runtime directory.
String serviceForwardSocket(Machine machine, String far) =>
    '${machine.socketPath.substring(0, machine.socketPath.lastIndexOf('/'))}/'
    's-${sha256.convert(utf8.encode('${machine.name}\n$far')).toString().substring(0, 16)}';

/// The forwards of block services the card masters of this window hold, by their socket here.
final Map<String, _Forward> _forwards = {};

/// The work under way on each socket here: a connect, a raise and a cancel of one forward take their turns, so none
/// sees another half done.
final Map<String, Future<void>> _turns = {};

Future<T> _inTurn<T>(String local, Future<T> Function() work) {
  final before = _turns[local] ?? Future<void>.value();
  final mine = before.then((_) => work());
  final ended = mine.then<void>((_) {}, onError: (Object _) {});
  _turns[local] = ended;
  unawaited(
    ended.then((_) {
      if (identical(_turns[local], ended)) _turns.remove(local);
    }),
  );
  return mine;
}

/// Holds a way from this computer to [service] on [machine], a machine of a host card: one more forward on the card's
/// master, `-L` from a socket in the account's runtime directory here to the service's socket in the runtime directory
/// of the account with [uid] there, shared by every connection to that service and let go with the last. The socket
/// here must be the one that master made; each [BlockConnection.open] connects through the file held, never through a
/// name somebody else could put a socket at. [dropped] ends once the machine's connection is let go, and with it this
/// connection's `done`.
///
/// Refused as not offered where [machine] has no host card; as [BlockConnectFailure.wrongUse] where [service] leaves the
/// runtime directory or cannot be named to ssh; as [BlockConnectFailure.unreachable] where the window holds no master
/// for the card, cannot read [uid], cannot ask the machine or the machine was let go meanwhile; as
/// [BlockConnectFailure.absent] where no socket is at the far path and [BlockConnectFailure.refused] where it takes no
/// connection; and as [BlockConnectFailure.notProven] where the socket here was not seen made by the master.
Future<BlockConnection> forwardService(
  Machine machine,
  BlockService service, {
  required int? uid,
  required Future<void> dropped,
  @visibleForTesting StartLoginForward? start,
}) async {
  if (BlockService.check(service) case final wrong?) throw wrong;
  var letGo = false;
  unawaited(dropped.then((_) => letGo = true));
  final card = machine.hostCard;
  if (card == null) {
    throw const BlockRefusal(
      'NotOffered',
      'This window reaches a service only on this computer and on a machine of a host card.',
      notOffered: true,
    );
  }
  final master = cardMaster(card.controlSocket(machine.sshConfig));
  if (master == null) throw _unreachable('${machine.name} is not connected in this window.');
  if (uid == null) throw _unreachable('The account this window logs in as on ${machine.name} could not be read.');
  final far = farServiceSocket(uid, service);
  // ssh reads the first colon as the end of the path here, and a blank as the end of the argument there.
  if (far.contains(':') || far.contains(RegExp(r'\s'))) {
    throw BlockConnectRefused(
      BlockConnectFailure.wrongUse,
      'wrongUse',
      "The service's socket '${service.socket}' holds a colon or a blank, which ssh cannot forward to.",
    );
  }
  final local = serviceForwardSocket(machine, far);
  try {
    HostCardSsh.checkLocalSocket(local);
  } on HostFilesRefused catch (refused) {
    throw _unreachable('The way to ${service.socket} on ${machine.name} cannot be made here: ${refused.message}');
  }
  await _askWhetherThere(machine, far, service);
  final connection = await _inTurn(local, () async {
    // The machine may have been let go, or its master replaced, while it was asked.
    if (letGo || cardMaster(card.controlSocket(machine.sshConfig)) != master) {
      throw _unreachable('${machine.name} was let go while its service was asked for.');
    }
    var forward = _forwards[local];
    if (forward != null && (forward.master != master || forward.ended)) {
      await forward.endNow();
      forward = null;
    }
    forward ??= _forwards[local] = await _Forward.raise(machine, master, local, far, start ?? startLoginForward);
    if (letGo) {
      if (forward.users.isEmpty) await forward.endNow();
      throw _unreachable('${machine.name} was let go while its service was asked for.');
    }
    final made = ServiceConnection._(machine.name, service, forward);
    forward.users.add(made);
    return made;
  });
  unawaited(dropped.then((_) => connection.close()));
  return connection;
}

/// Asks [machine] whether a socket is at [far] and whether it takes a connection, through the card's ssh: an ssh
/// forward cannot tell an absent service or one that refuses from one that answers, since it accepts the connection
/// either way and then closes it. The machine's `sh` asks, whatever the account's login shell; where the machine has no
/// python3 to connect with, a socket that is there counts as answering.
Future<void> _askWhetherThere(Machine machine, String far, BlockService service) async {
  final ProcessResult asked;
  try {
    asked = await askTheMachine([
      openSsh('ssh'),
      ...machine.loginSshOptions,
      '-o',
      'BatchMode=yes',
      '--',
      machine.host,
      '$_whetherThere ${_quoted(far)}',
    ], machineWait(const Duration(seconds: 10), machine: machine.name));
  } on ProcessException {
    throw _unreachable('ssh is not available on this computer.');
  } on TimeoutException {
    throw _unreachable('${machine.name} did not answer in time.');
  }
  if (asked.exitCode == 0) return;
  // The check answers 1 where no socket is there and 3 where it refused the connection; ssh answers 255 for its own
  // failure.
  if (asked.exitCode == 1) {
    throw BlockConnectRefused(
      BlockConnectFailure.absent,
      'absent',
      'No service listens at ${service.socket} on ${machine.name}.',
    );
  }
  if (asked.exitCode == 3) {
    throw BlockConnectRefused(
      BlockConnectFailure.refused,
      'refused',
      'The service at ${service.socket} on ${machine.name} is there but does not take a connection.',
    );
  }
  final said = '${asked.stderr}'.trim();
  throw _unreachable('${machine.name} could not be asked for ${service.socket}${said.isEmpty ? '.' : ': $said'}');
}

/// The check of a far socket, run by `sh` with the socket as its one argument: 1 where it is not there, 3 where it
/// refuses a connection, 0 otherwise.
const _whetherThere =
    "sh -c 'test -S \"\$1\" || exit 1; command -v python3 >/dev/null 2>&1 || exit 0; "
    'python3 -c "import socket,sys;socket.socket(socket.AF_UNIX).connect(sys.argv[1])" '
    '"\$1" 2>/dev/null || exit 3\' sh';

/// [value] as one word for a POSIX shell, whatever it holds.
String _quoted(String value) => "'${value.replaceAll("'", r"'\''")}'";

BlockConnectRefused _unreachable(String words) =>
    BlockConnectRefused(BlockConnectFailure.unreachable, 'unreachable', words);

/// One forward of a service on a card's master, shared by every connection of this window to that service.
class _Forward {
  _Forward._(this.machine, this.master, this.local, this.far, this.held, this._start);

  /// Asks the card's [master] to forward [local] here to [far] on [machine], and proves that the master made [local].
  static Future<_Forward> raise(Machine machine, int master, String local, String far, StartLoginForward start) async {
    // One a run of this window left behind is taken away only where nobody holds it.
    if (FileSystemEntity.typeSync(local, followLinks: false) != FileSystemEntityType.notFound &&
        !await removeLeftover(local)) {
      throw _unreachable('Something is at $local, and it was left alone.');
    }
    final code = await _tell(machine, start, 'forward', local, far);
    if (code != 0) throw _unreachable('The master of ${machine.name} did not add the way to $far (exit code $code).');
    for (var tries = 0; tries < machineTries(50, machine: machine.name); tries++) {
      if (FileSystemEntity.typeSync(local, followLinks: false) == FileSystemEntityType.unixDomainSock) {
        if (madeBy(master, local) case final made?) return _Forward._(machine, master, local, far, made, start);
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await _tell(machine, start, 'cancel', local, far);
    throw BlockConnectRefused(
      BlockConnectFailure.notProven,
      'notProven',
      'The way to $far on ${machine.name} was not seen made by its connection.',
    );
  }

  final Machine machine;
  final int master;
  final String local;
  final String far;
  final HeldSocket held;
  final StartLoginForward _start;
  final users = <ServiceConnection>{};
  bool ended = false;

  /// Lets go of the forward and ends every connection over it, within the turn of its socket: the master cancels it,
  /// and the socket here goes where it is still the one the master made.
  Future<void> endNow() async {
    if (ended) return;
    ended = true;
    if (identical(_forwards[local], this)) _forwards.remove(local);
    for (final user in users.toList()) {
      user._end();
    }
    users.clear();
    await _tell(machine, _start, 'cancel', local, far);
    removeSocketIfStill(local, held);
    held.release();
  }

  /// A connection over it was closed: the last one lets go of the forward, in its turn.
  void leave(ServiceConnection user) {
    users.remove(user);
    if (users.isEmpty && !ended) unawaited(_inTurn(local, () async => users.isEmpty ? endNow() : null));
  }

  static Future<int> _tell(Machine machine, StartLoginForward start, String operation, String local, String far) async {
    try {
      final told = await start([
        openSsh('ssh'),
        ...machine.loginSshOptions,
        '-o',
        'StreamLocalBindUnlink=no',
        '-O',
        operation,
        '-L',
        '$local:$far',
        machine.host,
      ]);
      unawaited(told.stdout.drain<void>());
      unawaited(told.stderr.drain<void>());
      return await told.exitCode.timeout(
        machineWait(const Duration(seconds: 10), machine: machine.name),
        onTimeout: () {
          told.kill();
          return -1;
        },
      );
    } on ProcessException {
      return -1;
    }
  }
}

/// A block's connection to a service of a card's machine, over the forward its master holds.
class ServiceConnection implements BlockConnection {
  ServiceConnection._(this.machine, this.service, this._forward);

  @override
  final String machine;

  @override
  final BlockService service;

  final _Forward _forward;
  final _done = Completer<void>();

  @override
  Future<void> get done => _done.future;

  @override
  Future<Socket> open() async {
    final through = _done.isCompleted ? null : _forward.held.through;
    if (through == null) {
      throw BlockConnectRefused(
        BlockConnectFailure.unreachable,
        'unreachable',
        'The way to ${service.socket} on $machine was let go.',
      );
    }
    try {
      return await Socket.connect(InternetAddress(through, type: InternetAddressType.unix), 0);
    } on SocketException catch (failed) {
      throw BlockConnectRefused(
        BlockConnectFailure.refused,
        'refused',
        'The way to ${service.socket} on $machine did not open: ${failed.osError?.message ?? failed.message}',
      );
    }
  }

  @override
  void close() {
    if (_done.isCompleted) return;
    _end();
    _forward.leave(this);
  }

  void _end() {
    if (!_done.isCompleted) _done.complete();
  }
}
