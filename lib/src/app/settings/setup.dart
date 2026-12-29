import 'dart:io' show FileSystemException;

import 'package:porelo_host/porelo_host.dart' show SecretsFile;

import 'host_up_record.dart';
import 'link.dart';

/// What a machine's setup keeps between runs: the unfinished setup, the servers set up and backup-key requests.
class SetupSettings {
  /// Keeps the setup, saving through [_link].
  SetupSettings(this._link);

  final SettingsLink _link;

  /// Whether [name] can be a user on a Linux machine: what `useradd` accepts by default.
  static bool isUserName(String name) => RegExp(r'^[a-z_][a-z0-9_-]{0,31}$').hasMatch(name);

  /// A machine setup the wizard started and did not finish, as `AddMachine.kept` gives it, or null.
  ///
  /// **Never a password, a passphrase or a token.** Kept so a wizard that was canceled, or
  /// a window that was closed, picks up where it stopped rather than asking everything again.
  Map<String, Object?>? get setupDraft => _setupDraft;
  Map<String, Object?>? _setupDraft;

  /// Keeps [draft] as the unfinished setup, or forgets it when null.
  ///
  /// One that names another run than the draft before is on disk when this ends; where it is not, this throws and the
  /// draft before stands. That run is started next, and nothing else could find it again.
  Future<void> setSetupDraft(Map<String, Object?>? draft) async {
    final before = _setupDraft;
    final run = draft?['run'];
    _setupDraft = draft;
    _link.notify();
    if (run == null || run == before?['run']) return _link.write();
    try {
      await _link.writeSurely();
    } on Exception {
      if (identical(_setupDraft, draft)) {
        _setupDraft = before;
        _link.notify();
      }
      rethrow;
    }
  }

  final _keyRecoveries = <String, Map<String, Object?>>{};

  /// The pending backup-key request kept under [key], or null; never a backup file's place.
  Map<String, Object?>? keyRecovery(String key) => _keyRecoveries[key];

  /// Every key a pending backup-key request is kept under.
  List<String> get keyRecoveryKeys => List.unmodifiable(_keyRecoveries.keys);

  /// Keeps a pending backup-key request, so asking again resumes it under the same request ID.
  Future<void> rememberKeyRecovery(String key, Map<String, Object?> receipt) async {
    _keyRecoveries[key] = Map.unmodifiable(receipt);
    _link.notify();
    await _link.write();
  }

  /// Forgets a finished or never-started backup-key request.
  Future<void> forgetKeyRecovery(String key) async {
    if (_keyRecoveries.remove(key) == null) return;
    _link.notify();
    await _link.write();
  }

  final _installationRuns = <String, String>{};

  /// The installation run started on [machine] and not seen to end, which the window follows again; null where none.
  String? installationRun(String machine) => _installationRuns[machine];

  /// Keeps [run] as the one going on [machine], or forgets it when null.
  Future<void> keepInstallationRun(String machine, String? run) async {
    if (run == null ? _installationRuns.remove(machine) == null : _installationRuns[machine] == run) return;
    if (run != null) _installationRuns[machine] = run;
    _link.notify();
    await _link.write();
  }

  final _hostUps = <String, HostUpRecord>{};

  /// Every kept host setup, keyed by host name.
  Map<String, HostUpRecord> get hostUps => Map.unmodifiable(_hostUps);

  /// The arguments used for the host's last setup, absent when none were kept.
  HostUpRecord? hostUp(String host) => _hostUps[host];

  /// Forgets a kept setup, only once Porelo is off the server or the person takes it off the lists.
  Future<void> forgetHostUp(String host) async {
    final previous = _hostUps.remove(host);
    if (previous == null) return;
    try {
      await _link.write();
      final saved = (await _link.read())['hostUps'];
      if (saved is! Map || saved.containsKey(host)) {
        throw const FileSystemException('Cannot clear the kept machine setup.');
      }
    } on Exception {
      _hostUps[host] = previous;
      rethrow;
    }
    _link.notify();
  }

  /// Persists the setup before a process can change a server this window would otherwise know nothing of.
  Future<void> rememberHostUp(String host, HostUpRecord record) async {
    host = record.host ?? host;
    SecretsFile.checkHost(host);
    if (host.isEmpty || host.contains('\x00') || HostUpRecord.fromStored(record.stored) == null) {
      throw ArgumentError('A machine and a complete machine setup record are required.');
    }
    final previous = _hostUps[host];
    _hostUps[host] = record;
    try {
      await _link.write();
      final saved = (await _link.read())['hostUps'];
      final savedRecord = saved is Map ? saved[host] : null;
      if (savedRecord is! Map || !sameStored(savedRecord, record.stored)) {
        throw const FileSystemException('Cannot keep the machine setup in the interface settings.');
      }
    } on Exception {
      if (previous == null) {
        _hostUps.remove(host);
      } else {
        _hostUps[host] = previous;
      }
      rethrow;
    }
    _link.notify();
  }

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    final draft = stored['setupDraft'];
    if (draft is Map) _setupDraft = <String, Object?>{for (final e in draft.entries) '${e.key}': e.value};
    _keyRecoveries.clear();
    if (stored['keyRecoveries'] case final Map<String, Object?> receipts) {
      for (final MapEntry(:key, :value) in receipts.entries) {
        // Each receipt is read field by field where it is used; here only its JSON shape is kept.
        if (value is Map<String, Object?>) _keyRecoveries[key] = Map.unmodifiable(value);
      }
    }
    _installationRuns.clear();
    if (stored['installationRuns'] case final Map<String, Object?> runs) {
      for (final MapEntry(:key, :value) in runs.entries) {
        // A run's name is what the entry printed: kept only where it is one plain word, as `follow` takes it.
        if (value is String && RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$').hasMatch(value)) {
          _installationRuns[key] = value;
        }
      }
    }
    _hostUps.clear();
    final hostUps = stored['hostUps'];
    if (hostUps is Map) {
      for (final entry in hostUps.entries) {
        final key = entry.key;
        final record = HostUpRecord.fromStored(entry.value);
        if (key is! String || record == null) continue;
        try {
          SecretsFile.checkHost(record.host ?? key);
        } on Exception {
          continue;
        }
        _hostUps[key] = record;
      }
    }
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{
    'setupDraft': _setupDraft,
    'hostUps': {for (final entry in _hostUps.entries) entry.key: entry.value.stored},
    'keyRecoveries': {for (final entry in _keyRecoveries.entries) entry.key: entry.value},
    'installationRuns': Map<String, String>.of(_installationRuns),
  };
}
