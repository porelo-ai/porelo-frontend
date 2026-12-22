// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux', 'tool'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `tool/contract.dart`, run as a person runs it, against a daemon that is slow or half there.
///
/// Over an ssh forward a reply can take seconds, and a tool that gave up after a fixed time printed
/// nothing and exited 0 — which reads as a daemon serving an empty contract.
void main() {
  late Directory scratch;
  late String socketPath;
  late HttpServer server;

  setUp(() async {
    scratch = Directory.systemTemp.createTempSync('porelo-contract-test');
    addTearDown(() => scratch.deleteSync(recursive: true));
    socketPath = '${scratch.path}/d.sock';
    server = await HttpServer.bind(InternetAddress(socketPath, type: InternetAddressType.unix), 0);
    addTearDown(() => server.close(force: true));
  });

  /// Answers each call after [after], or only the first [answering] of them.
  void serve({required Duration after, int answering = 2}) {
    var calls = 0;
    server.listen((request) async {
      final asked = '${request.method} ${request.uri.path}';
      await request.drain<void>();
      if (++calls > answering) return;
      await Future<void>.delayed(after);
      final answer = switch (asked) {
        'POST /TaskControl/Info' => {
          'vendor': 'fuin.org',
          'product': 'porelod',
          'version': '9.9',
          'url': 'https://porelo.ai',
          'contracts': [
            {'contract': 'TaskControl', 'version': '1.0'},
          ],
        },
        'GET /openapi' => {
          'openapi': '3.2.0',
          'paths': <String, Object?>{'/TaskCare/List': <String, Object?>{}},
        },
        _ => null,
      };
      request.response
        ..statusCode = answer == null ? 404 : 200
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(answer ?? {'error': 'MethodNotFound', 'parameters': <String, Object?>{}}));
      await request.response.close();
    });
  }

  Future<ProcessResult> contract([List<String> more = const []]) =>
      Process.run('dart', <String>['tool/contract.dart', socketPath, ...more]);

  test('answers that take longer than a moment are still printed', () async {
    serve(after: const Duration(milliseconds: 700));

    final ran = await contract();

    expect(ran.exitCode, 0, reason: '${ran.stderr}');
    expect(ran.stdout, contains('porelod 9.9 (fuin.org)'));
    expect(ran.stdout, contains('contracts: TaskControl 1.0'));
    expect(ran.stdout, contains('/TaskCare/List'));
  });

  test('a daemon that answers only one call fails the run and says so', () async {
    serve(after: Duration.zero, answering: 1);

    final ran = await contract(<String>['1']);

    expect(ran.exitCode, 1);
    expect(ran.stderr, contains('answered 1 of 2 calls within 1 seconds'));
  });
}
