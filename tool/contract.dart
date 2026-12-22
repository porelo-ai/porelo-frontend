// Prints what a running Porelo daemon says it is, and the contract it serves, as its OpenAPI document.
// ignore_for_file: avoid_print - this is a command-line tool; printing is its output.
//
// Usage: dart tool/contract.dart [socket] [seconds to wait for the answers, 30 by default]
//
// Defaults to the local daemon. Pass a forwarded socket to ask a remote one:
//   ssh -L /tmp/porelod-remote.sock:/run/user/1001/porelo/porelod.sock user@host -N
//   dart tool/contract.dart /tmp/porelod-remote.sock
//
// Deliberately dependency-free and unabstracted: it is also the smallest complete example of
// how to speak to the backend.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// What it asks: what the daemon is, and what it serves.
const _calls = [('POST', '/TaskControl/Info'), ('GET', '/openapi')];

Future<void> main(List<String> args) async {
  final path = args.isNotEmpty
      ? args[0]
      : '${Platform.environment['XDG_RUNTIME_DIR'] ?? '/run/user/${_uid()}'}'
            '/porelo/porelod.sock';
  final within = Duration(seconds: args.length > 1 ? int.parse(args[1]) : 30);

  if (!await FileSystemEntity.isLink(path) && !File(path).existsSync()) {
    stderr.writeln('No socket at $path - is porelod running?');
    exitCode = 1;
    return;
  }

  final client = HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = (_, _, _) => Socket.startConnect(InternetAddress(path, type: InternetAddressType.unix), 0);
  var answered = 0;
  Future<void> ask() async {
    for (final (method, target) in _calls) {
      final request = await client.openUrl(method, Uri.parse('http://localhost$target'));
      if (method == 'POST') {
        request.headers.contentType = ContentType.json;
        request.write('{}');
      }
      final response = await request.close();
      final answer = jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
      answered++;
      if (response.statusCode != 200) {
        stderr.writeln('$target: ${response.statusCode} ${answer['error']}  ${jsonEncode(answer['parameters'])}');
        exitCode = 1;
      } else if (target == '/openapi') {
        print(const JsonEncoder.withIndent('  ').convert(answer));
      } else {
        print('${answer['product']} ${answer['version']} (${answer['vendor']})');
        final contracts = [for (final each in answer['contracts'] as List) '${each['contract']} ${each['version']}'];
        print('contracts: ${contracts.join(', ')}');
        print('');
      }
    }
  }

  // Until both answers are in, never a fixed time: over an ssh forward they can take seconds.
  try {
    await ask().timeout(within);
  } on TimeoutException {
    stderr.writeln('$path answered $answered of ${_calls.length} calls within ${within.inSeconds} seconds');
    exitCode = 1;
  } on IOException catch (failed) {
    stderr.writeln('$path answered $answered of ${_calls.length} calls, then: $failed');
    exitCode = 1;
  } on FormatException {
    stderr.writeln('$path answered with something that is no JSON');
    exitCode = 1;
  }
  client.close(force: true);
}

int _uid() => int.tryParse(Process.runSync('id', ['-u']).stdout.toString().trim()) ?? 1000;
