import 'tasks.dart';
import 'wire.dart';

/// One host a project's work may reach, and what granted it.
class EgressHost {
  /// The host.
  final String host;

  /// What granted it: `agent <name>`, `provider <name>`, `set <name>`, `project` or `upstream`.
  ///
  /// **The first grant wins**, so a host in both a set and an agent's list is reported as the
  /// agent's — which is why the order it arrives in is meaningful and must not be sorted away.
  final String origin;

  /// Constructor taking the host and its origin.
  const EgressHost({required this.host, required this.origin});

  /// Reads one from a reply.
  factory EgressHost.from(Map<String, dynamic> map) =>
      EgressHost(host: wireString(map, 'host'), origin: wireString(map, 'origin'));
}

/// A curated set of destinations, installed on the machine.
class EgressSet {
  /// What a project writes in its `egress.sets`, and what `SetEgress` takes.
  final String name;

  /// Human-readable name, for a listing.
  final String label;

  /// The hosts it grants, in the order the file declares them.
  ///
  /// Shown, because a set exists so nobody authors host lists by hand, and that only works if the
  /// name can be seen through.
  final List<String> domains;

  /// Constructor taking every field.
  const EgressSet({required this.name, required this.label, required this.domains});

  /// Reads one from a reply.
  factory EgressSet.from(Map<String, dynamic> map) =>
      EgressSet(name: wireString(map, 'name'), label: wireString(map, 'label'), domains: wireStrings(map, 'domains'));
}

/// What a change to a project's egress did, or would do.
///
/// **Every refusal is an outcome, not an exception.** Not a Dart enum, by the rule that already
/// covers [Outcome]: a value added later must render rather than throw.
class EgressOutcome {
  /// Constructor taking the name as the contract spells it.
  const EgressOutcome(this.name);

  /// The value as it came.
  final String name;

  /// Applied and written to the project file.
  static const changed = EgressOutcome('CHANGED');

  /// What it would do. Nothing was written, because `dryRun` was set.
  static const previewed = EgressOutcome('PREVIEWED');

  /// The file already said that.
  static const noChange = EgressOutcome('NO_CHANGE');

  /// A named set is not installed here, so the file would name nothing real.
  static const noSuchSet = EgressOutcome('NO_SUCH_SET');

  /// An offline project declares no egress at all.
  static const refusedByClass = EgressOutcome('REFUSED_BY_CLASS');

  /// The project file could not be read.
  static const unreadable = EgressOutcome('UNREADABLE');

  /// The change was right and the file could not be written — `opens` and `closes` still say what
  /// it would have done.
  static const notWritten = EgressOutcome('NOT_WRITTEN');

  /// The values this build knows.
  static const known = <EgressOutcome>[changed, previewed, noChange, noSuchSet, refusedByClass, unreadable, notWritten];

  /// Whether this build knows what it means.
  bool get recognized => known.any((value) => value.name == name);

  /// Whether anything was actually written.
  bool get wrote => name == 'CHANGED';

  /// Words for a person, unrecognized values included.
  String get label {
    final words = name.toLowerCase().split('_').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return name;
    words[0] = words.first[0].toUpperCase() + words.first.substring(1);
    return words.join(' ');
  }

  @override
  bool operator ==(Object other) => other is EgressOutcome && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// What a change to a project's egress did, and what it opened and closed.
class EgressChange {
  /// What happened.
  final EgressOutcome outcome;

  /// Hosts the change opens, in the order the sources granted them. **Never sorted.**
  final List<EgressHost> opens;

  /// Hosts it closes, in the same order.
  final List<EgressHost> closes;

  /// A sentence to show prominently, and usually empty.
  ///
  /// Filled only when *this* change makes a forge reachable for a guarded project, and not
  /// repeated on later edits — a warning shown when nothing changed is one people learn to skip.
  final String cost;

  /// Why, in words, for an outcome that needs one.
  final String detail;

  /// Constructor taking every field.
  const EgressChange({
    required this.outcome,
    required this.opens,
    required this.closes,
    required this.cost,
    required this.detail,
  });

  /// Reads one from a reply.
  factory EgressChange.from(Map<String, dynamic> map) => EgressChange(
    outcome: EgressOutcome(wireString(map, 'outcome')),
    opens: wireList(map, 'opens').map(EgressHost.from).toList(),
    closes: wireList(map, 'closes').map(EgressHost.from).toList(),
    cost: wireString(map, 'cost'),
    detail: wireString(map, 'detail'),
  );
}

/// How far a widening goes.
///
/// **Sent, never received**, which is why this is a Dart enum where [WidenOutcome] is not: the
/// tolerance rule is about values arriving from a backend newer than this build, and nothing
/// arrives here. There is no default and the daemon will not pick one — `ScopeRequired` is the
/// answer to omitting it — because "this run needs it" and "this project needs it" are different
/// intentions and a silent default would make one of them for somebody.
enum Scope {
  /// This run only. **It does not outlive the run**: a resumed task rebuilds its ruleset and its
  /// resolver from what is on disk, and a run-only grant is not on disk.
  run('RUN'),

  /// This run and the project file, so the next task starts with it too.
  runAndProject('RUN_AND_PROJECT');

  const Scope(this.wire);

  /// The value as the contract spells it.
  final String wire;
}

/// What widening a running task did, or would do.
///
/// Not a Dart enum, by the rule that already covers [Outcome] and [EgressOutcome]: a value added
/// later must render rather than throw.
class WidenOutcome {
  /// Constructor taking the name as the contract spells it.
  const WidenOutcome(this.name);

  /// The value as it came.
  final String name;

  /// The running task can reach it now.
  static const widened = WidenOutcome('WIDENED');

  /// It was taken back from the running task.
  ///
  /// **The same type serves both directions**, which is the contract's choice and a good one: the
  /// refusals are identical, so a screen that handled one and not the other would be handling
  /// half of a shared vocabulary.
  static const narrowed = WidenOutcome('NARROWED');

  /// What it would grant. Nothing was changed, because `dryRun` was set.
  static const previewed = WidenOutcome('PREVIEWED');

  /// It could already reach all of that.
  static const noChange = WidenOutcome('NO_CHANGE');

  /// There is no running container to widen.
  static const notRunning = WidenOutcome('NOT_RUNNING');

  /// An offline project's tasks reach nothing, and this is not a way around that.
  static const refusedByClass = WidenOutcome('REFUSED_BY_CLASS');

  /// **The run was widened and the file was not**, because nothing knows where the file is.
  static const noProjectFile = WidenOutcome('NO_PROJECT_FILE');

  /// It did not work, and [Widened.detail] says what happened.
  static const failed = WidenOutcome('FAILED');

  /// **The name is refused on purpose** — by the agent, the project or a repository — so the
  /// resolver would not honour a widening; [Widened.detail] names it and who refuses it.
  static const refusedName = WidenOutcome('REFUSED_NAME');

  /// The values this build knows.
  static const known = <WidenOutcome>[
    widened,
    narrowed,
    previewed,
    noChange,
    notRunning,
    refusedByClass,
    noProjectFile,
    failed,
    refusedName,
  ];

  /// Whether this build knows what it means.
  bool get recognized => known.any((value) => value.name == name);

  /// Whether the change reached the running task.
  ///
  /// `NO_PROJECT_FILE` counts. It is a **partial success**: the run was changed and only the file
  /// was not written. Reading it as a failure tells somebody the task still cannot reach the host
  /// when it can, which is the wrong direction to be wrong in.
  bool get reached => name == 'WIDENED' || name == 'NARROWED' || name == 'NO_PROJECT_FILE';

  /// Whether anything is left to put right.
  ///
  /// `NO_PROJECT_FILE` is not one: nothing broke, and there is nothing to retry.
  bool get failedOutright =>
      name == 'NOT_RUNNING' || name == 'REFUSED_BY_CLASS' || name == 'REFUSED_NAME' || name == 'FAILED';

  /// Words for a person, unrecognized values included.
  String get label {
    final words = name.toLowerCase().split('_').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return name;
    words[0] = words.first[0].toUpperCase() + words.first.substring(1);
    return words.join(' ');
  }

  @override
  bool operator ==(Object other) => other is WidenOutcome && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// What widening a running task granted, and how far it went.
class Widened {
  /// What happened.
  final WidenOutcome outcome;

  /// The names it grants, in the order they were asked for. **Never sorted**, and names rather
  /// than addresses: a grant covers what is under it.
  final List<String> opens;

  /// Whether the project file was written too, so the next task starts with it.
  ///
  /// Read this rather than the scope that was asked for: asking for `RUN_AND_PROJECT` and getting
  /// `false` is exactly what `NO_PROJECT_FILE` means.
  final bool persisted;

  /// Why, in words, for an outcome that needs one.
  final String detail;

  /// Constructor taking every field.
  const Widened({required this.outcome, required this.opens, required this.persisted, required this.detail});

  /// Reads one from a reply.
  factory Widened.from(Map<String, dynamic> map) => Widened(
    outcome: WidenOutcome(wireString(map, 'outcome')),
    opens: (map['opens'] is List) ? (map['opens']! as List).whereType<String>().toList() : const <String>[],
    persisted: map['persisted'] == true,
    detail: wireString(map, 'detail'),
  );
}

/// What changing enforcement on a running task did.
///
/// **This never opens a destination by itself.** The ruleset is loaded throughout; what changes is
/// whether a blocked connection produces a question. And it undoes nothing: turning enforcement
/// off does not recall a connection that was already refused — the packet was dropped and nothing
/// retries it — and turning it back on does not recall anything waved through while it was off.
class ClearanceSet {
  /// `CHANGED`, `UNCHANGED`, `PREVIEWED`, `NO_SUCH_TASK`, `NOT_RUNNING`, `UNKNOWN_MODE`,
  /// `NOT_RECORDED` or `FAILED`.
  final String outcome;

  /// The mode before. Empty for a task started before this was recorded.
  final String was;

  /// The mode after. Empty when nothing changed.
  final String now;

  /// Why, in words, for an outcome that needs one.
  final String detail;

  /// Constructor taking every field.
  const ClearanceSet({required this.outcome, required this.was, required this.now, required this.detail});

  /// Reads one from a reply.
  factory ClearanceSet.from(Map<String, dynamic> map) => ClearanceSet(
    outcome: wireString(map, 'outcome'),
    was: wireString(map, 'was'),
    now: wireString(map, 'now'),
    detail: wireString(map, 'detail'),
  );

  /// Whether the task is in the mode that was asked for.
  ///
  /// **`UNCHANGED` counts.** It was already in that mode and nothing was restarted — a different
  /// sentence from a change that happened, and not a failure.
  bool get settled => outcome == 'CHANGED' || outcome == 'UNCHANGED';

  /// Whether anything actually moved.
  bool get moved => outcome == 'CHANGED';
}

/// What taking names back from a running task did, and how far it went.
///
/// **It stops new connections and not the ones already running.** The name stops resolving and its
/// recorded addresses come out of the firewall, so nothing new can be reached — but the ruleset
/// accepts established traffic without consulting the set again, so a transfer in progress runs to
/// its end. Nothing may render this as *"the host is now unreachable"*: it is not, yet. Stopping a
/// transfer is what stopping the task does.
class Narrowed {
  /// What happened. The same values as widening, because it is the same kind of change.
  final WidenOutcome outcome;

  /// Names taken back, in the order they were asked for.
  final List<String> closes;

  /// How many addresses came out of the firewall.
  ///
  /// **Zero with a non-empty [closes] is a real state**, not a failure: the name was granted and
  /// the container never reached it, so nothing was in the set to remove.
  ///
  /// These are the addresses recorded when each grant was applied, **never the answer to
  /// resolving the name again now** — a CDN answers the daemon and the container differently, and
  /// the ones that differ are exactly the ones that would be left open.
  final int addresses;

  /// Whether the project file was changed as well.
  final bool persisted;

  /// Why it was refused or what went wrong. Empty otherwise.
  final String detail;

  /// Constructor taking every field.
  const Narrowed({
    required this.outcome,
    required this.closes,
    required this.addresses,
    required this.persisted,
    required this.detail,
  });

  /// Reads one from a reply.
  factory Narrowed.from(Map<String, dynamic> map) => Narrowed(
    outcome: WidenOutcome(wireString(map, 'outcome')),
    closes: wireStrings(map, 'closes'),
    addresses: wireInt(map, 'addresses'),
    persisted: map['persisted'] == true,
    detail: wireString(map, 'detail'),
  );
}

/// A setting a repository's `porelo.yml` took away from what its project sets, and what took it away.
class RemovedSetting {
  /// Where, as a dotted path, with the entry where one entry of a list went: `egress.domains: repo.example.org`.
  final String key;

  /// What removed it, as the machine names it: `porelo.yml of x`.
  final String by;

  /// Constructor taking every field.
  const RemovedSetting({required this.key, this.by = ''});

  /// Reads one from a reply.
  factory RemovedSetting.from(Map<String, dynamic> map) =>
      RemovedSetting(key: wireString(map, 'key'), by: wireString(map, 'by'));

  /// Reads a list of them, none where there is no list.
  static List<RemovedSetting> list(Object? value) => value is List
      ? value.whereType<Map<String, dynamic>>().map(RemovedSetting.from).toList()
      : const <RemovedSetting>[];
}

/// A connection a task tried to make and was stopped for.
///
/// The task is blocked while this goes unanswered and the watcher gives up on its own timeout, so
/// this is the one place where interface latency costs something real.
class Prompt {
  /// Container name, for routing the answer back.
  final String task;

  /// Pass this back unchanged when deciding. **Never rebuild it** - it is derived, and a client
  /// that got the derivation wrong would answer a prompt that does not exist.
  final String key;

  /// Host or address the task asked for.
  final String destination;

  /// `tcp` or `udp`.
  final String protocol;

  /// Port, or zero when there is none.
  final int port;

  /// When it was blocked, ISO-8601.
  final String at;

  /// Where in the ruleset it was stopped. Empty on an event carrying a [verdict] — nothing
  /// decided it a second time.
  final String prefix;

  /// Absent while the question is open; `allow`, `deny` or `timeout` once it is settled.
  ///
  /// A plain string on purpose. The contract declares it as one rather than as an enumeration,
  /// and a closed Dart enum is exactly how the tolerance rule gets broken.
  final String? verdict;

  /// When it runs out, ISO-8601, measured from when it was asked. `""` is one that never runs out;
  /// null is a daemon older than the field, which says nothing either way.
  final String? deadline;

  /// Constructor taking every field.
  const Prompt({
    required this.task,
    required this.key,
    required this.destination,
    required this.protocol,
    required this.port,
    required this.at,
    required this.prefix,
    this.verdict,
    this.deadline,
    this.missed = 0,
  });

  /// How many questions the machine dropped before this reply, because the stream was read too
  /// slowly. A dropped question is not asked again, so a person has to be told some may wait unseen.
  final int missed;

  /// Reads one from a reply.
  factory Prompt.from(Map<String, dynamic> map) => Prompt(
    task: wireString(map, 'task'),
    key: wireString(map, 'key'),
    destination: wireString(map, 'destination'),
    protocol: wireString(map, 'protocol'),
    port: wireInt(map, 'port'),
    at: wireString(map, 'at'),
    prefix: wireString(map, 'prefix'),
    // Genuinely absent rather than empty, which is the difference between an open question
    // and one that was settled by something this build has never heard of.
    verdict: map['verdict'] is String ? map['verdict'] as String : null,
    // Not `wireOptional`: absent and empty are different answers here.
    deadline: map['deadline'] is String ? map['deadline'] as String : null,
    missed: wireInt(map, 'missed'),
  );

  /// When it runs out, or null when nothing says or it never does.
  DateTime? get expiresAt => deadline == null || deadline!.isEmpty ? null : DateTime.tryParse(deadline!);

  /// Whether the daemon said this one never runs out, as opposed to saying nothing.
  bool get neverRunsOut => deadline != null && deadline!.isEmpty;

  /// Destination as it should be shown: with the port, unless there is none.
  String get shown => port == 0 ? destination : '$destination:$port';

  /// Whether this event is an answer rather than a question.
  bool get settled => verdict != null;

  /// Whether it ran out rather than being answered.
  ///
  /// The only way to learn that: nothing asks about an expired prompt again, so a question that
  /// simply stops arriving is otherwise indistinguishable from one still waiting for its
  /// operator. `Decide` still works on one, and still takes effect.
  bool get expired => verdict == 'timeout';

  /// What identifies one prompt across the question and the answer to it.
  ///
  /// `task` and `key`, and nothing else. The answer arrives as the same destination a second
  /// time, so anything that keyed on a field which differs between the two — [at] carries the
  /// block time on one and the decision time on the other, [prefix] is empty on the answer —
  /// would show every blocked destination twice.
  String get identity => '$task/$key';
}
