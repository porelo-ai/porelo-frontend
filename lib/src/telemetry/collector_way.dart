import 'dart:async';
import 'dart:io';

import '../wire/limit_factors.dart';

/// Asks one collector, over a new connection each time. It never throws: what fails, or takes too long, is a no.
class CollectorWay {
  /// Takes how a connection is opened, the address requests name, and the machine whose limits hold; null for this
  /// computer.
  CollectorWay({required this.open, required this.endpoint, this.machine});

  /// Opens a connection.
  final Future<Socket> Function() open;

  /// What `/v1/...` is put under.
  final Uri endpoint;

  /// The machine whose limits hold.
  final String? machine;

  final _going = <_Attempt>{};
  bool _closed = false;

  /// Whether a connection opens and stays open for a moment without data being sent: a way through ssh takes every
  /// connection, and closes it once the far side turns out to have no collector.
  Future<bool> stands() => _attempt((attempt) async {
    final socket = await attempt.connect(open);
    final ended = Completer<bool>();
    void end() {
      if (!ended.isCompleted) ended.complete(false);
    }

    socket.listen((_) {}, onError: (Object _) => end(), onDone: end);
    return ended.future.timeout(serviceWait(const Duration(seconds: 1), machine: machine), onTimeout: () => true);
  });

  /// Sends [body] to [path], such as `/v1/traces`, and answers whether it was taken.
  Future<bool> post(String path, List<int> body) => _attempt((attempt) async {
    final socket = await attempt.connect(open);
    // Never a client a test or a program put in its place, and never the environment's proxy.
    final client = HttpOverrides.runWithHttpOverrides<HttpClient>(HttpClient.new, _NoOverrides())
      ..findProxy = ((_) => 'DIRECT')
      ..userAgent = null
      ..connectionFactory = (_, _, _) async => ConnectionTask.fromSocket(Future<Socket>.value(socket), socket.destroy);
    attempt.client = client;
    final request = await client.postUrl(endpoint.replace(path: '${endpoint.path}$path'));
    request
      ..followRedirects = false
      ..persistentConnection = false
      ..contentLength = body.length
      ..headers.contentType = ContentType('application', 'json')
      ..add(body);
    final response = await request.close();
    // The status says it all: the rest goes with the connection, so an answer without an end neither fills the memory
    // nor makes a batch that was taken count as failed.
    return response.statusCode ~/ 100 == 2;
  });

  Future<bool> _attempt(Future<bool> Function(_Attempt attempt) ask) async {
    if (_closed) return false;
    final attempt = _Attempt();
    _going.add(attempt);
    try {
      return await Future.any([ask(attempt), attempt.ended.future])
          .timeout(serviceWait(const Duration(seconds: 10), machine: machine));
    } on Object {
      return false;
    } finally {
      attempt.end();
      _going.remove(attempt);
    }
  }

  /// Closes every connection at once; nothing is asked any more.
  void close() {
    _closed = true;
    for (final attempt in _going) {
      attempt.end();
    }
  }
}

/// One question and the connection it is asked over.
class _Attempt {
  final ended = Completer<bool>();
  Socket? _socket;
  HttpClient? client;

  Future<Socket> connect(Future<Socket> Function() open) async {
    final socket = await open();
    socket.done.ignore();
    // It came after nobody waited any longer.
    if (ended.isCompleted) {
      socket.destroy();
      throw const SocketException.closed();
    }
    return _socket = socket;
  }

  void end() {
    if (!ended.isCompleted) ended.complete(false);
    client?.close(force: true);
    _socket?.destroy();
  }
}

class _NoOverrides extends HttpOverrides {}
