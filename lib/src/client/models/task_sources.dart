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
  factory SourcePush.from(Map<String, dynamic> map) => SourcePush(
    directory: wireString(map, 'directory'),
    address: wireString(map, 'address'),
    branch: wireString(map, 'branch'),
    state: wireString(map, 'state'),
    commit: wireString(map, 'commit'),
    at: wireString(map, 'at'),
    detail: wireString(map, 'detail'),
  );

  /// Reads a list of them; null where [value] is no list, or one entry is no object: a shorter list would hide a
  /// repository that got nothing.
  static List<SourcePush>? listOf(Object? value) => value is List && value.every((each) => each is Map<String, dynamic>)
      ? List<SourcePush>.unmodifiable(value.cast<Map<String, dynamic>>().map(SourcePush.from))
      : null;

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

  /// The builds of its branch, newest first. **Null is not empty**: the machine did not say them, or sent a list this
  /// cannot read whole.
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
  factory TaskSource.from(Map<String, dynamic> map) => TaskSource(
    directory: wireString(map, 'directory'),
    address: wireString(map, 'address'),
    branch: wireString(map, 'branch'),
    pushChecked: map['pushChecked'] is bool ? map['pushChecked'] as bool : null,
    // A release in a shape not read here is one with no state, never no release at all.
    push: switch (map['push']) {
      null => null,
      final Map<String, dynamic> push => SourcePush.from(push),
      _ => const SourcePush(directory: '', state: ''),
    },
    builds: switch (map['builds']) {
      final List<dynamic> all when all.every((each) => each is Map<String, dynamic>) =>
        all.cast<Map<String, dynamic>>().map(Build.from).toList(),
      _ => null,
    },
    buildReader: map['buildReader'] is String ? map['buildReader'] as String : null,
    buildProblem: map['buildProblem'] is String ? map['buildProblem'] as String : null,
    buildsCredential: map['buildsCredential'] is Map<String, dynamic>
        ? MissingCredential.from(map['buildsCredential'] as Map<String, dynamic>)
        : null,
  );

  /// Reads a list of them; null where [value] is no list, or one entry is no object.
  static List<TaskSource>? listOf(Object? value) => value is List && value.every((each) => each is Map<String, dynamic>)
      ? List<TaskSource>.unmodifiable(value.cast<Map<String, dynamic>>().map(TaskSource.from))
      : null;
}

/// The changed files of a made checkout that lie in no source's directory, so no repository gets them: `outsideSources`
/// of a Review or Approve reply, empty where there are none. An entry that is no text is an empty name, never left out.
List<String> outsideSourcesOf(Map<String, dynamic> reply) => switch (reply['outsideSources']) {
  null => const <String>[],
  final List<dynamic> all => List<String>.unmodifiable(all.map((each) => each is String ? each : '')),
  _ => const <String>[''],
};
