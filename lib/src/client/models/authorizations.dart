import 'package:porelo_contracts_daemon/vault.dart' as contract;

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
  factory AuthorizationNeeded.from(contract.AuthorizationsAnswer said) => AuthorizationNeeded(
    credential: said.credential,
    task: said.task,
    project: said.project,
    state: said.state,
    at: said.at,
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

  /// Reads one from a reply.
  factory Authorization.from(contract.Authorization said) =>
      Authorization(grantedBy: said.grantedBy, grantedAt: said.grantedAt);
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
  factory AuthorizeProgress.from(contract.AuthorizeAnswer said) => AuthorizeProgress(
    state: said.state,
    link: said.link,
    code: said.code,
    port: said.port,
    expiresIn: said.expiresIn,
    detail: said.detail,
  );

  /// Whether this is the last reply: the question is settled one way or the other.
  bool get settled => state != 'needed';
}
