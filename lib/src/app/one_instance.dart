import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/forward_records.dart';
import 'package:porelo_frontend/src/app/loopback_hold.dart';
import 'package:porelo_frontend/src/app/own_sockets.dart';
import 'package:porelo_frontend/src/app/tunnel.dart' show ConnectToSocket, SocketProbe, connectToSocket, probeSocket;
import 'package:porelo_frontend/src/client/environment.dart';

import '../wire/limit_factors.dart';

/// Keeps one interface in charge of a machine.
///
/// Two of these running is not merely untidy: each watches every configured machine, so every
/// clearance question is raised twice and answered by whichever window somebody happened to see.
/// A second launch therefore **joins** — it asks the one already running to come forward and then
/// leaves — rather than failing or competing.
///
/// A unix socket rather than a lock file, because a lock file cannot be talked to: the second
/// launch has something to say, and "come forward" is the whole of it.
///
/// **On Windows and macOS, a port on the loopback address**, named in a file beside the operations record:
/// `dart:io` has no unix socket on Windows, and macOS lacks the calls that bind and hold a socket by its folder's
/// descriptor. The running interface greets whoever connects, so a port that some other program took over after a crash
/// is told from this interface's own.
class OneInstance {
  OneInstance._(this._loopback, this.socketPath, {this.unsure}) : _unix = null, _held = null;

  OneInstance._held(UnixListener this._unix, this.socketPath, HeldSocket this._held) : _loopback = null, unsure = null;

  // Over the loopback address.
  final LoopbackHold? _loopback;

  // At a unix socket: made without `dart:io`, whose listener removes the name it was bound at on close, whatever is
  // there by then.
  final UnixListener? _unix;

  // The socket file this run listens through at [socketPath], held while it is in charge: only that file is removed.
  final HeldSocket? _held;

  /// Where the running interface listens.
  final String socketPath;

  /// Why it could not be told whether another interface is in charge, where it could not; null otherwise.
  final String? unsure;

  /// Whether this process is the one in charge.
  bool get inCharge => _loopback != null || _unix != null;

  /// Takes charge, or asks whoever already has it to come forward.
  ///
  /// [comeForward] runs when another launch asks for the window. [at] is injectable so this can be
  /// tested without fighting over the real one.
  static Future<OneInstance> take({
    required void Function() comeForward,
    String? at,
    bool? overLoopback,
    @visibleForTesting Duration? patience,
    @visibleForTesting ConnectToSocket connect = connectToSocket,
    @visibleForTesting Future<void> Function(String private)? afterBind,
    @visibleForTesting Future<void> Function(String private)? afterLink,
  }) async {
    if (overLoopback ?? (desk.isWindows || desk.isMac)) {
      final portFile = at ?? desk.join(<String>[desk.state, 'frontend.port']);
      final (:held, :unsure) = await LoopbackHold.take(
        comeForward,
        portFile,
        answersIn: serviceWait(const Duration(seconds: 1)),
        patience: patience ?? machineWait(const Duration(seconds: 10)),
        run: desk.isMac ? desk.run : null,
      );
      return OneInstance._(held, portFile, unsure: unsure);
    }
    final path = at ?? _besideTheRuntime();
    // A socket at the shared name is only ever told apart from somebody else's where nobody else can put one.
    if (!inOwnDirectory(path)) {
      return OneInstance._(null, path, unsure: 'the folder of $path is not yours alone');
    }
    // Bound at a name of its own, then linked to the shared name: `link` takes a name only while it is free, so two
    // launches never both take charge. The private name is short and bound through the folder's descriptor, so any
    // folder whose shared name fits a unix socket's path fits it too.
    final directory = path.substring(0, path.lastIndexOf('/'));
    final private = '$directory/.pf-${_token()}';
    final made = UnixListener.bindIn(directory, private.substring(directory.length + 1));
    final listener = made.listener;
    if (listener == null) {
      return OneInstance._(null, path, unsure: 'a socket could not be made beside $path: ${made.failure}');
    }
    HeldSocket? held;
    var inCharge = false;
    try {
      await afterBind?.call(private);
      // Only a file this very listener is reached through is its own; anything else at the private name stays.
      held = listener.holdOwnFile(private);
      if (held == null) return OneInstance._(null, path, unsure: 'the socket made beside $path could not be held');
      var leftovers = 0;
      while (true) {
        final linked = linkSocketName(private, path);
        if (linked == 0) {
          removeSocketIfStill(private, held);
          await afterLink?.call(private);
          await listener.serve(comeForward);
          inCharge = true;
          return OneInstance._held(listener, path, held);
        }
        if (linked != 17) return OneInstance._(null, path, unsure: 'the name $path could not be taken (errno $linked)');
        // Somebody is there, or a run that died left its socket. Asking settles it: one that answers is in charge.
        switch (await probeSocket(path, connect)) {
          case SocketProbe.answers:
            return OneInstance._(null, path);
          case SocketProbe.unknown:
            return OneInstance._(null, path, unsure: 'whether another window listens at $path could not be told');
          case SocketProbe.nobody:
            // A leftover nobody holds is removed, and only that; anything else at the name stays and is said.
            if (++leftovers > 3 || !await removeLeftover(path, connect: connect)) {
              if (FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.notFound) {
                return OneInstance._(
                  null,
                  path,
                  unsure: 'something that is no leftover of this window is at $path, and it was left alone',
                );
              }
            }
        }
      }
    } finally {
      if (!inCharge) {
        // Never linked, so the private name is its only one, and it goes; anything put there since stays.
        if (held != null) removeSocketIfStill(private, held);
        held?.release();
        await listener.close();
      }
    }
  }

  static String _token() {
    final random = Random.secure();
    return List<String>.generate(8, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  /// Stops listening and removes its socket, so the next launch is not met by a leftover: only while the shared name
  /// is still the socket this run listens through, never one put there since.
  Future<void> release() async {
    if (_unix case final unix?) {
      final held = _held!;
      removeSocketIfStill(socketPath, held);
      held.release();
      await unix.close();
      return;
    }
    await _loopback?.release();
  }

  static String _besideTheRuntime() {
    final runtime =
        setIn('XDG_RUNTIME_DIR') ?? '/run/user/${Process.runSync('id', const <String>['-u']).stdout.toString().trim()}';
    return '$runtime/porelo-frontend.sock';
  }
}
