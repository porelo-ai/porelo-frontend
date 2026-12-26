import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../wire/limit_factors.dart';

/// The length of [path] in bytes, as a unix socket address counts it.
int socketPathBytes(String path) => utf8.encode(path).length;

/// Where a managed forward has got to.
enum TunnelState {
  /// Nothing has been asked of it yet.
  idle,

  /// `ssh` has been started and the socket is not there yet.
  raising,

  /// The owned transport answers, independently of the remote daemon's readiness.
  up,

  /// It could not be raised, or it went away and could not be raised again. `Tunnel.problem`
  /// carries what the transport said.
  down,

  /// The local key is absent from the agent, or Core explicitly needs it unlocked.
  waitingForKey,
}

/// What a connection to a unix socket found.
enum SocketProbe {
  /// Something accepted it.
  answers,

  /// Nothing listens there: the connection was refused, or there is no such path.
  nobody,

  /// It could not be told: no answer in time, or a failure that proves nothing about the endpoint (such as too many
  /// open files here). Counted as answering, so the endpoint is never removed on it.
  unknown,
}

/// Starts a connection to the unix socket at [path]. Injectable, so a test can make a probe fail or hang.
typedef ConnectToSocket = Future<ConnectionTask<Socket>> Function(String path);

/// Starts a real connection.
Future<ConnectionTask<Socket>> connectToSocket(String path) =>
    Socket.startConnect(InternetAddress(path, type: InternetAddressType.unix), 0);

/// Connects to [path] within [within], and cancels a connection that did not finish in time, so no probe is left
/// pending.
Future<SocketProbe> probeSocket(String path, ConnectToSocket connect, {Duration? within}) async {
  within ??= machineWait(const Duration(seconds: 1));
  ConnectionTask<Socket>? task;
  Future<ConnectionTask<Socket>>? pending;
  try {
    final waited = Stopwatch()..start();
    pending = connect(path);
    task = await pending.timeout(within);
    final left = within - waited.elapsed;
    (await task.socket.timeout(left > Duration.zero ? left : Duration.zero)).destroy();
    return SocketProbe.answers;
  } on TimeoutException {
    if (task != null) {
      task.cancel();
    } else {
      // A connection that starts after the probe gave up is cancelled once it does, never left pending.
      // Its socket fails once it is cancelled, and nothing else waits for it.
      pending?.then((late) {
        late.socket.ignore();
        late.cancel();
      }, onError: (Object _) {}).ignore();
    }
    return SocketProbe.unknown;
  } on SocketException catch (failure) {
    return _nobodyThere(failure.osError?.errorCode) ? SocketProbe.nobody : SocketProbe.unknown;
  } on OSError catch (failure) {
    return _nobodyThere(failure.errorCode) ? SocketProbe.nobody : SocketProbe.unknown;
  }
}

// ECONNREFUSED and ENOENT on Linux and macOS, WSAECONNREFUSED on Windows: the only answers that prove nothing listens
// there.
bool _nobodyThere(int? errno) => errno == (Platform.isMacOS ? 61 : 111) || errno == 2 || errno == 10061;
