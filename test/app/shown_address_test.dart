import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/gate.dart';
import 'package:porelo_frontend/src/app/shown_address.dart';
import 'package:porelo_frontend/src/ui/refused_key.dart';

/// Harm in every case: a token in an address reaches the screen, the status line or the window's log.
void main() {
  for (final (address, shown) in <(String, String?)>[
    ('https://forge.example.org/acme/core.git', 'https://forge.example.org/acme/core.git'),
    ('https://user:s3cret@forge.example.org:8443/acme/core.git', 'https://forge.example.org:8443/acme/core.git'),
    ('https://s3cret@forge.example.org/a?token=s3cret#s3cret', 'https://forge.example.org/a'),
    ('https://a:s3@cret@forge.example.org/a', 'https://forge.example.org/a'),
    ('https://forge.example.org?token=s3cret', 'https://forge.example.org'),
    ('ssh://git@[2001:db8::1]:22/a', 'ssh://[2001:db8::1]:22/a'),
    ('git@forge.example.org:acme/core.git', 'forge.example.org:acme/core.git'),
    ('user:s3cret@forge.example.org:acme/core.git?s3cret', 'forge.example.org:acme/core.git'),
    ('file:///srv/core.git', 'file:///srv/core.git'),
    ('/srv/core.git', '/srv/core.git'),
    // None of these reads as one address, so nothing of it is shown.
    ('https://user:s3cret/x@forge.example.org/a', null),
    ('https://s3#cret@forge.example.org/a', null),
    ('https://user%3As3cret%40forge.example.org/a', null),
    ('https://a@b://s3cret@forge.example.org', null),
    ('https://s3 cret@forge.example.org/a', null),
    ('s3cret', null),
    ('', null),
  ]) {
    test('the address "$address" is shown as $shown', () => expect(addressShown(address), shown));
  }

  for (final (text, shown) in <(String, String)>[
    (
      "fatal: unable to access 'https://tok:s3cret@forge.example.org/a.git/': The requested URL returned error: 403",
      "fatal: unable to access 'https://forge.example.org/a.git/': The requested URL returned error: 403",
    ),
    (
      'https://tok:s3cret@one.example.org/a, then (https://s3cret@two.example.org/b?x=s3cret).',
      'https://one.example.org/a, then (https://two.example.org/b).',
    ),
    ("remote: 'git@forge.example.org:acme/core.git' denied", "remote: 'forge.example.org:acme/core.git' denied"),
    ('tok:s3cret@forge.example.org/a is gone', 'forge.example.org/a is gone'),
    ("'https://s3'cret:x@forge.example.org/a' failed", "'https://forge.example.org/a' failed"),
    ('url=https://s3cret@one.example.org,https://s3cret@two.example.org', addressNotShown),
    ('https://user:s3cret/x@forge.example.org/a failed', '$addressNotShown failed'),
    ('node_modules/@types/node and a@example.org stay', 'node_modules/@types/node and a@example.org stay'),
  ]) {
    test('the sentence "$text" is shown without its secrets', () {
      expect(withoutAddressSecrets(text), shown);
      expect(saidShown(text), isNot(contains('s3cret')));
    });
  }

  for (final (command, shown) in <(String, String)>[
    ('git push git@forge.example.org:acme/core.git', 'git push git@forge.example.org:acme/core.git'),
    ('--from=git@forge.example.org:a?x=s3cret', '--from=git@forge.example.org:a'),
    ('ssh://git@forge.example.org:22/a', 'ssh://git@forge.example.org:22/a'),
    ("'ssh://git:s3cret@forge.example.org/a?x=s3cret'", "'ssh://git@forge.example.org/a'"),
    ('git:s3cret@forge.example.org:a', 'git@forge.example.org:a'),
    ('git:s3@cret@forge.example.org:a', 'forge.example.org:a'),
    ('ssh://git:s3@cret@forge.example.org/a', 'ssh://forge.example.org/a'),
    // Over https the user alone may be a token.
    ('https://s3cret@forge.example.org/a', 'https://forge.example.org/a'),
    ('https://tok:s3cret@forge.example.org/a', 'https://forge.example.org/a'),
  ]) {
    test('the command "$command" keeps an ssh user and no secret', () {
      expect(commandWithoutSecrets(command), shown);
    });
  }

  test('the cut is counted after the cleaning, so it never ends inside a secret', () {
    final secret = 's3cret' * 100;
    expect(saidShown('a https://$secret@forge.example.org/x end'), 'a https://forge.example.org/x end');
    expect(saidShown('x' * 400), '${'x' * 300} … cut');
  });

  test('a refused key names its address without its user information, and the machine is asked with the whole', () {
    const refused = PushRefused(outcome: 'NO_CREDENTIAL', address: 'https://tok:s3cret@forge.example.org/a');
    expect(RefusedKey.happened(refused, 'build'), contains('declared for https://forge.example.org/a,'));
    expect(refused.address, contains('s3cret'));
    const later = PushRefused(outcome: 'LATER', message: 'asked https://tok:s3cret@forge.example.org/a\nno');
    expect(RefusedKey.happened(later, 'build'), r'asked https://forge.example.org/a\nno');
  });

  // Harm: a vault entry named after an address shows its token, or a line break in it forges a line.
  test('the key used is named cleaned and on one line, a path with an at sign whole', () {
    String? used(String source, String id) =>
        RefusedKey.usedKey(PushRefused(outcome: 'PUSH_REFUSED', address: '', source: source, id: id));
    for (final source in <String>['FILE', 'VAULT']) {
      expect(used(source, 'https://tok:s3cret@forge.example.org/a'), endsWith(' https://forge.example.org/a.'));
      expect(used(source, 'a\nb'), endsWith(r' a\nb.'));
    }
    expect(used('FILE', '/home/alice@work/.ssh/id_rsa'), contains('the file /home/alice@work/.ssh/id_rsa'));
  });

  testWidgets('what the forge answered to a tried key is drawn cleaned', (tester) async {
    const key = SshKey(path: '/home/alice/.ssh/id_rsa', type: 'ssh-rsa', privateHalf: true, usable: true);
    final gate = Gate()
      ..keyRefused = (refused: const PushRefused(outcome: 'PUSH_REFUSED', address: ''), branch: 'fix')
      ..keys = const <SshKey>[key]
      ..tried = <String, TriedPush>{
        Gate.keyId(key): const TriedPush(accepted: false, message: 'https://tok:s3cret@forge.example.org/a said\nno'),
      };
    addTearDown(gate.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RefusedKey(
              gate: gate,
              machine: 'build',
              onRefresh: () {},
              onTry: (_) {},
              onKeep: (_) {},
              onTerminal: null,
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('s3cret'), findsNothing);
    expect(find.text(r'https://forge.example.org/a said\nno'), findsOneWidget);
  });
}
