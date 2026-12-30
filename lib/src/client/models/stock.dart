import 'package:porelo_contracts_daemon/task_certificates.dart' as contract;

/// One key of a plan's stock that lacks its certificate, as `KeyStock` names it.
class StockKey {
  /// Constructor taking every field.
  const StockKey({required this.name, required this.principal, required this.key, required this.keyId, this.until});

  /// Reads one, or null where a field is missing: a key read short would be certified for nothing anybody asked.
  factory StockKey.from(contract.StockKey said) => StockKey(
    name: said.name,
    principal: said.principal,
    key: said.key,
    keyId: said.key_id,
    // An end that does not read is one long past: no certificate is asked for then.
    until: switch (said.until) {
      final until? => DateTime.tryParse(until)?.toUtc() ?? DateTime.utc(1970),
      null => null,
    },
  );

  /// The task name the key will give.
  final String name;

  /// The key id its certificate must carry, as the machine names it.
  final String keyId;

  /// The one principal its certificate is for, `task:<project>:<name>`.
  final String principal;

  /// The public key.
  final String key;

  /// The latest end its certificate may have: the one it was made with, which a later call does not move;
  /// null where the machine does not say.
  final DateTime? until;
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
  contract.StockRelease toWire() =>
      contract.StockRelease(work: work, repositories: repositories, wholeProject: wholeProject);
}

/// What `KeyStock` answered: the keys lacking a certificate, how many certified keys are left, and the keys that may
/// certify the project's keys (empty for the default project, which its starter's key certifies).
class KeyStockAnswer {
  /// Constructor taking every field.
  const KeyStockAnswer({required this.wanted, required this.left, required this.certifiers});

  /// Reads one from a reply.
  factory KeyStockAnswer.from(contract.KeyStockAnswer said) => KeyStockAnswer(
    wanted: List.unmodifiable(said.wanted.map(StockKey.from)),
    left: said.left,
    certifiers: said.certifiers,
  );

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
