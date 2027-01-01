import 'package:porelo_frontend/client.dart' show RecordedProtection;

import 'link.dart';

/// A question about a blocked connection that ran out with nobody answering it.
class RanOutQuestion {
  /// Keeps what the row says of it.
  const RanOutQuestion({
    required this.id,
    required this.machine,
    required this.task,
    required this.shown,
    this.protection = const RecordedProtection(),
    this.seen = false,
    this.seenAt = '',
  });

  /// Reads one from the settings file, or null for one it cannot read. One an older build kept has no `seenAt`.
  static RanOutQuestion? fromStored(Map<String, dynamic> stored) {
    final (id, machine, task, shown) = (stored['id'], stored['machine'], stored['task'], stored['shown']);
    if (id is! String || machine is! String || task is! String || shown is! String) return null;
    final seenAt = stored['seenAt'];
    return RanOutQuestion(
      id: id,
      machine: machine,
      task: task,
      shown: shown,
      protection: RecordedProtection.fromStored(stored['protection']),
      seen: stored['seen'] == true,
      seenAt: seenAt is String ? seenAt : '',
    );
  }

  /// The machine, the question's identity there and when it ran out: one occurrence. An older build kept the
  /// identity alone, which no occurrence of today matches.
  final String id;

  /// The machine's name.
  final String machine;

  /// The work that asked.
  final String task;

  /// What it asked to reach.
  final String shown;

  /// How the work was protected when its question ran out: it may be gone by now.
  final RecordedProtection protection;

  /// Whether somebody said they have seen it.
  final bool seen;

  /// When somebody said so, ISO-8601; empty where an older build kept it.
  final String seenAt;

  /// The same question, seen at [at].
  RanOutQuestion seenAs(DateTime at) => RanOutQuestion(
    id: id,
    machine: machine,
    task: task,
    shown: shown,
    protection: protection,
    seen: true,
    seenAt: at.toUtc().toIso8601String(),
  );

  /// What the settings file holds of it.
  Map<String, Object> get stored => {
    'id': id,
    'machine': machine,
    'task': task,
    'shown': shown,
    'protection': protection.stored,
    'seen': seen,
    if (seenAt.isNotEmpty) 'seenAt': seenAt,
  };
}

/// What the person has seen, put away or muted, so it does not come back at them.
class AttentionSettings {
  /// Keeps what was seen, saving through [_link].
  AttentionSettings(this._link);

  final SettingsLink _link;

  /// Machines whose silence somebody has seen, until they answer again; and, as `set aside: <its words>`, the notice
  /// of machines set aside, until other machines are set aside.
  Set<String> get seenSilent => Set<String>.unmodifiable(_seenSilent);
  List<String> _seenSilent = const <String>[];

  /// Keeps which silent machines somebody has seen.
  Future<void> setSeenSilent(Set<String> machines) async {
    _seenSilent = machines.toList()..sort();
    _link.notify();
    await _link.write();
  }

  /// The ends of work somebody has opened or put away, each by its machine, its work and when it ended.
  Set<String> get endedPutAway => Set<String>.unmodifiable(_endedPutAway);
  List<String> _endedPutAway = const <String>[];

  /// Keeps which ends of work somebody has opened or put away.
  Future<void> setEndedPutAway(Set<String> ends) async {
    _endedPutAway = ends.toList()..sort();
    _link.notify();
    await _link.write();
  }

  /// Questions that ran out with nobody answering, the seen ones kept so a machine saying one again does not
  /// bring it back.
  List<RanOutQuestion> get ranOut => List<RanOutQuestion>.unmodifiable(_ranOut);
  List<RanOutQuestion> _ranOut = const <RanOutQuestion>[];

  /// Keeps the questions that ran out.
  Future<void> setRanOut(List<RanOutQuestion> questions) async {
    _ranOut = List<RanOutQuestion>.of(questions);
    _link.notify();
    await _link.write();
  }

  /// Projects nobody wants to be told about.
  Future<Set<String>> mutedProjects() async {
    final stored = (await _link.read())['muted'];
    return stored is List ? stored.whereType<String>().toSet() : <String>{};
  }

  /// Remembers which projects are turned off.
  Future<void> rememberMutedProjects(Set<String> projects) async {
    _muted = projects.toList()..sort();
    await _link.write();
  }

  List<String> _muted = const <String>[];

  /// The panel rows of building blocks a notification was raised for, each as its row id and urgency: only those that
  /// still stood when last written, so a row gone is forgotten.
  Set<String> get panelsNotified => Set.unmodifiable(_panelsNotified);
  List<String> _panelsNotified = const <String>[];

  /// The most panel rows kept as notified; the rows standing are far fewer.
  static const mostPanelsNotified = 500;

  /// Keeps [rows] as the panel rows notified, written only where they changed.
  Future<void> rememberPanelsNotified(Set<String> rows) async {
    final kept = (rows.toList()..sort()).take(mostPanelsNotified).toList();
    final same =
        kept.length == _panelsNotified.length && kept.indexed.every((each) => each.$2 == _panelsNotified[each.$1]);
    if (same) return;
    _panelsNotified = kept;
    await _link.write();
  }

  /// Drops the reports seen of the task in [container] on [machine] once it is removed, which went with it.
  Future<void> forgetRemovedTask(String machine, String container) async {
    final seen = _reportsSeen.length;
    _reportsSeen.removeWhere((key, _) => key.$1 == machine && key.$2 == container);
    if (seen != _reportsSeen.length) await _link.write();
  }

  /// The number of the last report the person has seen of each task, by machine, container and the task's run.
  final _reportsSeen = <(String, String, String), int>{};

  /// How many tasks' seen reports are kept: far more than report between two removals of their tasks.
  static const mostTasksWithReports = 500;

  /// The number of the last report of the task [run] in [container] on [machine] the person has seen; 0 for none.
  int reportsSeen(String machine, String container, String run) => _reportsSeen[(machine, container, run)] ?? 0;

  /// Notes that the person has seen the reports of the task [run] in [container] on [machine] up to the number [seq];
  /// a lower number than one seen before changes nothing, and the oldest task's goes past [mostTasksWithReports].
  Future<void> seeReports(String machine, String container, String run, int seq) async {
    if (!_validTaskRun(machine, container, run) || seq < 1) {
      throw ArgumentError('A machine, a container, a run and a report number must be given.');
    }
    // Written before the stored settings were read, it would write over them.
    if (!_link.loaded()) return;
    final key = (machine, container, run);
    final before = _reportsSeen.remove(key) ?? 0;
    _reportsSeen[key] = seq > before ? seq : before;
    while (_reportsSeen.length > mostTasksWithReports) {
      _reportsSeen.remove(_reportsSeen.keys.first);
    }
    if (seq <= before) return;
    _link.notify();
    await _link.write();
  }

  static bool _validTaskRun(String machine, String container, String run) =>
      [machine, container, run].every(_validName) && run.length <= 200;

  static bool _validName(String value) => value.trim().isNotEmpty && !value.contains(RegExp(r'[\x00-\x1f]'));

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    _readReportsSeen(stored);
    final seen = stored['seenSilent'];
    if (seen is List) _seenSilent = seen.whereType<String>().toList();
    final putAway = stored['endedPutAway'];
    if (putAway is List) _endedPutAway = putAway.whereType<String>().toList();
    final ranOut = stored['ranOut'];
    if (ranOut is List) {
      _ranOut = ranOut.whereType<Map<String, dynamic>>().map(RanOutQuestion.fromStored).nonNulls.toList();
    }
    final muted = stored['muted'];
    if (muted is List) _muted = muted.whereType<String>().toList();
    final notified = stored['panelsNotified'];
    if (notified is List) _panelsNotified = notified.whereType<String>().take(mostPanelsNotified).toList();
  }

  void _readReportsSeen(Map<String, Object?> stored) {
    _reportsSeen.clear();
    if (stored['reportsSeen'] case final List<dynamic> seen) {
      for (final value in seen) {
        if (value
            case {
              'machine': final String machine,
              'container': final String container,
              'run': final String run,
              'seen': final int seq,
            }
            when _validTaskRun(machine, container, run) && seq > 0) {
          _reportsSeen[(machine, container, run)] = seq;
        }
      }
      while (_reportsSeen.length > mostTasksWithReports) {
        _reportsSeen.remove(_reportsSeen.keys.first);
      }
    }
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{
    'reportsSeen': [
      for (final MapEntry(key: (machine, container, run), value: seq) in _reportsSeen.entries)
        {'machine': machine, 'container': container, 'run': run, 'seen': seq},
    ],
    'muted': _muted,
    'panelsNotified': _panelsNotified,
    'seenSilent': _seenSilent,
    'endedPutAway': _endedPutAway,
    'ranOut': [for (final each in _ranOut) each.stored],
  };
}
