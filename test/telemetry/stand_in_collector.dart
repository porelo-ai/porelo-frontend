import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_block/trace.dart';

/// A collector over a real socket: it keeps what it is sent and answers as it is told.
class StandInCollector {
  StandInCollector._(this._server, this._answer) {
    _server.listen((request) => unawaited(_take(request).catchError((Object _) {})));
  }

  /// Listens on the loopback address, at [port] or one of the system's choosing.
  static Future<StandInCollector> onLoopback({
    int port = 0,
    FutureOr<void> Function(HttpResponse answer)? answer,
  }) async => StandInCollector._(await HttpServer.bind(InternetAddress.loopbackIPv4, port), answer);

  /// Listens on the unix socket [path].
  static Future<StandInCollector> onSocket(String path, {FutureOr<void> Function(HttpResponse answer)? answer}) async =>
      StandInCollector._(await HttpServer.bind(InternetAddress(path, type: InternetAddressType.unix), 0), answer);

  final HttpServer _server;
  final FutureOr<void> Function(HttpResponse answer)? _answer;

  /// Each request's path with its body.
  final asked = <(String, Map<String, Object?>)>[];

  /// Each request's headers, by lower-case name.
  final headers = <Map<String, String>>[];

  /// The port it listens on.
  int get port => _server.port;

  /// Its address, as the environment names it.
  String get endpoint => 'http://127.0.0.1:$port';

  Future<void> _take(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    final said = <String, String>{};
    request.headers.forEach((name, values) => said[name] = values.join(','));
    headers.add(said);
    asked.add((request.uri.path, jsonDecode(body) as Map<String, Object?>));
    await _answer?.call(request.response);
    await request.response.close();
  }

  /// The names of the spans it was sent, one for each time.
  List<String> get spans => [
    for (final each in found('spans'))
      for (final span in each! as List<Object?>) (span! as Map<String, Object?>)['name']! as String,
  ];

  /// The words of the lines it was sent.
  List<String> get lines => [
    for (final each in found('body')) (each! as Map<String, Object?>)['stringValue']! as String,
  ];

  /// The last totals it was sent, as OTLP writes each measure.
  List<Map<String, Object?>> get measures => switch (found('metrics')) {
    [] => const [],
    final all => (all.last! as List<Object?>).cast<Map<String, Object?>>(),
  };

  /// Every value under [key], however deep.
  List<Object?> found(String key) {
    final values = <Object?>[];
    void walk(Object? node) {
      if (node is Map<String, Object?>) {
        if (node.containsKey(key)) values.add(node[key]);
        node.values.forEach(walk);
      } else if (node is List<Object?>) {
        node.forEach(walk);
      }
    }

    for (final (_, body) in asked) {
      walk(body);
    }
    return values;
  }

  /// Stops listening and closes every connection.
  Future<void> close() => _server.close(force: true);
}

/// A call called [name] that reached [machines], with every key a span may carry.
EndedSpan aCall(String name, {Set<String> machines = const {}, bool failed = true}) => EndedSpan(
  name: name,
  kind: TraceKind.client,
  context: TraceContext.root(),
  parent: '00f067aa0ba902b7',
  link: TraceContext.root(),
  start: DateTime.utc(2030, 1, 1, 12),
  end: DateTime.utc(2030, 1, 1, 12, 0, 0, 20),
  attributes: {
    for (final key in TraceKey.values)
      if (failed || key != TraceKey.errorType) key: key == TraceKey.httpStatus ? 200 : '${key.name}-value',
  },
  machines: machines,
);

/// The root of an action called [name] that reached [machines].
EndedSpan anAction(String name, {Set<String> machines = const {}}) => EndedSpan(
  name: name,
  kind: TraceKind.internal,
  context: TraceContext.root(),
  parent: null,
  link: null,
  start: DateTime.utc(2030, 1, 1, 12),
  end: DateTime.utc(2030, 1, 1, 12, 0, 2),
  attributes: {TraceKey.action: name},
  machines: machines,
);
