import 'package:porelo_contracts_daemon/gate.dart' as contract;

import 'gate.dart';

/// A key the person's ssh agent serves, which can sign a merge.
class MergeKey {
  /// Constructor taking every field.
  const MergeKey({required this.type, required this.fingerprint, required this.comment, required this.configured});

  /// Reads one from a reply.
  factory MergeKey.from(contract.SigningKey said) =>
      MergeKey(type: said.type, fingerprint: said.fingerprint, comment: said.comment, configured: said.configured);

  /// Its algorithm, as ssh names it.
  final String type;

  /// `SHA256:…`, what it is chosen by.
  final String fingerprint;

  /// Its comment, as the agent gives it; empty for none. Text for a person, never what a key is chosen by.
  final String comment;

  /// Whether the person's git signs with it already.
  final bool configured;
}

/// A merge as the Porelo that would sign it says it will be: everything the person signs, before it is made.
class PreparedMerge {
  /// Constructor taking every field.
  const PreparedMerge({
    required this.preparation,
    required this.address,
    required this.branch,
    required this.branchCommit,
    required this.commit,
    required this.commits,
    required this.files,
    required this.diff,
    required this.message,
    required this.keys,
  });

  /// Reads one from a reply.
  factory PreparedMerge.from(contract.SignedMergePrepareAnswer said) => PreparedMerge(
    preparation: said.preparation,
    address: said.address,
    branch: said.branch,
    branchCommit: said.branchCommit,
    commit: said.commit,
    commits: List.unmodifiable(said.commits.map(ReviewCommit.from)),
    files: List.unmodifiable(said.files.map(ReviewFile.from)),
    diff: said.diff,
    message: said.message,
    keys: List.unmodifiable(said.keys.map(MergeKey.from)),
  );

  /// Names it when it is made: for one use, and for 30 minutes at most.
  final String preparation;

  /// The repository the merge goes to.
  final String address;

  /// The branch it goes onto.
  final String branch;

  /// The full commit the branch stands at: the merge's first parent.
  final String branchCommit;

  /// The full commit that is merged: the merge's second parent.
  final String commit;

  /// Every commit the merge brings onto the branch.
  final List<ReviewCommit> commits;

  /// Every file it changes, in the order of [diff].
  final List<ReviewFile> files;

  /// The whole unified diff, never a part of it.
  final String diff;

  /// The merge's message, as it will be signed.
  final String message;

  /// The keys it can be signed with.
  final List<MergeKey> keys;
}
