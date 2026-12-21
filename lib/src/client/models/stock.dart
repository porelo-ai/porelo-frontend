/// One key of a plan's stock that lacks its certificate, as `KeyStock` names it.
class StockKey {
  /// Constructor taking every field.
  const StockKey({required this.name, required this.principal, required this.key, required this.keyId});

  /// Reads one, or null where a field is missing: a key read short would be certified for nothing anybody asked.
  static StockKey? from(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final name = value['name'], principal = value['principal'], key = value['key'], keyId = value['key_id'];
    if (name is! String || principal is! String || key is! String || keyId is! String) return null;
    return StockKey(name: name, principal: principal, key: key, keyId: keyId);
  }

  /// The task name the key will give.
  final String name;

  /// The key id its certificate must carry, as the machine names it.
  final String keyId;

  /// The one principal its certificate is for, `task:<project>:<name>`.
  final String principal;

  /// The public key.
  final String key;
}

/// What a press releases, as `KeyStock` takes it to count the keys that fit: what is started, the repositories its
/// tasks may reach, and whether they may also read every repository of the project. The machine counts with it and
/// never hands it back; the window signs what it showed.
class StockRelease {
  /// Constructor taking every field.
  const StockRelease({required this.work, required this.repositories, required this.wholeProject});

  /// What is started, in the words the person read; the machine does not compare it.
  final String work;

  /// The repositories its tasks may reach, sorted by character code.
  final List<String> repositories;

  /// Whether a task may also read every repository of the project.
  final bool wholeProject;

  /// As the call takes it.
  Map<String, dynamic> toWire() => <String, dynamic>{
    'work': work,
    'repositories': repositories,
    'wholeProject': wholeProject,
  };
}

/// What `KeyStock` answered: the keys lacking a certificate, how many certified keys are left, and the keys that may
/// certify the project's keys (empty for the default project, which its starter's key certifies).
class KeyStockAnswer {
  /// Constructor taking every field.
  const KeyStockAnswer({required this.wanted, required this.left, required this.certifiers});

  /// Reads one from a reply: every field the interface names, of its type, or a [FormatException]; an entry that does
  /// not read is never left out, since a shorter list would let the window certify with keys or certifiers nobody named.
  factory KeyStockAnswer.from(Map<String, dynamic> reply) {
    final listed = reply['wanted'], left = reply['left'], certifiers = reply['certifiers'];
    if (listed is! List || left is! int || certifiers is! List) {
      throw const FormatException('KeyStock answered without its wanted keys, its count left or its certifiers.');
    }
    final wanted = <StockKey>[
      for (final each in listed)
        StockKey.from(each) ?? (throw const FormatException('KeyStock named a key without all its fields.')),
    ];
    return KeyStockAnswer(
      wanted: List.unmodifiable(wanted),
      left: left,
      certifiers: List.unmodifiable([
        for (final each in certifiers)
          each is String ? each : (throw const FormatException('KeyStock named a certifier that is not a key.')),
      ]),
    );
  }

  /// The keys lacking a certificate.
  final List<StockKey> wanted;

  /// The certified keys left in the stock.
  final int left;

  /// The keys that may certify, of which the person's agent signs with the first it holds.
  final List<String> certifiers;
}

/// The machine's vault is locked, so its stock can neither make nor take keys.
class StockVaultLocked implements Exception {
  /// Constructor.
  const StockVaultLocked();

  @override
  String toString() => 'The vault of the machine is locked.';
}

/// The machine refused a certificate for one key of the stock.
class StockCertificateRefused implements Exception {
  /// Takes the key's name and why.
  const StockCertificateRefused(this.name, this.reason);

  /// The key's name.
  final String name;

  /// Why, in the machine's words.
  final String reason;

  @override
  String toString() => 'The machine refused the certificate of $name: $reason';
}
