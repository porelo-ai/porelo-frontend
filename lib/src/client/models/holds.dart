import 'package:porelo_contracts_daemon/common.dart' as contract;

import 'running_starts.dart';
import 'tasks.dart';
import 'wire.dart';

/// A machine's tasks as one List or Watch answered them, with what it said of the holds on its unattended starts and the
/// starts under way or failed, null where it says nothing of them.
typedef TaskListing = (List<Task> tasks, HostHolds holds, List<RunningStart>? starts);

/// One thing that keeps a machine's unattended starts back, as the machine named it.
class StartsHold {
  /// Constructor taking every field.
  const StartsHold({required this.kind, required this.id, required this.since, this.by, this.reasons = const []});

  /// Reads one from a reply, or null where [said] names no kind or no id: a lift names both, so one without them
  /// cannot be shown as a hold the person can let go.
  static StartsHold? from(contract.StartsHold said) => said.kind.isEmpty || said.id.isEmpty
      ? null
      : StartsHold(
          kind: said.kind,
          id: said.id,
          since: said.since,
          by: said.by,
          reasons: said.reasons ?? const <String>[],
        );

  /// Reads one from a refusal's parameters; null where it cannot be read.
  static StartsHold? ofRefusal(Object? value) => switch (readOfRefusal(value, contract.StartsHold.fromJson)) {
    final said? => from(said),
    null => null,
  };

  /// `restart`, `emergency`, `host`, or a word this build does not know, kept as it came.
  final String kind;

  /// Names this one hold: a lift names it, and a hold set anew has another.
  final String id;

  /// When it began, as the machine wrote it (ISO-8601 UTC); empty where it did not say.
  final String since;

  /// Who set it where somebody did, as the machine names them (`<kind>:<id>`, such as `person:cli`); null for a
  /// restart.
  final String? by;

  /// Why the host holds it, for kind `host` (`lock`, `down`, or a word this build does not know); empty otherwise.
  final List<String> reasons;

  /// Whether it is the hold a restart of the machine sets.
  bool get isRestart => kind == 'restart';

  /// Whether it is the hold an emergency stop sets, which the person lifts.
  bool get isEmergency => kind == 'emergency';

  /// Whether it is the hold the host sets, which only the host lifts.
  bool get isHost => kind == 'host';

  /// Whether this build knows its kind.
  bool get isKnown => isRestart || isEmergency || isHost;

  /// [since] as a time, or null where it is no time.
  DateTime? get sinceTime => DateTime.tryParse(since)?.toLocal();
}

/// What a machine said of the holds on its unattended starts and of when it last started.
class HostHolds {
  /// Constructor taking both.
  const HostHolds({this.holds, this.restartedAt});

  /// Reads both from a List or Watch reply.
  factory HostHolds.from(List<contract.StartsHold>? startsHeld, String? restartedAt) {
    final read = startsHeld?.map(StartsHold.from).toList();
    return HostHolds(
      // One entry that cannot be read makes the whole list unsaid: a list read short would show a machine released
      // that is not.
      holds: read == null || read.contains(null) ? null : List.unmodifiable(read.nonNulls),
      restartedAt: DateTime.tryParse(restartedAt ?? '')?.toLocal(),
    );
  }

  /// The holds that stand. **Null is not none**: the machine did not say, and an empty list is no hold.
  final List<StartsHold>? holds;

  /// When the machine last started, or null where it did not say.
  final DateTime? restartedAt;

  /// The hold a restart set, or null where none stands or none was said.
  StartsHold? get restart => holds?.where((each) => each.isRestart).firstOrNull;

  /// The hold an emergency stop set, or null where none stands or none was said.
  StartsHold? get emergency => holds?.where((each) => each.isEmergency).firstOrNull;

  /// The hold the host set, or null where none stands or none was said.
  StartsHold? get host => holds?.where((each) => each.isHost).firstOrNull;

  /// The holds of a kind this build does not know.
  List<StartsHold> get otherKinds => [...?holds?.where((each) => !each.isKnown)];

  @override
  bool operator ==(Object other) =>
      other is HostHolds &&
      other.restartedAt == restartedAt &&
      (other.holds == null) == (holds == null) &&
      (holds == null ||
          (other.holds!.length == holds!.length &&
              [for (var at = 0; at < holds!.length; at++) other.holds![at].id == holds![at].id].every((same) => same)));

  @override
  int get hashCode => Object.hash(restartedAt, holds?.map((each) => each.id).join(','));
}

/// A task's state after a restart of its host, as the machine names it; a word this build does not know is kept.
class AfterRestart {
  /// Takes the machine's word.
  const AfterRestart(this.word);

  /// Interrupted, waiting for the person's Go on.
  static const held = AfterRestart('HELD');

  /// Go on was given and it waits for something named in the reason.
  static const waiting = AfterRestart('WAITING');

  /// Brought back; its session continued.
  static const back = AfterRestart('BACK');

  /// It cannot come back by itself.
  static const notBack = AfterRestart('NOT_BACK');

  /// A task a person drove, which waits for the person to open it.
  static const person = AfterRestart('PERSON');

  /// The machine's word.
  final String word;

  /// Whether this build knows the word.
  bool get isKnown => const [held, waiting, back, notBack, person].contains(this);

  @override
  bool operator ==(Object other) => other is AfterRestart && other.word == word;

  @override
  int get hashCode => word.hashCode;
}

/// A lift of a hold the machine refused.
class LiftRefused implements Exception {
  /// Takes why and the machine's refusal.
  const LiftRefused(this.why, this.kind, this.id);

  /// `NotHeld`: the hold named no longer stands. `NotLiftable`: no person lifts a hold of that kind. `NotAllowed`: this
  /// connection may not.
  final String why;

  /// The kind asked for.
  final String kind;

  /// The id asked for.
  final String id;

  /// Whether the hold named no longer stands.
  bool get notHeld => why == 'NotHeld';

  @override
  String toString() => switch (why) {
    'NotHeld' => 'That hold no longer stands.',
    'NotLiftable' => 'A hold of kind $kind is not one a person lets go.',
    _ => 'This machine did not allow it ($why).',
  };
}
