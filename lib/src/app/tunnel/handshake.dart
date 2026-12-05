import 'dart:convert';
import 'dart:io' show File, FileSystemException;

import 'package:porelo_frontend/client.dart' show PoreloClient;

import '../host_keys.dart' show hostKeyPinRefusal;
import '../ssh_words.dart';

/// The first NUL-ended frame on [stdout], decoded; a frame past 64 KiB, or output that ends first, throws.
Future<Object?> firstFrame(Stream<List<int>> stdout) async {
  final bytes = <int>[];
  await for (final chunk in stdout) {
    final end = chunk.indexOf(0);
    bytes.addAll(end < 0 ? chunk : chunk.take(end));
    if (bytes.length > 64 * 1024) throw const FormatException('The answer passed 64 KiB without ending.');
    if (end >= 0) return jsonDecode(utf8.decode(bytes));
  }
  throw const FormatException('The relay ended before an answer.');
}

/// Whether [frame] is a complete, final GetInfo answer of a daemon serving an interface this window speaks: no
/// error, not one of several, and every field GetInfo promises.
bool isPoreloInfo(Object? frame) {
  if (frame is! Map<String, dynamic> || frame.containsKey('error')) return false;
  if (frame['continues'] != null && frame['continues'] != false) return false;
  final info = frame['parameters'];
  if (info is! Map<String, dynamic>) return false;
  if (info['product'] is! String || info['version'] is! String || info['vendor'] is! String) return false;
  final interfaces = info['interfaces'];
  return interfaces is List &&
      interfaces.every((each) => each is String) &&
      interfaces.any(PoreloClient.supported.contains);
}

/// Why a card's ssh stopped, from its own words, for the person.
String cardStopped(List<String> said, int code) {
  final words = said.join(' ');
  return words.contains('Host key verification failed') || words.contains('REMOTE HOST IDENTIFICATION HAS CHANGED')
      ? hostKeyPinRefusal
      : words.contains('Permission denied')
      ? 'The machine refused this account or its selected key. A machine makes your account only after it has read '
            'the organization, up to five minutes after your project is on it, and a machine still waiting for a '
            'token has made none yet.'
      : words.contains('forwarding failed') || words.contains('Address already in use')
      ? 'The machine connection could not use its required local port or socket.'
      : switch (sshLastWords(said)) {
          final reason? => 'The SSH connection stopped: $reason',
          null => 'The SSH connection stopped (exit $code).',
        };
}

/// Whether the card configuration at [config] names [login] as its `User`.
bool namesLogin(String config, String login) {
  try {
    return File(config).readAsLinesSync().any((line) => line.trim() == 'User $login');
  } on FileSystemException {
    return false;
  }
}
