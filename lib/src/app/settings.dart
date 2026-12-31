import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier, ValueListenable;

import 'desk.dart';
import 'machines.dart';
import 'homeserver_ports.dart';
import 'settings/attention.dart';
import 'settings/forges.dart';
import 'settings/host_up_record.dart';
import 'settings/limits.dart';
import 'settings/link.dart';
import 'settings/look.dart';
import 'settings/machines.dart';
import 'settings/messages.dart';
import 'settings/pushes.dart';
import 'settings/setup.dart';
import '../telemetry/telemetry.dart' show TraceChoice;
import 'window_log.dart' show LogLevel;

export 'settings/attention.dart' show RanOutQuestion;
export 'settings/host_up_record.dart';
export 'settings/look.dart' show Appearance;
export 'settings/setup_identity.dart';

/// Where the interface's own preferences live.
///
/// Deliberately a file this application writes itself rather than a preferences plugin: the
/// only thing being stored is which theme somebody picked, and a plugin would add platform
/// code, a registrant entry and a mock to every widget test that touches the shell.
abstract class SettingsStore {
  /// Reads what was stored, or an empty map when nothing has been.
  Future<Map<String, Object?>> read();

  /// Replaces what is stored.
  Future<void> write(Map<String, Object?> values);
}

/// A store that can say whether a write reached the disk.
abstract interface class SurelyWritten {
  /// Replaces what is stored, or throws.
  Future<void> writeSurely(Map<String, Object?> values);
}

/// The store used by the application: one JSON file under the user's config directory.
class FileSettingsStore implements SettingsStore, SurelyWritten {
  /// Constructor, optionally pointed at another file for tests.
  FileSettingsStore({File? file}) : _file = file ?? defaultFile();

  final File _file;

  /// Where it is kept unless told otherwise, read from [environment] or this process's.
  /// On Linux and macOS `$XDG_CONFIG_HOME/porelo/frontend.json`, on Windows `%APPDATA%\porelo\frontend.json`, beside
  /// what else Porelo keeps of its configuration. [operatingSystem] is `Platform.operatingSystem`'s word.
  static File defaultFile([Map<String, String>? environment, String? operatingSystem]) {
    final here = Desk.of(operatingSystem ?? Platform.operatingSystem, environment ?? Platform.environment);
    return File(here.join(<String>[here.configuration, 'frontend.json']));
  }

  @override
  Future<Map<String, Object?>> read() async {
    // A missing or unreadable file is somebody's first run, not a failure worth reporting:
    // the interface has to open either way.
    try {
      if (!await _file.exists()) return const {};
      final decoded = jsonDecode(await _file.readAsString());
      return decoded is Map<String, Object?> ? decoded : const {};
    } on Exception {
      return const {};
    }
  }

  /// Puts a file from before the organization model aside, and answers whether it did, so that a person is told once.
  ///
  /// That file is one that holds settings and no [settingsForm]. It is renamed to `frontend.json.dropped`, never deleted
  /// and never migrated, and a file holding only the mark takes its place, so that a second start finds nothing to say.
  /// No file is a first run, and an unreadable one is read as empty as ever: neither is an old form. Where the rename
  /// fails nothing is said, and the next start tries again.
  Future<bool> dropOldForm() async {
    final Object? decoded;
    try {
      if (!await _file.exists()) return false;
      decoded = jsonDecode(await _file.readAsString());
    } on Exception {
      return false;
    }
    if (decoded is! Map<String, Object?> || decoded.isEmpty || decoded['form'] == settingsForm) return false;
    try {
      await _file.rename('${_file.path}.dropped');
    } on FileSystemException {
      return false;
    }
    await write({'form': settingsForm});
    return true;
  }

  /// Replaces what is stored, in one step and readable by nobody else.
  ///
  /// **Written beside it and renamed over it.** A write in place is not one step: a crash or a
  /// power cut halfway through leaves truncated JSON, which the read below cannot tell from a
  /// first run — so the answer to "why are my machines gone" would be a file that says nothing
  /// about what happened to it. A rename within a directory is atomic: either the old file or the
  /// whole new one.
  ///
  /// Owner-only, because it names the machines somebody watches and the accounts they log in as.
  /// Not secrets, and not everybody's business either.
  @override
  Future<void> write(Map<String, Object?> values) async {
    try {
      await writeSurely(values);
    } on Exception {
      // Losing a theme choice is not worth interrupting anybody over.
    }
  }

  @override
  Future<void> writeSurely(Map<String, Object?> values) async {
    await _file.parent.create(recursive: true);
    final beside = File('${_file.path}.writing');
    await beside.writeAsString(jsonEncode(values), flush: true);
    // Before the rename, so the file is never briefly readable by others under its real name.
    await desk.keepPrivate(beside.path);
    await beside.rename(_file.path);
  }
}

/// A store that keeps values in memory, for tests that restart the interface.
class MemorySettingsStore implements SettingsStore {
  /// Constructor, optionally starting from values as if written by an earlier run.
  MemorySettingsStore([Map<String, Object?> initial = const {}]) : _values = Map<String, Object?>.of(initial);

  Map<String, Object?> _values;

  @override
  Future<Map<String, Object?>> read() async => Map<String, Object?>.of(_values);

  @override
  Future<void> write(Map<String, Object?> values) async => _values = Map<String, Object?>.of(values);
}

/// The form of the settings file, written in it as `form`: settings without it are from before the organization model.
const settingsForm = 2;

/// What a person is told, once, when their saved settings were dropped.
const settingsDroppedWords =
    'Your saved settings came from before Porelo organizations, so Porelo started afresh; the old file is kept as frontend.json.dropped.';

/// What the person chose about how the interface looks and works, kept in one file by the parts under `settings/`.
class Settings extends ChangeNotifier {
  /// Constructor taking where the choices are kept.
  Settings(this._store);

  final SettingsStore _store;

  late final _link = SettingsLink(
    write: _write,
    writeSurely: () => _write(surely: true),
    notify: notifyListeners,
    read: _store.read,
    loaded: () => _loaded,
  );
  late final _look = LookSettings(_link);
  late final _limits = LimitSettings(_link);
  late final _setup = SetupSettings(_link);
  late final _machines = MachineSettings(_link);
  late final _messages = MessageSettings(_link);
  late final _pushes = PushSettings(_link);
  late final _attention = AttentionSettings(_link);
  late final _forges = ForgeSettings(_link);

  /// The checked page and folds of the navigation tree.
  Map<String, Object?> get shellNavigation => _look.shellNavigation;

  /// Keeps navigation separately from the selected task and project.
  Future<void> rememberShellNavigation(Map<String, Object?> value) => _look.rememberShellNavigation(value);

  final _blocks = <String, Map<String, String>>{};

  /// What the building block [block] kept under [key], or null.
  String? blockValue(String block, String key) => switch (_blocksPending[(block, key)]) {
    (_, final value) => value,
    null => _blocks[block]?[key],
  };

  /// The values being written, the latest of each key.
  final _blocksPending = <(String, String), (Object, String?)>{};

  /// Keeps [value] for [block] under [key], null removing it. Ends once it is on disk; where it is not, throws and holds
  /// what was held before.
  Future<void> keepBlockValue(String block, String key, String? value) async {
    final mine = (block, key);
    final token = Object();
    _blocksPending[mine] = (token, value);
    try {
      await _queued(() async {
        final kept = {for (final each in _blocks.entries) each.key: Map.of(each.value)};
        value == null ? kept[block]?.remove(key) : (kept[block] ??= <String, String>{})[key] = value;
        await _writeKnown(_known, blocks: kept, surely: true);
        // Held only now that it is on disk, so a write of anything else never carries a value that was not kept.
        _blocks
          ..clear()
          ..addAll(kept);
      });
    } finally {
      // A later value of the same key, asked for meanwhile, stands.
      if (_blocksPending[mine]?.$1 == token) _blocksPending.remove(mine);
    }
  }

  /// How much the window's log and its blocks' hold, INFO where none was chosen; a change counts from the next
  /// entry, without a restart.
  ValueListenable<LogLevel> get logLevel => _look.logLevel;

  /// Chooses how much the logs hold and remembers it for the next run.
  Future<void> setLogLevel(LogLevel level) => _look.setLogLevel(level);

  /// Whether traces are sent, automatic where nothing was chosen; a change counts at once, without a restart.
  ValueListenable<TraceChoice> get traces => _look.traces;

  /// Chooses whether traces are sent and remembers it for the next run.
  Future<void> setTraces(TraceChoice choice) => _look.setTraces(choice);

  /// Light, dark, or whatever the desktop says.
  Appearance get appearance => _look.appearance;

  /// Chooses an appearance and remembers it for the next run.
  Future<void> setAppearance(Appearance appearance) => _look.setAppearance(appearance);

  /// Whether the window covers the addresses of servers, SSH keys and fingerprints.
  bool get hideAddresses => _look.hideAddresses;

  /// Chooses whether they are covered and remembers it for the next run.
  Future<void> setHideAddresses({required bool hide}) => _look.setHideAddresses(hide: hide);

  /// The sizes a person moves through for the text of the terminals they work in.
  static const terminalTextSizes = LookSettings.terminalTextSizes;

  /// How large the terminals a person works in draw their text.
  int get terminalText => _look.terminalText;

  /// Draws the terminals' text one step larger, up to the last step.
  Future<void> terminalTextLarger() => _look.terminalTextLarger();

  /// Draws the terminals' text one step smaller, down to the first step.
  Future<void> terminalTextSmaller() => _look.terminalTextSmaller();

  /// The zoom steps a person moves through, in percent, as a browser offers them.
  static const zoomSteps = LookSettings.zoomSteps;

  /// How large the window draws everything, text and icons alike, in percent of its usual size.
  int get zoomPercent => _look.zoomPercent;

  /// Draws everything one step larger, up to the last step.
  Future<void> zoomIn() => _look.zoomIn();

  /// Draws everything one step smaller, down to the first step.
  Future<void> zoomOut() => _look.zoomOut();

  /// Draws everything at its usual size again.
  Future<void> zoomReset() => _look.zoomReset();

  /// How often every machine is asked again on its own, in seconds. Zero asks only when told.
  int get refreshSeconds => _limits.refreshSeconds;

  /// Sets how often every machine is asked again, and keeps it for the next run.
  Future<void> setRefreshSeconds(int seconds) => _limits.setRefreshSeconds(seconds);

  /// How long resolved attention rows remain readable, in minutes; zero removes them immediately.
  int get keepResolvedMinutes => _limits.keepResolvedMinutes;

  /// Keeps the retention choice without persisting the rows themselves.
  Future<void> setKeepResolvedMinutes(int minutes) => _limits.setKeepResolvedMinutes(minutes);

  /// How many connections wait ready for each service, on Windows alone.
  int get readyRelays => _limits.readyRelays;

  /// Sets how many connections wait ready, 0 to 4, at once and for the next run; any other number is refused.
  Future<void> setReadyRelays(int count) => _limits.setReadyRelays(count);

  /// Whether [name] can be a user on a Linux machine: what `useradd` accepts by default.
  static bool isUserName(String name) => SetupSettings.isUserName(name);

  /// A machine setup the wizard started and did not finish, as `AddMachine.kept` gives it, or null.
  Map<String, Object?>? get setupDraft => _setup.setupDraft;

  /// Keeps [draft] as the unfinished setup, or forgets it when null. Throws where it names a new run and is not on disk.
  Future<void> setSetupDraft(Map<String, Object?>? draft) => _setup.setSetupDraft(draft);

  /// Reads what an earlier run stored. Safe to call before the first frame.
  Future<void> load() async {
    final stored = await _store.read();
    _look.load(stored);
    _blocks.clear();
    if (stored['blocks'] case final Map<dynamic, dynamic> blocks) {
      for (final MapEntry(key: block, value: values) in blocks.entries) {
        if (block is! String || values is! Map) continue;
        _blocks[block] = {
          for (final MapEntry(:key, :value) in values.entries)
            if (key is String && value is String) key: value,
        };
      }
    }
    _limits.load(stored);
    _messages.load(stored);
    _pushes.load(stored);
    _attention.load(stored);
    _setup.load(stored);
    _forges.load(stored);
    _machines.load(stored);
    _loaded = true;
    notifyListeners();
  }

  /// Whether [load] has read what an earlier run stored: before, a mark written would replace every stored one.
  bool get loaded => _loaded;
  bool _loaded = false;

  /// The name the person goes by in the chats of [machine], or null where it is not known yet.
  String? chatName(String machine) => _messages.chatName(machine);

  /// Keeps [name] for [machine], once the machine let it in; null forgets it.
  Future<void> rememberChatName(String machine, String? name) => _messages.rememberChatName(machine, name);

  /// The last confirmed branch for this machine, project, repository and task.
  String? lastForwardedBranch(String machine, String project, String repository, String task) =>
      _pushes.lastForwardedBranch(machine, project, repository, task);

  /// Keeps a branch only after the daemon confirms that this task's push was forwarded.
  Future<void> rememberForwardedBranch(String machine, String project, String repository, String task, String branch) =>
      _pushes.rememberForwardedBranch(machine, project, repository, task, branch);

  /// The command a person runs in a waiting push's trial container on [machine] for [project], one argument per
  /// element; null where none is kept. Never a shell line: each element is one argument, whatever it holds.
  List<String>? trialCommand(String machine, String project) => _pushes.trialCommand(machine, project);

  /// Keeps [command] as the trial command for [machine] and [project], or forgets it where it is null or empty.
  Future<void> setTrialCommand(String machine, String project, List<String>? command) =>
      _pushes.setTrialCommand(machine, project, command);

  /// Drops the reports seen of the task in [container] on [machine] once it is removed, which went with it.
  Future<void> forgetRemovedTask(String machine, String container) => _attention.forgetRemovedTask(machine, container);

  /// How many tasks' seen reports are kept: far more than report between two removals of their tasks.
  static const mostTasksWithReports = AttentionSettings.mostTasksWithReports;

  /// The number of the last report of the task [run] in [container] on [machine] the person has seen; 0 for none.
  int reportsSeen(String machine, String container, String run) => _attention.reportsSeen(machine, container, run);

  /// Notes that the person has seen the reports of the task [run] in [container] on [machine] up to the number [seq];
  /// a lower number than one seen before changes nothing, and the oldest task's goes past [mostTasksWithReports].
  Future<void> seeReports(String machine, String container, String run, int seq) =>
      _attention.seeReports(machine, container, run, seq);

  /// Where the person's `secrets.kdbx` lies on this desktop, or null before it is chosen. Only its path is kept.
  String? get secretsFile => _forges.secretsFile;

  /// Keeps where the secrets file lies, never anything of what it holds.
  Future<void> rememberSecretsFile(String? file) => _forges.rememberSecretsFile(file);

  /// The pending backup-key request kept under [key], or null; never a backup file's place.
  Map<String, Object?>? keyRecovery(String key) => _setup.keyRecovery(key);

  /// Every key a pending backup-key request is kept under.
  List<String> get keyRecoveryKeys => _setup.keyRecoveryKeys;

  /// Keeps a pending backup-key request, so asking again resumes it under the same request ID.
  Future<void> rememberKeyRecovery(String key, Map<String, Object?> receipt) =>
      _setup.rememberKeyRecovery(key, receipt);

  /// Forgets a finished or never-started backup-key request.
  Future<void> forgetKeyRecovery(String key) => _setup.forgetKeyRecovery(key);

  /// The installation run going on [machine], which the window follows again; null where none.
  String? installationRun(String machine) => _setup.installationRun(machine);

  /// Keeps [run] as the one going on [machine], or forgets it when null.
  Future<void> keepInstallationRun(String machine, String? run) => _setup.keepInstallationRun(machine, run);

  /// Every kept host setup, keyed by host name.
  Map<String, HostUpRecord> get hostUps => _setup.hostUps;

  /// The arguments used for the host's last setup, absent when none were kept.
  HostUpRecord? hostUp(String host) => _setup.hostUp(host);

  /// Forgets a kept setup, only once Porelo is off the server or the person takes it off the lists.
  Future<void> forgetHostUp(String host) => _setup.forgetHostUp(host);

  /// Persists the setup before a process can change a server this window would otherwise know nothing of.
  Future<void> rememberHostUp(String host, HostUpRecord record) => _setup.rememberHostUp(host, record);

  /// The locally synced Tresorit folder chosen for this project.
  String? tresorFolder(String project) => _forges.tresorFolder(project);

  /// Keeps a folder in the interface's own settings, never the project file.
  Future<void> rememberTresorFolder(String project, String? folder) => _forges.rememberTresorFolder(project, folder);

  /// The machines an earlier run was watching.
  Future<List<Machine>> machines() => _machines.machines();

  /// Whether [machines] has read the stored machines, so [machinesSetAside] is whole.
  bool get machinesRead => _machines.machinesRead;

  /// The names of stored machines that did not read at the last [machines], kept in the file unread; empty for one
  /// without a name.
  List<String> get machinesSetAside => _machines.machinesSetAside;

  /// Whether the last [machines] read a card an older build saved, so the list is saved again in today's form.
  bool get olderMachines => _machines.olderMachines;

  /// The stored machine list's version as the file writes it, when it is not the one this window reads, else null.
  String? get machinesOfUnknownVersion => _machines.machinesOfUnknownVersion;

  /// Where somebody was when the interface last closed.
  Future<Map<String, String>> whereYouWere() => _look.whereYouWere();

  /// Remembers where somebody is, for the next run.
  Future<void> rememberWhereYouWere(Map<String, String> place) => _look.rememberWhereYouWere(place);

  /// Projects nobody wants to be told about.
  Future<Set<String>> mutedProjects() => _attention.mutedProjects();

  /// Remembers which projects are turned off.
  Future<void> rememberMutedProjects(Set<String> projects) => _attention.rememberMutedProjects(projects);

  /// The panel rows of building blocks already notified and still standing when last written.
  Set<String> get panelsNotified => _attention.panelsNotified;

  /// Keeps [rows] as the panel rows notified.
  Future<void> rememberPanelsNotified(Set<String> rows) => _attention.rememberPanelsNotified(rows);

  /// Local homeserver port selection shared by the card transport and plan chats.
  HomeserverPorts get homeserverPorts => _homeserverPorts ??= HomeserverPorts(this);
  HomeserverPorts? _homeserverPorts;

  @override
  void dispose() {
    _homeserverPorts?.dispose();
    super.dispose();
  }

  /// The homeservers kept forwarded while the window runs and raised again when it starts, one for each machine.
  List<({String machine, int port, int? here})> get homeservers => _machines.homeservers;

  /// Remembers [machine]'s homeserver on [port], replacing what was kept for it.
  Future<void> rememberHomeserver(String machine, int port, {int? here}) =>
      _machines.rememberHomeserver(machine, port, here: here);

  /// Forgets [machine]'s homeserver: the machine was taken off the list.
  Future<void> forgetHomeserver(String machine) => _machines.forgetHomeserver(machine);

  /// Machines whose silence somebody has seen, until they answer again; and, as `set aside: <its words>`, the notice
  /// of machines set aside, until other machines are set aside.
  Set<String> get seenSilent => _attention.seenSilent;

  /// The ends of work somebody has opened or put away, each by its machine, its work and when it ended.
  Set<String> get endedPutAway => _attention.endedPutAway;

  /// Questions that ran out with nobody answering, the seen ones kept so a machine saying one again does not
  /// bring it back.
  List<RanOutQuestion> get ranOut => _attention.ranOut;

  /// Keeps the questions that ran out.
  Future<void> setRanOut(List<RanOutQuestion> questions) => _attention.setRanOut(questions);

  /// The pages whose explanation has stood open its one time.
  Set<String> get explanationsSeen => _look.explanationsSeen;

  /// Whether the explanation of the page [id] stands open now.
  bool explanationOpen(String id) => _look.explanationOpen(id);

  /// Opens or closes the explanation of the page [id].
  void setExplanationOpen(String id, {required bool open}) => _look.setExplanationOpen(id, open: open);

  /// Forgets that the explanation of the page [id] is open, as its page goes: nothing listening is told.
  void forgetExplanationOpen(String id) => _look.forgetExplanationOpen(id);

  /// Opens the explanation of the page [id] if it never stood open, as the page first draws: nothing
  /// listening is told, as what draws it has not drawn yet.
  void showExplanationTheFirstTime(String id) => _look.showExplanationTheFirstTime(id);

  /// Keeps that the explanation of the page [id] has stood open its one time.
  Future<void> markExplanationSeen(String id) => _look.markExplanationSeen(id);

  /// Keeps which ends of work somebody has opened or put away.
  Future<void> setEndedPutAway(Set<String> ends) => _attention.setEndedPutAway(ends);

  /// Keeps which silent machines somebody has seen.
  Future<void> setSeenSilent(Set<String> machines) => _attention.setSeenSilent(machines);

  /// Remembers which machines to open next time.
  Future<void> rememberMachines(List<Machine> machines) => _machines.rememberMachines(machines);

  // Protocol updates and other preferences share one atomic replacement file.
  Future<void>? _writes;

  /// Whether the store itself holds [machine] as it is: a file store says nothing of a write that failed.
  Future<bool> holdsMachine(Machine machine) => _machines.holdsMachine(machine);

  Future<void> _write({bool surely = false}) {
    final known = _known;
    return _queued(() => _writeKnown(known, surely: surely));
  }

  /// Runs [write] once every write asked for before has ended.
  Future<void> _queued(Future<void> Function() write) {
    final writing = _writes?.then((_) => write()) ?? write();
    late final Future<void> tail;
    void finished() {
      if (identical(_writes, tail)) _writes = null;
    }

    tail = writing.then((_) => finished(), onError: (Object _, StackTrace _) => finished());
    _writes = tail;
    return writing;
  }

  /// Keys an earlier build wrote that are kept no more: dropped at the next write rather than carried for ever.
  static const _dropped = {
    'forgeCa',
    'ideasHanded',
    'discussions',
    'templates',
    'homeservers',
    'messagePeople',
    'messageInvited',
  };

  Future<void> _writeKnown(
    Map<String, Object?> known, {
    Map<String, Map<String, String>>? blocks,
    bool surely = false,
  }) async {
    // Unknown settings are kept: the file also serves other versions of the window and the IntelliJ plugin.
    final kept = <String, Object?>{
      for (final entry in (await _store.read()).entries)
        if (!_dropped.contains(entry.key) && !known.containsKey(entry.key)) entry.key: entry.value,
    };
    // As they stand when it is written: a snapshot taken before another block's write would undo it.
    final values = <String, Object?>{...kept, ...known, 'blocks': blocks ?? _blocks};
    final store = _store;
    if (surely && store is SurelyWritten) return (store as SurelyWritten).writeSurely(values);
    await store.write(values);
  }

  Map<String, Object?> get _known => <String, Object?>{
    'form': settingsForm,
    ..._look.known,
    ..._limits.known,
    ..._setup.known,
    ..._machines.known,
    ..._messages.known,
    ..._pushes.known,
    ..._attention.known,
    ..._forges.known,
  };
}
