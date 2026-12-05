import 'wire.dart';

/// A credential somebody has to authorize before work can use it, as `Authorizations` streams it.
class AuthorizationNeeded {
  /// The vault entry naming the service; `Authorize` takes it as `name`.
  final String credential;

  /// The task that needed it, or empty.
  final String task;

  /// That task's project, or empty.
  final String project;

  /// `never` (nobody granted it), `ended` (the grant was revoked or expired at the service), or
  /// `granted` (a grant landed, and the question is gone).
  final String state;

  /// When it was raised, or for `granted` when the grant was seen.
  final String at;

  /// Constructor taking every field.
  const AuthorizationNeeded({
    required this.credential,
    required this.task,
    required this.project,
    required this.state,
    required this.at,
  });

  /// Reads one from a reply.
  factory AuthorizationNeeded.from(Map<String, dynamic> map) => AuthorizationNeeded(
    credential: wireString(map, 'credential'),
    task: wireString(map, 'task'),
    project: wireString(map, 'project'),
    state: wireString(map, 'state'),
    at: wireString(map, 'at'),
  );
}

/// An authorization a person granted once: who, and when. **Never the grant itself**, which stays
/// hidden in the machine's vault.
class Authorization {
  /// Who granted it, as the machine recorded them.
  final String grantedBy;

  /// When, RFC 3339.
  final String grantedAt;

  /// Constructor taking both.
  const Authorization({required this.grantedBy, required this.grantedAt});

  /// Reads one from a reply, or null where there is none.
  static Authorization? of(Object? value) => value is Map<String, dynamic>
      ? Authorization(grantedBy: wireString(value, 'grantedBy'), grantedAt: wireString(value, 'grantedAt'))
      : null;

  /// Grants by the name of the entry they are for.
  static Map<String, Authorization> allIn(Map<String, dynamic> map, String key) => <String, Authorization>{
    if (map[key] case final Map<String, dynamic> each)
      for (final entry in each.entries) entry.key: ?Authorization.of(entry.value),
  };
}

/// One reply of `Authorize`: where granting an authorization stands.
///
/// The first is `needed`, with the link to open, **whole, as it came**; the last is `granted`,
/// `refused`, `expired` or `failed`. Nothing here is a secret: the grant stays in the machine's
/// vault, and no task holds it.
class AuthorizeProgress {
  /// `needed`, then `granted`, `refused`, `expired` or `failed`.
  final String state;

  /// The page a person opens to decide, or empty after the first reply.
  final String link;

  /// For a device code, what to type if the link does not carry it; empty for a redirect.
  final String code;

  /// For a redirect, the loopback port on the machine the answer comes back to; 0 for a device code.
  final int port;

  /// Seconds until the question expires, or 0 when the machine did not say.
  final int expiresIn;

  /// Why it failed, in the machine's words, or empty.
  final String detail;

  /// Constructor taking every field.
  const AuthorizeProgress({
    required this.state,
    this.link = '',
    this.code = '',
    this.port = 0,
    this.expiresIn = 0,
    this.detail = '',
  });

  /// Reads one from a reply.
  factory AuthorizeProgress.from(Map<String, dynamic> map) => AuthorizeProgress(
    state: wireString(map, 'state'),
    link: wireString(map, 'link'),
    code: wireString(map, 'code'),
    port: wireInt(map, 'port'),
    expiresIn: wireInt(map, 'expiresIn'),
    detail: wireString(map, 'detail'),
  );

  /// Whether this is the last reply: the question is settled one way or the other.
  bool get settled => state != 'needed';
}
