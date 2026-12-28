import 'dart:convert';

import 'package:porelo_frontend/src/app/run_here.dart';

/// A person's card as `identity show` answers it, its key held by the SSH agent.
final personsCard = <String, Object?>{
  'login': 'rowan-example',
  'name': 'Rowan Example',
  'email': null,
  'fingerprint': 'SHA256:${'a' * 43}',
  'key': 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8g',
  'created': '2026-10-31',
  'expires': '2026-11-30',
  'predecessor': null,
  'card': 'login: "rowan-example"\n',
  'agent': 'holds',
  'agent_holds_key': true,
  'revoked': false,
  'card_refused': null,
  'organization': <Object?>[],
  'forge': null,
  'pending': <Object?>[],
};

/// Porelo's client that shows [card], or says that none is kept where it is null, and fails at everything else.
RunHere showingCard(Map<String, Object?>? card) =>
    (program, arguments, {inDirectory, environment = const {}, input}) async => switch ((arguments[1], card)) {
      ('show', final card?) => (code: 0, out: jsonEncode(card), err: ''),
      ('show', null) => (code: 65, out: '{"reason":"no-identity","words":"no card is kept"}', err: ''),
      _ => (code: 70, out: '', err: ''),
    };
