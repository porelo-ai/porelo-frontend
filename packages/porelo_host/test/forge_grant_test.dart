import 'dart:async';
import 'dart:io';

import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

/// A stand-in forge: answers each request from [answers] in order and records what was asked.
class _Forge {
  _Forge(this.answers);

  final List<ForgeAnswer Function(String method, Uri uri, Map<String, String>? form, String? bearer)> answers;
  final asked = <({String method, Uri uri, Map<String, String>? form, String? bearer})>[];

  Future<ForgeAnswer> call(String method, Uri uri, {Map<String, String>? form, String? bearer}) async {
    asked.add((method: method, uri: uri, form: form, bearer: bearer));
    if (asked.length > answers.length) throw StateError('asked more than the stand-in answers: $uri');
    return answers[asked.length - 1](method, uri, form, bearer);
  }
}

ForgeAnswer Function(String, Uri, Map<String, String>?, String?) _json(Object body, {int status = 200}) =>
    (_, _, _, _) => (status: status, body: body);

const _code = <String, Object>{
  'device_code': 'device-secret',
  'user_code': 'ABCD-1234',
  'verification_uri': 'https://github.com/login/device',
  'expires_in': 900,
  'interval': 5,
};

void main() {
  late DateTime now;
  late List<Duration> waited;

  setUp(() {
    now = DateTime.utc(2026, 12, 5, 6);
    waited = <Duration>[];
  });

  ForgeGrant grant(_Forge forge, {String host = 'github.com'}) => ForgeGrant(
    host,
    'Iv1.client',
    call: forge.call,
    wait: (pause) async {
      waited.add(pause);
      now = now.add(pause);
    },
    now: () => now,
  );

  // Harm: the person types a token where the forge would have signed them in, or the token is kept as somebody
  // else's account.
  test('a code is shown, and once confirmed the token is answered with its account', () async {
    final forge = _Forge([
      _json(_code),
      _json({'error': 'authorization_pending'}),
      _json({'access_token': 'ghu_token', 'token_type': 'bearer'}),
      _json({'login': 'ada'}),
    ]);
    DeviceCode? shown;

    final kept = await grant(forge).signIn((code) => shown = code);

    expect(shown, (verificationUri: 'https://github.com/login/device', userCode: 'ABCD-1234'));
    expect(kept.token, 'ghu_token');
    expect(kept.account, 'ada');
    expect(kept.clientId, 'Iv1.client');
    expect(forge.asked.first.uri, Uri.https('github.com', '/login/device/code'));
    expect(forge.asked[2].form, containsPair('grant_type', 'urn:ietf:params:oauth:grant-type:device_code'));
    expect(forge.asked.last.uri, Uri.https('api.github.com', '/user'));
    expect(forge.asked.last.bearer, 'ghu_token');
  });

  // Harm: a forge that asks to slow down is asked at the same pace and stops the sign-in.
  test('slow_down widens the interval the forge names', () async {
    final forge = _Forge([
      _json(_code),
      _json({'error': 'slow_down', 'interval': 10}),
      _json({'access_token': 'ghu_token'}),
      _json({'login': 'ada'}),
    ]);

    await grant(forge).signIn((_) {});

    expect(waited, [const Duration(seconds: 5), const Duration(seconds: 10)]);
  });

  // Harm: a denied or expired sign-in is taken for one that worked, or its words name no reason.
  for (final (error, words) in [('access_denied', 'denied'), ('expired_token', 'expired')]) {
    test('$error ends the sign-in with words and answers no token', () async {
      final forge = _Forge([
        _json(_code),
        _json({'error': error}),
      ]);

      await expectLater(
        grant(forge).signIn((_) {}),
        throwsA(isA<ForgeGrantEnded>().having((e) => e.message, 'message', contains(words))),
      );
    });
  }

  // Harm: a forge that never says the code expired is polled for ever.
  test('the code ends at its own expiry even where the forge never says so', () async {
    final forge = _Forge([
      _json({..._code, 'expires_in': 9, 'interval': 5}),
      _json({'error': 'authorization_pending'}),
    ]);

    await expectLater(
      grant(forge).signIn((_) {}),
      throwsA(isA<ForgeGrantEnded>().having((e) => e.message, 'message', contains('expired'))),
    );
  });

  // Harm: a token granted to an account the forge does not name is kept as nobody's, or a secret is said.
  test('a grant whose account the forge does not name answers nothing, and no secret is in the words', () async {
    final forge = _Forge([
      _json(_code),
      _json({'access_token': 'ghu_token'}),
      _json({'message': 'Bad credentials'}, status: 401),
    ]);

    final ended = await grant(forge).signIn((_) {}).then<Object>((_) => 'kept', onError: (Object e) => e);

    expect(ended, isA<ForgeGrantEnded>());
    for (final secret in ['ghu_token', 'device-secret']) {
      expect('$ended', isNot(contains(secret)));
    }
  });

  // Harm: a forge without a device grant is said as a broken forge, and the typed token is not offered.
  test('a forge with no sign-in by code says to enter a token', () async {
    final forge = _Forge([_json('<html>', status: 404)]);

    await expectLater(
      grant(forge, host: 'git.example.org').signIn((_) {}),
      throwsA(isA<ForgeGrantEnded>().having((e) => e.message, 'message', contains('enter a token'))),
    );
  });

  // Harm: a forge not reached, or one that does not answer in time, ends the command with a stack trace, or is taken
  // for a refusal.
  for (final (label, failure) in [
    ('not reached', const SocketException('down')),
    ('not answering in time', TimeoutException('stalled')),
  ]) {
    test('a forge $label is said as not reached', () async {
      final forge = _Forge([(_, _, _, _) => throw failure]);

      await expectLater(
        grant(forge).signIn((_) {}),
        throwsA(isA<ForgeGrantEnded>().having((e) => e.unreachable, 'unreachable', isTrue)),
      );
    });
  }

  // Harm: a token that expires is kept and handed on, and every copy stops eight hours later with nothing to renew it.
  test('a grant of a token that expires keeps nothing and says how the app is set', () async {
    final forge = _Forge([
      _json(_code),
      _json({'access_token': 'ghu_token', 'expires_in': 28800, 'refresh_token': 'ghr_refresh'}),
    ]);

    final ended = await grant(forge).signIn((_) {}).then<Object>((_) => 'kept', onError: (Object e) => e);

    expect(ended, isA<ForgeGrantEnded>());
    expect('$ended', contains('Expire user authorization tokens'));
    expect('$ended', isNot(contains('ghr_refresh')));
    expect(forge.asked, hasLength(2), reason: 'no account is asked with a token that is not kept');
  });

  group('the kept value', () {
    // Harm: a token typed before this form is no longer read, or one that starts with a brace is mangled.
    test('a bare token is read as a token, also one that starts with a brace', () {
      expect(KeptForgeToken.decode('ghp_typed\n').token, 'ghp_typed');
      expect(KeptForgeToken.decode('{not json').token, '{not json');
      expect(KeptForgeToken.decode('{"token":"x"}').token, '{"token":"x"}');
    });

    // Harm: a signed-in token loses its account or its app when it is kept and read again.
    test('everything kept is read back', () {
      const kept = KeptForgeToken('ghu', account: 'ada', clientId: 'Iv1.client');

      final read = KeptForgeToken.decode(kept.encode());

      expect((read.token, read.account, read.clientId), ('ghu', 'ada', 'Iv1.client'));
    });
  });

  // Harm: a sign-in at github.com goes to no app, or another instance silently takes Porelo's app.
  test('github.com takes the entered client id or Porelo\'s app, another instance only the entered one', () {
    expect(signInClientId('git.example.org'), isNull);
    expect(signInClientId('git.example.org', entered: ' Iv1.theirs '), 'Iv1.theirs');
    expect(signInClientId('github.com', entered: 'Iv1.mine'), 'Iv1.mine');
    expect(signInClientId('github.com'), poreloGitHubAppClientId.isEmpty ? isNull : poreloGitHubAppClientId);
  });
}
