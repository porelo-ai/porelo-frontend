import 'package:porelo_contracts_daemon/common.dart' as contract;

import 'start.dart';
import 'tasks.dart';
import 'wire.dart';

/// What one source got from a release of the task's work.
class SourcePush {
  /// The source's directory in the checkout.
  final String directory;

  /// Where it was pushed to.
  final String address;

  /// The branch at the source.
  final String branch;

  /// `pushed`, `unchanged`, `refused` or `uncertain`, or a word this build does not know, kept as it came; empty where
  /// the machine gave none.
  final String state;

  /// The commit that was split out and pushed; empty unless [state] is `pushed`.
  final String commit;

  /// When it was pushed, as the machine wrote it; empty unless [state] is `pushed`.
  final String at;

  /// More for a person, such as why it was refused; empty where there is nothing to say.
  final String detail;

  /// Constructor taking every field.
  const SourcePush({
    required this.directory,
    required this.state,
    this.address = '',
    this.branch = '',
    this.commit = '',
    this.at = '',
    this.detail = '',
  });

  /// Reads one from a reply.
  factory SourcePush.from(contract.SourcePush said) => SourcePush(
    directory: said.directory,
    address: said.address,
    branch: said.branch,
    state: said.state,
    commit: said.commit,
    at: said.at,
    detail: said.detail,
  );

  /// Reads a list of them; null where [value] is no list, or one entry is no object: a shorter list would hide a
  /// repository that got nothing.
  static List<SourcePush>? listOf(Object? value) {
    if (value is! List) return null;
    final said = [for (final each in value) readOfRefusal(each, contract.SourcePush.fromJson)];
    return said.contains(null) ? null : List<SourcePush>.unmodifiable(said.nonNulls.map(SourcePush.from));
  }

  /// Whether its branch holds the task's work; a push without its commit is not believed.
  bool get pushed => state == 'pushed' && commit.trim().isNotEmpty;

  /// Whether the task changed nothing in its directory, so it has no branch.
  bool get unchanged => state == 'unchanged';

  /// Whether nothing is left to do for it: it holds the work, or had none to get.
  bool get settled => pushed || unchanged;
}

/// One repository a task works on as a directory of its checkout.
class TaskSource {
  /// Its directory in the checkout.
  final String directory;

  /// Where it comes from.
  final String address;

  /// The branch its changes go to.
  final String branch;

  /// Whether the right to push there was checked at the start; null where the machine does not say.
  final bool? pushChecked;

  /// Its last release, kept in every state until the next one; null before the first.
  final SourcePush? push;

  /// The builds of its branch, newest first. **Null is not empty**: the machine did not say them.
  final List<Build>? builds;

  /// The forge its builds are read from, empty where none is followed; null where the machine does not say.
  final String? buildReader;

  /// Why the named reader does not follow them, empty while it does; null where the machine does not say.
  final String? buildProblem;

  /// The credential its builds wait for; null where none is missing.
  final MissingCredential? buildsCredential;

  /// Constructor taking every field.
  const TaskSource({
    required this.directory,
    this.address = '',
    this.branch = '',
    this.pushChecked,
    this.push,
    this.builds,
    this.buildReader,
    this.buildProblem,
    this.buildsCredential,
  });

  /// Reads one from a reply.
  factory TaskSource.from(contract.TaskSource said) => TaskSource(
    directory: said.directory,
    address: said.address,
    branch: said.branch,
    pushChecked: said.pushChecked,
    push: readOrNull(said.push, SourcePush.from),
    builds: said.builds.map(Build.from).toList(),
    buildReader: said.buildReader,
    buildProblem: said.buildProblem,
    buildsCredential: readOrNull(said.buildsCredential, MissingCredential.from),
  );
}
