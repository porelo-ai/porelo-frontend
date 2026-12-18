/// A subtree of a checkout, as its history and the machine say: one repository a task can work on as a directory.
///
/// Read strictly: a subtree with a required field missing, or a field of another type, is not read at all, since a
/// subtree read short would name a repository without an address or pass a history as squashed.
class Subtree {
  /// Its prefix in the checkout, of one or several components such as `vendor/lib`, without a slash at its end.
  final String directory;

  /// Where it comes from; null while the machine knows no address for it.
  final String? address;

  /// How the address was found: `remote`, `kept`, `project` or `made`, or a word this build does not know, kept as it
  /// came. Null without an address. Found by `remote` or `project` it is only a suggestion: no start uses it until the
  /// person keeps it.
  final String? addressFrom;

  /// The checkout's remote the address is of, with [addressFrom] `remote`; null otherwise.
  final String? remote;

  /// The branch it is pulled from; null where none is known.
  final String? branch;

  /// The source's commit it was last added or pulled at.
  final String split;

  /// Whether it was added and pulled with `--squash`; a task cannot start on one that was not.
  final bool squashed;

  /// Whether the source's branch moved past [split]; **null is not unmoved**: it was not or could not be asked.
  final bool? moved;

  /// Why [moved] is not known, in the machine's words; null where it gave no reason.
  final String? movedWhy;

  /// The build source kept for it; null where none is kept.
  final SourceBuild? build;

  /// Whether a start uses [address]: kept by the person, or of a checkout the machine made. Any other way to have
  /// found it, one this build does not know included, only suggests it.
  bool get addressConfirmed => address != null && const <String>{'kept', 'made'}.contains(addressFrom);

  /// Constructor taking every field.
  const Subtree({
    required this.directory,
    required this.split,
    required this.squashed,
    this.address,
    this.addressFrom,
    this.remote,
    this.branch,
    this.moved,
    this.movedWhy,
    this.build,
  });

  /// Reads one from a reply; null where [value] is no subtree this can read.
  static Subtree? read(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final directory = value['directory'];
    final split = value['split'];
    final squashed = value['squashed'];
    final moved = value['moved'];
    final build = SourceBuild.read(value['build']);
    if (directory is! String || split is! String || squashed is! bool) return null;
    if (moved is! bool? || (build == null && value['build'] != null)) return null;
    if (!_textsOrAbsent(value, const ['address', 'addressFrom', 'remote', 'branch', 'movedWhy'])) return null;
    return Subtree(
      directory: directory,
      address: _said(value, 'address'),
      addressFrom: _said(value, 'addressFrom'),
      remote: _said(value, 'remote'),
      branch: _said(value, 'branch'),
      split: split,
      squashed: squashed,
      moved: moved,
      movedWhy: _said(value, 'movedWhy'),
      build: build,
    );
  }

  /// Reads a list of them; null where [value] is no list, or holds an entry that cannot be read: a shorter list would
  /// hide a repository the checkout holds.
  static List<Subtree>? listOf(Object? value) {
    if (value is! List) return null;
    final all = value.map(read).toList();
    return all.contains(null) ? null : List<Subtree>.unmodifiable(all.nonNulls);
  }
}

/// Where one source's builds are read, as `project.yml`'s builds keys spell them; kept on the machine alone.
class SourceBuild {
  /// The adapter that reads them.
  final String adapter;

  /// The repository's address at the forge that builds it.
  final String address;

  /// The forge's API, where it is not the one the adapter takes by itself; null where none is kept.
  final String? api;

  /// The vault entry the builds are read with: a name, never a value; null where none is kept.
  final String? credential;

  /// Which logs are handed in, as the key spells it; null where none is kept.
  final String? logs;

  /// Constructor taking every field.
  const SourceBuild({required this.adapter, required this.address, this.api, this.credential, this.logs});

  /// Reads one from a reply; null where [value] is no build source this can read.
  static SourceBuild? read(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final adapter = value['adapter'];
    final address = value['address'];
    if (adapter is! String || address is! String) return null;
    if (!_textsOrAbsent(value, const ['api', 'credential', 'logs'])) return null;
    return SourceBuild(
      adapter: adapter,
      address: address,
      api: _said(value, 'api'),
      credential: _said(value, 'credential'),
      logs: _said(value, 'logs'),
    );
  }

  /// As a call takes it, without what is not kept.
  Map<String, dynamic> toWire() => <String, dynamic>{
    'adapter': adapter,
    'address': address,
    'api': ?api,
    'credential': ?credential,
    'logs': ?logs,
  };
}

/// A checkout Porelo made for a task: where it lies, and what a start names to run there again.
class MadeCheckout {
  /// Its path on the machine.
  final String path;

  /// The project it belongs to.
  final String project;

  /// The repository a start names for it.
  final String repository;

  /// Constructor taking every field.
  const MadeCheckout({required this.path, required this.project, required this.repository});

  /// Reads one from a reply; null where [value] is no made checkout this can read.
  static MadeCheckout? read(Object? value) => switch (value) {
    {'path': final String path, 'project': final String project, 'repository': final String repository} => MadeCheckout(
      path: path,
      project: project,
      repository: repository,
    ),
    _ => null,
  };
}

/// Whether each of [keys] in [map] is absent or a string.
bool _textsOrAbsent(Map<String, dynamic> map, List<String> keys) => keys.every((key) => map[key] is String?);

/// [key]'s string in [map]; null where it is absent or blank, which both say nothing.
String? _said(Map<String, dynamic> map, String key) => switch (map[key]) {
  final String value when value.trim().isNotEmpty => value,
  _ => null,
};
