import '../host_keys.dart' show cardKeyRefusal;
import '../ssh_words.dart';

/// Whether ssh ended as the server's host key is another than the one the card pins.
bool saysAnotherHostKey(String words) =>
    words.contains('Host key verification failed') || words.contains('REMOTE HOST IDENTIFICATION HAS CHANGED');

/// Why a card's ssh stopped, from its own words, for the person.
String cardStopped(List<String> said, int code) {
  final words = said.join(' ');
  return saysAnotherHostKey(words)
      ? cardKeyRefusal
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
