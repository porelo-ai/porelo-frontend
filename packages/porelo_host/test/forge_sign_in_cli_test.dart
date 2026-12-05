import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

import '../bin/porelo_host.dart' as cli;

class _Store implements SecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String name) async => values[name];

  @override
  Future<void> write(String name, String value) async => values[name] = value;

  @override
  Future<void> remove(String name) async => values.remove(name);

  @override
  Future<void> close() async {}
}

/// A stand-in forge answering the grant's requests in order.
ForgeCall _forge(List<ForgeAnswer> answers, List<Uri> asked) {
  var next = 0;
  return (method, uri, {form, bearer}) async {
    asked.add(uri);
    return answers[next++];
  };
}

void main() {
  late _Store store;
  late StringBuffer errors;
  late StringBuffer output;
  late List<Uri> asked;
  late List<String> clients;

  setUp(() {
    store = _Store();
    errors = StringBuffer();
    output = StringBuffer();
    asked = <Uri>[];
    clients = <String>[];
  });

  Future<int> signIn(List<String> arguments, List<ForgeAnswer> answers) => cli.runKeyCommand(
    ['sign-in', ...arguments],
    openStore: () => store,
    grantFor: (host, clientId) {
      clients.add(clientId);
      return ForgeGrant(host, clientId, call: _forge(answers, asked), wait: (_) async {});
    },
    output: output,
    errors: errors,
  );

  const code = (
    status: 200,
    body: <String, Object>{
      'device_code': 'device-secret',
      'user_code': 'WXYZ-9876',
      'verification_uri': 'https://git.example.org/login/device',
      'expires_in': 900,
      'interval': 5,
    },
  );

  // Harm: the person is not shown where to confirm, or the token is kept without its account, or a secret is printed.
  test('a confirmed sign-in shows the code, keeps the token with its account and prints no secret', () async {
    final exit = await signIn(
      ['git.example.org', '--client-id', 'Iv1.theirs'],
      [
        code,
        (status: 200, body: {'access_token': 'ghu_token', 'token_type': 'bearer'}),
        (status: 200, body: {'login': 'ada'}),
      ],
    );

    expect(exit, 0, reason: '$errors');
    expect('$errors', contains('https://git.example.org/login/device'));
    expect('$errors', contains('WXYZ-9876'));
    expect('$errors', contains('as ada'));
    expect(clients, ['Iv1.theirs']);
    final kept = KeptForgeToken.decode(store.values['porelo-forge-token:git.example.org']!);
    expect(kept.token, 'ghu_token');
    expect(kept.account, 'ada');
    expect(kept.clientId, 'Iv1.theirs');
    for (final secret in ['ghu_token', 'device-secret']) {
      expect('$errors$output', isNot(contains(secret)));
    }
  });

  // Harm: a denied sign-in leaves a token, or an old one is replaced by nothing.
  test('a denied sign-in keeps nothing and leaves the token kept before', () async {
    store.values['porelo-forge-token:git.example.org'] = 'ghp_before';

    final exit = await signIn(
      ['git.example.org', '--client-id', 'Iv1.theirs'],
      [
        code,
        (status: 200, body: {'error': 'access_denied'}),
      ],
    );

    expect(exit, Exit.refused);
    expect('$errors', contains('denied'));
    expect(store.values['porelo-forge-token:git.example.org'], 'ghp_before');
  });

  // Harm: an instance is signed in to with an app that is not its own, or the refusal names no way on.
  test('an instance without a client id is refused before anything is asked, and the typed token is named', () async {
    final exit = await signIn(['git.example.org'], const []);

    expect(exit, Exit.refused);
    expect(asked, isEmpty);
    expect('$errors', contains('--client-id'));
    expect('$errors', contains('key set git.example.org'));
  });

  // Harm: a sign-in at Scaleway or a malformed host reaches a store entry or the network.
  for (final arguments in [
    ['scaleway'],
    ['github.com', '--client-id'],
    ['https://github.com/x'],
  ]) {
    test('`key sign-in ${arguments.join(' ')}` is a usage error', () async {
      expect(await signIn(arguments, const []), Exit.usage);
      expect(asked, isEmpty);
      expect(store.values, isEmpty);
    });
  }
}
