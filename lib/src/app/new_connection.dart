/// How the value of a new connection reaches the machine once it is declared.
enum Storing {
  /// It is already where the record says: a file or a variable there.
  nothing,

  /// A private key of this computer, sent to the machine's store command on its standard input.
  sendTheKey,

  /// The machine copies a key from its own disk into its vault; nothing is sent.
  onTheMachine,

  /// A token or a password, typed into a terminal on the machine — never into this interface.
  inATerminal,
}

/// What the wizard settled on.
///
/// [key] is the one secret this interface ever carries: a private key of this computer, handed on
/// once to be sent and then dropped.
class NewConnection {
  /// Constructor taking every field.
  const NewConnection({
    required this.kind,
    required this.match,
    required this.purpose,
    required this.source,
    required this.storing,
    this.id,
    this.user,
    this.fromFile,
    this.key,
  });

  /// What kind of connection it is, as the machine names kinds.
  final String kind;

  /// The destination it is for, as the machine matches it.
  final String match;

  /// What it is for, in the person's words.
  final String purpose;

  /// Where its credential comes from.
  final String source;

  /// Where the credential is kept.
  final Storing storing;

  /// Its name in the vault, where it has one.
  final String? id;

  /// The account it logs in as, where it takes one.
  final String? user;

  /// The file on this computer its key is read from, where one was chosen.
  final String? fromFile;

  /// The key itself, where it was pasted.
  final String? key;
}
