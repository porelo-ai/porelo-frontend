import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';

/// How the value of a new credential reaches the machine once it is declared.
enum Storing {
  /// It is already where the record says: a file or a variable there, or the account's ssh agent.
  nothing,

  /// A private key of this computer, sent to the machine's store command on its standard input.
  sendTheKey,

  /// The machine copies a key from its own disk into its vault; nothing is sent.
  onTheMachine,

  /// A token or a password, typed into a terminal on the machine — never into this interface.
  inATerminal,

  /// A forge's sign-in, run in a terminal on the machine, which stores what the forge grants with its record.
  signIn,
}

/// The form an id the person gives must have, as the machine checks it.
final RegExp credentialIdForm = RegExp(r'^[a-z][a-z0-9-]{0,62}$');

/// Why [id] is no id the machine takes, or null when it is one.
String? notACredentialId(String id) {
  if (id.isEmpty) return 'Give it a name.';
  if (credentialIdForm.hasMatch(id)) return null;
  return 'The name begins with a lower-case letter and holds only lower-case letters, digits and hyphens, '
      'at most 63 characters.';
}

/// What the wizard settled on: what the credential is, whose, and how its value arrives.
///
/// [key] is the one secret this interface ever carries: a private key of this computer, handed on
/// once to be sent and then dropped.
class NewCredential {
  /// Constructor taking every field.
  const NewCredential({
    required this.id,
    required this.instance,
    required this.kind,
    required this.source,
    required this.storing,
    this.exception,
    this.holder = CredentialHolder.person,
    this.account,
    this.parameters = const <String, String>{},
    this.location,
    this.fromFile,
    this.key,
  });

  /// The id the person gave it.
  final String id;

  /// Where it is used.
  final CredentialInstance instance;

  /// The one service it serves in place of all the instance's, or null.
  final CredentialException? exception;

  /// Whose it is.
  final CredentialHolder holder;

  /// The login it is for, where it has one.
  final String? account;

  /// Its kind, as adapters spell credential kinds.
  final String kind;

  /// The kind's values that are no secret.
  final Map<String, String> parameters;

  /// Where its value comes from: `VAULT`, `FILE`, `ENVIRONMENT` or `AGENT`.
  final String source;

  /// How its value arrives.
  final Storing storing;

  /// Where a value outside the vault lies: a path, a variable, or a key's fingerprint in the account's agent.
  final String? location;

  /// A file on the machine the store command copies into the vault, where one was chosen.
  final String? fromFile;

  /// The key itself, where it was pasted.
  final String? key;

  /// Declares it on [backend]'s machine, or only asks what the machine would answer with [dryRun].
  Future<CredentialDeclared> declareOn(ManagesConnections backend, {bool? dryRun}) => backend.credentialDeclare(
    id: id,
    instance: instance,
    exception: exception,
    holder: holder,
    account: account == null || account!.isEmpty ? null : account,
    kind: kind,
    parameters: parameters.isEmpty ? null : parameters,
    source: source,
    location: location,
    fromFile: fromFile,
    dryRun: dryRun,
  );
}
