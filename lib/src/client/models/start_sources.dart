import 'credentials.dart';
import 'start.dart';
import 'wire.dart';

/// One repository chosen for a new checkout: where it comes from, which branch is added and where it lies.
class ChosenSource {
  /// Constructor taking the address, or a project's repository by its name.
  const ChosenSource(this.address, {this.branch, this.directory});

  /// Its https or ssh address, or its name in the project for a start from the project's own repositories.
  final String address;

  /// The branch that is added; null for the repository's default branch.
  final String? branch;

  /// Its directory in the checkout; null for the repository's name after its address.
  final String? directory;

  /// The directory it takes in the checkout, the one given or the one its address names.
  String get takes {
    if (directory case final given?) return given;
    final path = address.trim().replaceFirst(RegExp(r'/+$'), '');
    return path.substring(path.lastIndexOf(RegExp('[/:]')) + 1).replaceFirst(RegExp(r'\.git$'), '');
  }

  /// As `Start` and `CanStart` take it, without what nobody named.
  Map<String, dynamic> toWire() => <String, dynamic>{'address': address, 'branch': ?branch, 'directory': ?directory};

  @override
  bool operator ==(Object other) =>
      other is ChosenSource && other.address == address && other.branch == branch && other.directory == directory;

  @override
  int get hashCode => Object.hash(address, branch, directory);
}

/// Where a new checkout is made.
class NewCheckout {
  /// Constructor taking the checkout's name, and the folder it is made in.
  const NewCheckout(this.name, {this.folder});

  /// The checkout's directory, which also names its repository.
  final String name;

  /// An existing directory on the machine; null for the machine's own place for checkouts.
  final String? folder;

  /// As `Start` and `CanStart` take it.
  Map<String, dynamic> toWire() => <String, dynamic>{'folder': ?folder, 'name': name};

  @override
  bool operator ==(Object other) => other is NewCheckout && other.name == name && other.folder == folder;

  @override
  int get hashCode => Object.hash(name, folder);
}

/// Whether one source can take part in a start, as the machine's word; one this build does not know holds the start.
class SourceOutcome {
  /// Constructor with the wire value.
  const SourceOutcome(this.name);

  /// The name exactly as the machine sent it; empty where it sent none.
  final String name;

  /// It can take part.
  static const ready = SourceOutcome('READY');

  /// It holds a submodule.
  static const submodule = SourceOutcome('SUBMODULE');

  /// It was added or pulled without `--squash`.
  static const notSquashed = SourceOutcome('NOT_SQUASHED');

  /// No address is known for it.
  static const addressUnknown = SourceOutcome('ADDRESS_UNKNOWN');

  /// Its address is only suggested, by a remote of the checkout or by the project's file, until the person keeps it.
  static const addressUnconfirmed = SourceOutcome('ADDRESS_UNCONFIRMED');

  /// The forge refuses the person's credential the task's branch.
  static const pushRefused = SourceOutcome('PUSH_REFUSED');

  /// It holds the task's branch already.
  static const branchTaken = SourceOutcome('BRANCH_TAKEN');

  /// The branch named is not at the address.
  static const unknownBranch = SourceOutcome('UNKNOWN_BRANCH');

  /// Two sources would share one directory.
  static const directoryTaken = SourceOutcome('DIRECTORY_TAKEN');

  /// Porelo does not take the address, the directory or the branch.
  static const notAllowed = SourceOutcome('NOT_ALLOWED');

  /// The subtree's commit is not on the branch the task starts from.
  static const notOnBase = SourceOutcome('NOT_ON_BASE');

  /// The machine never met the source's host.
  static const unknownHostKey = SourceOutcome('UNKNOWN_HOST_KEY');

  /// The address cannot be read.
  static const unreadable = SourceOutcome('UNREADABLE');

  /// No credential of the person's serves it.
  static const credentialMissing = SourceOutcome('CREDENTIAL_MISSING');

  @override
  bool operator ==(Object other) => other is SourceOutcome && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

/// What the machine found about one source before a start.
class SourceCheck {
  /// Constructor taking every field.
  const SourceCheck({
    required this.directory,
    required this.outcome,
    required this.detail,
    this.address,
    this.branch,
    this.pushChecked,
    this.missing,
    this.host = '',
    this.hostKeys = const <HostKey>[],
  });

  /// Its directory in the checkout; several checks may name the same one.
  final String directory;

  /// Where it comes from; null where the machine named none.
  final String? address;

  /// The branch; null where the machine named none.
  final String? branch;

  /// Whether it can take part.
  final SourceOutcome outcome;

  /// Whether it was asked if it takes the task's branch: false where it could not be, which a person is warned of,
  /// null where the machine did not say.
  final bool? pushChecked;

  /// Why, in the machine's words.
  final String detail;

  /// The credential that is missing, with [SourceOutcome.credentialMissing].
  final MissingCredential? missing;

  /// The host never met, with [SourceOutcome.unknownHostKey]; empty otherwise.
  final String host;

  /// The keys that host offers now.
  final List<HostKey> hostKeys;

  /// Whether it can take part.
  bool get ready => outcome == SourceOutcome.ready;

  /// Whether a person must be warned that nobody could ask it for the task's branch: what is not said is not asked.
  bool get pushUnchecked => ready && pushChecked != true;

  /// Reads one from a reply; one that is no map is kept as a check that holds the start.
  factory SourceCheck.from(Object? value) {
    final map = value is Map<String, dynamic> ? value : const <String, dynamic>{};
    final checked = map['pushChecked'];
    return SourceCheck(
      directory: wireString(map, 'directory'),
      address: _said(map, 'address'),
      branch: _said(map, 'branch'),
      outcome: SourceOutcome(wireString(map, 'outcome')),
      pushChecked: checked is bool ? checked : null,
      detail: wireString(map, 'detail'),
      missing: map['missing'] is Map<String, dynamic>
          ? MissingCredential.from(map['missing'] as Map<String, dynamic>)
          : null,
      host: wireString(map, 'host'),
      hostKeys: wireList(map, 'hostKeys').map(HostKey.from).toList(growable: false),
    );
  }

  /// Every check of [value], none left out: an entry that cannot be read holds the start as any other.
  static List<SourceCheck> allOf(Object? value) =>
      value is List ? List.unmodifiable(value.map(SourceCheck.from)) : const <SourceCheck>[];
}

/// How much there is of an answer whose reply held only its first rows.
class ForgePaged {
  /// Constructor taking every field.
  const ForgePaged({required this.reading, required this.total, required this.next});

  /// What the page call takes; not the answer's own reading.
  final String reading;

  /// How many rows there are in all.
  final int total;

  /// Where the next page starts.
  final int next;

  /// Reads one from a reply; null where there is none, and a [FormatException] for one that cannot be followed, since
  /// its first rows alone would read as all.
  static ForgePaged? from(Object? value) => switch (value) {
    null => null,
    {'reading': final String reading, 'total': final int total, 'next': final int next}
        when reading.isNotEmpty && next > 0 && total >= next =>
      ForgePaged(reading: reading, total: total, next: next),
    _ => throw const FormatException('the rows were cut without saying how to read on'),
  };
}

/// One repository the person's forge credentials on a machine reach.
class ReachedRepository {
  /// Constructor taking every field.
  const ReachedRepository({
    required this.instance,
    required this.adapter,
    required this.fullName,
    required this.https,
    this.ssh,
    this.defaultBranch,
    this.private = false,
    this.push,
  });

  /// The forge it is on, as the adapter's instance is spelled.
  final String instance;

  /// The adapter that read it.
  final String adapter;

  /// Its owner and name, as the forge spells them.
  final String fullName;

  /// Its https address, which a chosen source takes.
  final String https;

  /// Its ssh address; null where the forge gives none.
  final String? ssh;

  /// Its default branch; null where the forge says it is empty.
  final String? defaultBranch;

  /// Whether it is private.
  final bool private;

  /// Whether the credential may push there; null where the forge did not say.
  final bool? push;

  /// Reads one from a reply; a [FormatException] where it names no repository a start could take.
  factory ReachedRepository.from(Object? value) {
    if (value
        case {
          'instance': final String instance,
          'adapter': final String adapter,
          'fullName': final String fullName,
          'https': final String https,
          'private': final bool private,
        }
        when fullName.isNotEmpty && https.isNotEmpty) {
      final map = value as Map<String, dynamic>;
      final push = map['push'];
      return ReachedRepository(
        instance: instance,
        adapter: adapter,
        fullName: fullName,
        https: https,
        ssh: _said(map, 'ssh'),
        defaultBranch: _said(map, 'defaultBranch'),
        private: private,
        push: push is bool ? push : null,
      );
    }
    throw const FormatException('a repository came without its name or its address');
  }
}

/// A forge that could not list its repositories.
class ForgeRefusal {
  /// Constructor taking every field.
  const ForgeRefusal({required this.instance, required this.reason, required this.detail, this.missing});

  /// The forge it is.
  final String instance;

  /// Why, as the machine names it: `no-credential`, `vault-locked`, `credential-refused`, `not-supported`,
  /// `rate-limited`, `unreachable`, `forge-answer` or `bounds`, or one this build does not know.
  final String reason;

  /// Why, in the machine's words.
  final String detail;

  /// The credential that is missing, with `no-credential`.
  final MissingCredential? missing;

  /// Reads one from a reply.
  factory ForgeRefusal.from(Object? value) {
    final map = value is Map<String, dynamic> ? value : const <String, dynamic>{};
    return ForgeRefusal(
      instance: wireString(map, 'instance'),
      reason: wireString(map, 'reason'),
      detail: wireString(map, 'detail'),
      missing: map['missing'] is Map<String, dynamic>
          ? MissingCredential.from(map['missing'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// The repositories the person's forge credentials on a machine reach, or the first of them.
class ForgeListing {
  /// Constructor taking every field.
  const ForgeListing({required this.repositories, required this.refused, required this.reading, this.paged});

  /// The repositories, in the machine's order.
  final List<ReachedRepository> repositories;

  /// The forges that could not answer; the list is not all there is while this is not empty.
  final List<ForgeRefusal> refused;

  /// Names the whole reading, given again with another search.
  final String reading;

  /// How to read on; null where these are all the rows.
  final ForgePaged? paged;

  /// Reads one from a reply; a [FormatException] where a part is missing, which would read as an empty list.
  factory ForgeListing.from(Map<String, dynamic> map) => ForgeListing(
    repositories: _rows(map, 'repositories', ReachedRepository.from),
    refused: _rows(map, 'refused', ForgeRefusal.from),
    reading: wireString(map, 'reading'),
    paged: ForgePaged.from(map['paged']),
  );
}

/// One branch of a repository.
class BranchRow {
  /// Constructor taking every field.
  const BranchRow(this.name, this.commit);

  /// Its name.
  final String name;

  /// The commit it stands at.
  final String commit;

  /// Reads one from a reply; a [FormatException] where it has no name.
  factory BranchRow.from(Object? value) => switch (value) {
    {'name': final String name, 'commit': final String commit} when name.isNotEmpty => BranchRow(name, commit),
    _ => throw const FormatException('a branch came without its name or its commit'),
  };
}

/// The branches of one repository, or the first of them.
class BranchListing {
  /// Constructor taking every field.
  const BranchListing({required this.branches, required this.reading, this.defaultBranch, this.paged});

  /// The branches, in the machine's order.
  final List<BranchRow> branches;

  /// The repository's default branch; null where its address names none.
  final String? defaultBranch;

  /// Names the whole reading, given again with another search.
  final String reading;

  /// How to read on; null where these are all the rows.
  final ForgePaged? paged;

  /// Reads one from a reply; a [FormatException] where the branches are missing, which would read as an empty
  /// repository.
  factory BranchListing.from(Map<String, dynamic> map) => BranchListing(
    branches: _rows(map, 'branches', BranchRow.from),
    defaultBranch: _said(map, 'defaultBranch'),
    reading: wireString(map, 'reading'),
    paged: ForgePaged.from(map['paged']),
  );
}

/// A further page of rows, and where the one after it starts; null where this is the last.
typedef PageOfRows<T> = ({List<T> rows, int? next});

/// Reads the page a call answered for [from] on; a [FormatException] for one that does not move on, which would be
/// asked for without end.
PageOfRows<T> pageOfRows<T>(Map<String, dynamic> map, String key, T Function(Object?) read, {required int from}) {
  final next = map['next'];
  if (next != null && (next is! int || next <= from)) {
    throw const FormatException('a page of rows does not say where the next one starts');
  }
  return (rows: _rows(map, key, read), next: next as int?);
}

List<T> _rows<T>(Map<String, dynamic> map, String key, T Function(Object?) read) => switch (map[key]) {
  final List<dynamic> rows => List<T>.unmodifiable(rows.map<T>(read)),
  _ => throw FormatException('the answer has no $key'),
};

String? _said(Map<String, dynamic> map, String key) => switch (map[key]) {
  final String value when value.trim().isNotEmpty => value,
  _ => null,
};
