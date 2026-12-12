/// A proxy in front of a running porelo-planner for the live tests: it passes each connection on and counts the
/// requests it carries, by their request line, and the change streams open now.
library;

import 'dart:convert';
import 'dart:io';

/// One request as it passed the proxy.
class PlannerRequest {
  PlannerRequest(this.method, this.path);
  final String method;
  final String path;

  /// When the planner's answer began to come back; null while it has not.
  DateTime? answered;
}

/// Passes each connection on to the planner and counts the requests it carries, by their request line, and the change
/// streams open now.
class CountingProxy {
  CountingProxy._(this._server, this._address);

  static Future<CountingProxy> start(String address) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final proxy = CountingProxy._(server, address);
    server.listen(proxy._pass);
    return proxy;
  }

  final ServerSocket _server;
  final String _address;
  final List<PlannerRequest> requests = [];
  final Map<String, int> _streams = {};
  final List<Socket> _sockets = [];

  /// The change streams open now, by project.
  Map<String, int> get openStreams => {
    for (final entry in _streams.entries)
      if (entry.value > 0) entry.key: entry.value,
  };

  /// How often each project was asked [method] on a path [pattern] matches, its first group the project.
  Map<String, int> asked(String method, RegExp pattern) {
    final counts = <String, int>{};
    for (final request in requests.where((each) => each.method == method)) {
      final project = pattern.firstMatch(request.path.split('?').first)?.group(1);
      if (project != null) counts.update(Uri.decodeComponent(project), (n) => n + 1, ifAbsent: () => 1);
    }
    return counts;
  }

  /// A socket to the proxy, as the screen's source opens one to the planner.
  Future<Socket> open() => Socket.connect(InternetAddress.loopbackIPv4, _server.port);

  Future<Socket> _upstream() {
    if (_address.startsWith('/')) {
      return Socket.connect(InternetAddress(_address, type: InternetAddressType.unix), 0);
    }
    final colon = _address.lastIndexOf(':');
    return Socket.connect(_address.substring(0, colon), int.parse(_address.substring(colon + 1)));
  }

  Future<void> _pass(Socket client) async {
    final Socket upstream;
    try {
      upstream = await _upstream();
    } on SocketException {
      client.destroy();
      return;
    }
    _sockets.addAll([client, upstream]);
    final line = RegExp(r'^(GET|POST|PUT|PATCH|DELETE) (\S+) HTTP/1\.[01]$');
    var pending = '';
    String? streaming;
    // The requests of this connection the planner has not begun to answer yet, oldest first.
    final unanswered = <PlannerRequest>[];
    void ended() {
      if (streaming case final project?) _streams.update(project, (n) => n - 1);
      streaming = null;
    }

    client.listen(
      (bytes) {
        pending += latin1.decode(bytes);
        final lines = pending.split('\r\n');
        pending = lines.removeLast();
        for (final each in lines) {
          final match = line.firstMatch(each);
          if (match == null) continue;
          final request = PlannerRequest(match.group(1)!, match.group(2)!);
          requests.add(request);
          unanswered.add(request);
          final events = RegExp(r'^/projects/([^/?]+)/events$').firstMatch(request.path.split('?').first);
          if (request.method == 'GET' && events != null) {
            ended();
            streaming = Uri.decodeComponent(events.group(1)!);
            _streams.update(streaming!, (n) => n + 1, ifAbsent: () => 1);
          }
        }
        upstream.add(bytes);
      },
      onDone: () {
        ended();
        upstream.destroy();
      },
      onError: (_) {
        ended();
        upstream.destroy();
      },
    );
    upstream.listen(
      (bytes) {
        if (unanswered.isNotEmpty) unanswered.removeAt(0).answered = DateTime.now();
        client.add(bytes);
      },
      onDone: () {
        ended();
        client.destroy();
      },
      onError: (_) {
        ended();
        client.destroy();
      },
    );
  }

  Future<void> close() async {
    for (final socket in _sockets) {
      socket.destroy();
    }
    await _server.close();
  }
}
