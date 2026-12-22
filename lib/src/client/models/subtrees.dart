import 'package:porelo_contracts_daemon/common.dart' as contract;

import 'wire.dart';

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

  /// Reads one from a reply.
  factory Subtree.from(contract.Subtree said) => Subtree(
    directory: said.directory,
    address: _said(said.address),
    addressFrom: _said(said.addressFrom),
    remote: _said(said.remote),
    branch: _said(said.branch),
    split: said.split,
    squashed: said.squashed,
    moved: said.moved,
    movedWhy: _said(said.movedWhy),
    build: readOrNull(said.build, SourceBuild.from),
  );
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

  /// Reads one from a reply.
  factory SourceBuild.from(contract.SourceBuild said) => SourceBuild(
    adapter: said.adapter,
    address: said.address,
    api: _said(said.api),
    credential: _said(said.credential),
    logs: _said(said.logs),
  );

  /// As a call takes it, without what is not kept.
  contract.SourceBuild toWire() =>
      contract.SourceBuild(adapter: adapter, address: address, api: api, credential: credential, logs: logs);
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

  /// Reads one from a reply.
  factory MadeCheckout.from(contract.MadeCheckout said) =>
      MadeCheckout(path: said.path, project: said.project, repository: said.repository);
}

/// [value]; null where it is absent or blank, which both say nothing.
String? _said(String? value) => value == null || value.trim().isEmpty ? null : value;
