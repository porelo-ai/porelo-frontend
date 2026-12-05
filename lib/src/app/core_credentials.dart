import 'dart:convert';

import 'package:porelo_frontend/client.dart';

import 'new_connection.dart' show credentialIdForm;
import 'run_here.dart';
import 'run_porelo.dart';

/// One SSH key offered by a host, without trusting it.
typedef OfferedHostKey = ({String type, String fingerprint});

/// Core's credential commands, with checked JSON answers and no private diagnostics.
class CoreCredentials {
  /// Uses the ordinary process boundary, replaceable in tests.
  CoreCredentials({RunHere? run}) : _run = run ?? runPorelo;

  final RunHere _run;

  /// Refuses anything that could become an option or name more than one SSH destination.
  static String host(String value) {
    final match = RegExp(r'^([A-Za-z0-9][A-Za-z0-9.-]*)(?::([0-9]{1,5}))?$').firstMatch(value);
    final port = match?.group(2);
    if (match == null || port != null && (int.parse(port) < 1 || int.parse(port) > 65535)) {
      throw const WorkspaceRefused('The SSH host address could not be read.');
    }
    return value;
  }

  static OfferedHostKey _key(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['type'] is! String ||
        !RegExp(r'^[a-zA-Z0-9@._+-]+$').hasMatch(value['type'] as String) ||
        value['fingerprint'] is! String ||
        !RegExp(r'^SHA256:[A-Za-z0-9+/]{43}$').hasMatch(value['fingerprint'] as String)) {
      throw const WorkspaceRefused('Porelo did not answer a readable SSH host key.');
    }
    return (type: value['type'] as String, fingerprint: value['fingerprint'] as String);
  }

  Future<Map<String, dynamic>> _call(List<String> arguments, {String? input}) async {
    final Ran ran;
    try {
      ran = await _run('porelo', [...arguments, '--json'], input: input);
    } on PoreloNotStarted {
      rethrow;
    } on Exception {
      throw const WorkspaceRefused('Porelo could not be asked. Its result is unconfirmed.');
    }
    // Neither output stream is diagnostic material: a faulty helper may echo its input.
    if (ran.code != 0) {
      throw const WorkspaceRefused('Porelo did not confirm this change. Ask again before continuing.');
    }
    try {
      final answer = jsonDecode(ran.out);
      if (answer is Map<String, dynamic>) return answer;
    } on FormatException {
      // A malformed answer says nothing about whether a write happened.
    }
    throw const WorkspaceRefused('Porelo gave an answer that could not be read. Its result is unconfirmed.');
  }

  // Core names a host on ssh's own port without the port.
  static String _named(String destination) => destination.replaceFirst(RegExp(r':0*22$'), '');

  /// Fetches keys without recording any of them.
  Future<({List<OfferedHostKey> keys, bool known})> offered(String destination) async {
    final answer = await _call(['credentials', 'trust-host', host(destination)]);
    final keys = answer['keys'];
    if (answer['host'] != _named(destination) || answer['known'] is! bool || keys is! List || keys.isEmpty) {
      throw const WorkspaceRefused('Porelo cannot say which SSH host key is offered.');
    }
    return (keys: List<OfferedHostKey>.unmodifiable(keys.map(_key)), known: answer['known'] as bool);
  }

  /// Records only the exact key the person compared, and checks Core's echo.
  Future<void> trust(String destination, OfferedHostKey key) async {
    _key({'type': key.type, 'fingerprint': key.fingerprint});
    final answer = await _call(['credentials', 'trust-host', host(destination), '--fingerprint=${key.fingerprint}']);
    if (answer['host'] != _named(destination) || _key(answer['recorded']) != key) {
      throw const WorkspaceRefused('Porelo did not confirm the SSH host key you chose.');
    }
  }

  /// Stores a forge [token] as the person's credential [id] of [instance] for [login], through standard input alone.
  /// Porelo asks the forge whose the token is before it writes anything; a refusal says why in Porelo's words and
  /// stores nothing. Answers whether the forge confirmed the account.
  Future<bool> declareToken({
    required String id,
    required CredentialInstance instance,
    required String login,
    required String token,
  }) async {
    if (!credentialIdForm.hasMatch(id) ||
        !RegExp(r'^[a-z][a-z0-9-]*$').hasMatch(instance.adapter) ||
        !RegExp(r'^https?://[^\s/@]+/$').hasMatch(instance.address) ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(login) ||
        token.trim().isEmpty) {
      throw const WorkspaceRefused('No forge token can be handed to the vault.');
    }
    final answer = await _declare([
      'credentials',
      'declare',
      '--id=$id',
      '--instance=${instance.adapter}@${instance.address}',
      '--holder=PERSON',
      '--account=$login',
      '--kind=token',
    ], input: token);
    if (answer['id'] != id || answer['stored'] != true) {
      throw const WorkspaceRefused('Porelo did not confirm storing the forge token.');
    }
    return answer['confirmed'] == true;
  }

  // A declare's refusal is an answer with Porelo's own words, read from standard output alone: standard error may
  // echo what was typed.
  Future<Map<String, dynamic>> _declare(List<String> arguments, {required String input}) async {
    final Ran ran;
    try {
      ran = await _run('porelo', [...arguments, '--json'], input: input);
    } on PoreloNotStarted {
      rethrow;
    } on Exception {
      throw const WorkspaceRefused('Porelo could not be asked. Its result is unconfirmed.');
    }
    Map<String, dynamic>? answer;
    try {
      final read = jsonDecode(ran.out);
      if (read is Map<String, dynamic>) answer = read;
    } on FormatException {
      // Read below as an answer that says nothing.
    }
    if (ran.code == 0 && answer != null) return answer;
    final detail = answer?['detail'];
    final outcome = answer?['outcome'];
    // A detail that repeats the token, plain or base64 as a header carries it, is not shown.
    final secret = input.trim();
    final repeats =
        detail is String && (detail.contains(secret) || detail.contains(base64.encode(utf8.encode(secret))));
    if (detail is String && detail.trim().isNotEmpty && !repeats) {
      throw WorkspaceRefused('Porelo refused the token: ${detail.trim()}');
    }
    if (outcome is String && RegExp(r'^[A-Z_]+$').hasMatch(outcome)) {
      throw WorkspaceRefused('Porelo refused the token ($outcome). Nothing was stored.');
    }
    throw const WorkspaceRefused('Porelo did not confirm this change. Ask again before continuing.');
  }
}
