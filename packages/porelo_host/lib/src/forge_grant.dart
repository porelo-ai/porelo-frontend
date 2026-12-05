import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'limit_factors.dart';
import 'secret_store.dart';

/// The public client id of Porelo's GitHub App for github.com, "Porelo Sign-In": its device grant gives tokens that do
/// not expire. A client id is no secret.
const poreloGitHubAppClientId = 'Iv23likeZdwz8w0pG8kw';

/// A forge token as this computer keeps it in its system secret store, under `porelo-forge-token:<host>`: the token,
/// and where the forge's sign-in granted it, the account and the app's client id. Kept as one JSON object; a value
/// that is not one is a token typed before, with nothing else known.
class KeptForgeToken {
  /// Constructor taking what is known.
  const KeptForgeToken(this.token, {this.account, this.clientId});

  /// The token the forge's API and git take.
  final String token;

  /// The login the forge named for the token.
  final String? account;

  /// The client id of the app the token was granted to.
  final String? clientId;

  /// The value kept in the store.
  String encode() => jsonEncode(<String, Object>{'v': 1, 'token': token, 'account': ?account, 'clientId': ?clientId});

  /// [value] as kept: an object of this form, or else the whole value as a bare token.
  static KeptForgeToken decode(String value) {
    final trimmed = value.trim();
    if (trimmed.startsWith('{')) {
      try {
        final map = jsonDecode(trimmed);
        if (map is Map<String, dynamic> && map['v'] == 1 && map['token'] is String && map['token'] != '') {
          String? text(String key) => map[key] is String && map[key] != '' ? map[key] as String : null;
          return KeptForgeToken(map['token'] as String, account: text('account'), clientId: text('clientId'));
        }
      } on FormatException {
        // Not this form: a token that happens to start with a brace is a token.
      }
    }
    return KeptForgeToken(trimmed);
  }
}

/// One answer of a forge: its HTTP status and its decoded JSON body, or null where there was none.
typedef ForgeAnswer = ({int status, Object? body});

/// Sends one request to a forge: [form] form-encoded where given, [bearer] as the authorization where given.
typedef ForgeCall = Future<ForgeAnswer> Function(String method, Uri uri, {Map<String, String>? form, String? bearer});

/// A forge's sign-in ended without a token, or an account was refused; [message] says why in words,
/// with the forge's own error where it gave one, and never a token or a code that grants one.
class ForgeGrantEnded implements Exception {
  /// Constructor taking the words and whether the forge was not reached at all.
  const ForgeGrantEnded(this.message, {this.unreachable = false});

  /// Why, in words.
  final String message;

  /// Whether the forge was not reached, so trying again later may do.
  final bool unreachable;

  @override
  String toString() => message;
}

/// What the person is shown to confirm a sign-in: the address and the code to enter there.
typedef DeviceCode = ({String verificationUri, String userCode});

/// The device grant (RFC 8628) of a GitHub or GitHub Enterprise instance at [host], for the app [clientId].
class ForgeGrant {
  /// Constructor taking the instance, the app's client id and how requests go out.
  ForgeGrant(
    this.host,
    this.clientId, {
    ForgeCall? call,
    Future<void> Function(Duration)? wait,
    DateTime Function()? now,
  }) : _call = call ?? forgeOverHttps(),
       _wait = wait ?? Future<void>.delayed,
       _now = now ?? (() => DateTime.now().toUtc());

  /// The instance's host, such as `github.com`.
  final String host;

  /// The app's public client id.
  final String clientId;

  final ForgeCall _call;
  final Future<void> Function(Duration) _wait;
  final DateTime Function() _now;

  Uri get _deviceCode => Uri.https(host, '/login/device/code');
  Uri get _tokens => Uri.https(host, '/login/oauth/access_token');

  /// The instance's REST API: `api.github.com` for github.com, `/api/v3` on the instance otherwise.
  Uri get api => host == 'github.com' ? Uri.https('api.github.com', '/') : Uri.https(host, '/api/v3/');

  /// Runs the grant: asks for a code, [show]s where to enter it, waits for the person's confirmation at the interval
  /// the forge names, and answers the token with the account it belongs to. Ends with [ForgeGrantEnded] on a denial,
  /// an expiry or any other answer; keeps nothing itself.
  Future<KeptForgeToken> signIn(void Function(DeviceCode code) show) async {
    final asked = await _ask(_deviceCode, <String, String>{'client_id': clientId}, 'asking for a sign-in code');
    final deviceCode = asked['device_code'];
    final userCode = asked['user_code'];
    final verification = asked['verification_uri'];
    if (deviceCode is! String || userCode is! String || verification is! String) {
      throw ForgeGrantEnded('$host answered the request for a sign-in code without a code.');
    }
    var interval = Duration(seconds: _seconds(asked['interval']) ?? 5);
    final deadline = _now().add(Duration(seconds: _seconds(asked['expires_in']) ?? 900));
    show((verificationUri: verification, userCode: userCode));
    while (true) {
      await _wait(interval);
      if (!_now().isBefore(deadline)) {
        throw ForgeGrantEnded('The code expired before the sign-in at $host was confirmed.');
      }
      final answer = await _post(_tokens, <String, String>{
        'client_id': clientId,
        'device_code': deviceCode,
        'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
      }, 'waiting for the sign-in');
      switch (answer['error']) {
        case 'authorization_pending':
          continue;
        case 'slow_down':
          interval = Duration(seconds: _seconds(answer['interval']) ?? interval.inSeconds + 5);
          continue;
        case 'expired_token':
          throw ForgeGrantEnded('The code expired before the sign-in at $host was confirmed.');
        case 'access_denied':
          throw ForgeGrantEnded('The sign-in at $host was denied.');
        case null:
          return _kept(answer);
        default:
          throw ForgeGrantEnded('$host ended the sign-in: ${_said(answer)}');
      }
    }
  }

  /// The login [token] acts as, asked of the forge's API.
  Future<String> accountOf(String token) async {
    final ForgeAnswer answer;
    try {
      answer = await _call('GET', api.resolve('user'), bearer: token);
    } on IOException {
      throw ForgeGrantEnded('$host could not be reached to ask whose the token is.', unreachable: true);
    } on TimeoutException {
      throw ForgeGrantEnded('$host could not be reached to ask whose the token is.', unreachable: true);
    }
    final body = answer.body;
    if (answer.status == 200 && body is Map && body['login'] is String && body['login'] != '') {
      return body['login'] as String;
    }
    if (answer.status == 401) throw ForgeGrantEnded('$host does not accept this token.');
    throw ForgeGrantEnded('$host did not say whose the token is (HTTP ${answer.status}).');
  }

  Future<KeptForgeToken> _kept(Map<String, dynamic> answer) async {
    final token = answer['access_token'];
    if (token is! String || token.isEmpty) throw ForgeGrantEnded('$host answered the sign-in without a token.');
    // A token that ends would stop every copy handed on from here, and nothing here renews it.
    if (answer['expires_in'] != null || answer['refresh_token'] != null) {
      throw ForgeGrantEnded(
        'The app at $host grants tokens that expire, which Porelo does not renew: its owner turns off '
        '"Expire user authorization tokens" in the app\'s settings.',
      );
    }
    try {
      return KeptForgeToken(token, account: await accountOf(token), clientId: clientId);
    } on ForgeGrantEnded catch (ended) {
      throw ForgeGrantEnded(
        '${ended.message} Nothing was kept; the grant stays at $host until it is revoked under the app\'s '
        'authorizations there.',
        unreachable: ended.unreachable,
      );
    }
  }

  Future<Map<String, dynamic>> _ask(Uri uri, Map<String, String> form, String what) async {
    final answer = await _post(uri, form, what);
    if (answer['error'] != null) throw ForgeGrantEnded('$host refused $what: ${_said(answer)}');
    return answer;
  }

  Future<Map<String, dynamic>> _post(Uri uri, Map<String, String> form, String what) async {
    final ForgeAnswer answer;
    try {
      answer = await _call('POST', uri, form: form);
    } on IOException {
      throw ForgeGrantEnded('$host could not be reached while $what.', unreachable: true);
    } on TimeoutException {
      throw ForgeGrantEnded('$host could not be reached while $what.', unreachable: true);
    }
    final body = answer.body;
    if (body is Map<String, dynamic>) return body;
    if (answer.status == 404) {
      throw ForgeGrantEnded('$host offers no sign-in by code at ${uri.path}; enter a token instead.');
    }
    throw ForgeGrantEnded('$host answered $what with something that is not its sign-in (HTTP ${answer.status}).');
  }

  /// The forge's own error and its description, which name no secret.
  static String _said(Map<String, dynamic> answer) {
    final error = answer['error'];
    final description = answer['error_description'];
    return [if (error is String) error, if (description is String && description.isNotEmpty) description].join(': ');
  }

  static int? _seconds(Object? value) => switch (value) {
    final int seconds when seconds > 0 => seconds,
    final String text => int.tryParse(text),
    _ => null,
  };
}

/// Requests over HTTPS that ask for JSON, follow no redirect and carry the token only in `Authorization`.
ForgeCall forgeOverHttps({LimitFactors limits = LimitFactors.standard}) {
  final within = limits.service(const Duration(seconds: 30));
  final client = HttpClient();
  return (method, uri, {form, bearer}) async {
    final request = await client.openUrl(method, uri).timeout(within);
    // One request, never followed elsewhere: a redirect would carry a code or a token to another host.
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, bearer == null ? 'application/json' : 'application/vnd.github+json');
    request.headers.set(HttpHeaders.userAgentHeader, 'porelo-host');
    if (bearer != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearer');
      request.headers.set('X-GitHub-Api-Version', '2022-11-28');
    }
    if (form != null) {
      request.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      request.write(Uri(queryParameters: form).query);
    }
    final response = await request.close().timeout(within);
    final text = await response.transform(utf8.decoder).join().timeout(within);
    Object? decoded;
    try {
      decoded = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      decoded = null;
    }
    return (status: response.statusCode, body: decoded);
  };
}

/// The client id that signs in at [host]: Porelo's own app at github.com, else the one [entered] for the instance;
/// null where there is none.
String? signInClientId(String host, {String? entered}) {
  final given = entered?.trim();
  if (given != null && given.isNotEmpty) return given;
  if (forgeAddress(host) == 'github.com' && poreloGitHubAppClientId.isNotEmpty) return poreloGitHubAppClientId;
  return null;
}
