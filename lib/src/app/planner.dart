import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:porelo_planning/porelo_planning.dart'
    show
        HttpPlanningSource,
        PlannerAddress,
        PlanningLimits,
        PlannerProject,
        PlannerProjects,
        PlanningClient,
        PlanningLanding,
        PlanningProvider,
        PlanningRefusal,
        PlanningStartRefusal,
        PlanningTaskEnded,
        PlanningTaskEvent,
        TaskEventResolution;

import '../client/models.dart' show Project, defaultProject;
import 'machines.dart';
import 'planner_build.dart';
import 'planner_log_level.dart';
import 'planner_service.dart';
import 'run_here.dart' show Ran;
import 'porelo_executable.dart';
import 'report_at_planner.dart';
import 'window_log.dart' show LogLevel, windowLog;
import '../wire/limit_factors.dart';

/// The planner's name on the path, as a build of its own is called.
const plannerOnThePath = 'porelo-planner';

/// What the planning place says where this computer has no planner service.
const plannerNotInstalled =
    'Planning comes from porelo-planner, which is not installed on this computer. '
    'Install the porelo-planner package; the planning place finds its service once it runs.';

/// What the planning place says where the planner's service is installed but does not run.
const plannerServiceStopped =
    'Planning comes from the porelo-planner service, which is installed but does not run. Start it to plan here.';

/// What the planning place says where the planner's service is installed and its last run failed.
const plannerServiceFailed =
    'Planning comes from the porelo-planner service, whose last run failed; journalctl --user -u porelo-planner '
    'says why. Start it again to plan here.';

/// What the planning place says while the planner's service runs but has not said where it answers yet.
const plannerServiceComing = 'The porelo-planner service runs, but has not said where it answers yet.';

/// What the person is told before the planner's service is started for good: what then stays running and open, and
/// how to stop it again.
const plannerServiceStartWords =
    'Porelo starts the porelo-planner service now and at every sign-in, and lets this account linger: its services, '
    'the planner among them, then start with the machine and keep running while nobody is signed in.\n\n'
    'A Porelo-Vault unlocked without --for then stays open until it is locked with porelo vault lock or the machine '
    'restarts, also while nobody is signed in. This window\'s own unlock opens it without --for.\n\n'
    'To stop it again: systemctl --user disable --now porelo-planner, then loginctl disable-linger.';

/// What the planning place says on Windows where this computer has no planner to start.
const plannerNotInstalledOnWindows =
    'Planning comes from porelo-planner, which is not installed on this computer. '
    'Install porelo-planner for Windows and open Porelo again.';

/// What the planning place says on Windows where the planner is installed but does not run, beside its start.
const plannerNotRunningOnWindows = 'porelo-planner does not run on this computer. Start it to plan here.';

/// What the planning place says while the window looks for the planner or waits for the one it started.
const plannerLookedFor = 'Looking for porelo-planner…';

/// What the planning place says while this computer's Porelo has not given the limits the planner follows.
const plannerWaitsForLimits =
    'Planning waits until this computer\'s Porelo gives its limits and the person\'s settings, which the planner '
    'follows; its machine\'s details say why they are not given.';

/// Reports a change of a task the window started, through the offer it keeps for it.
typedef PlanningReport = Future<void> Function(
  String project,
  String task,
  PlanningTaskEvent event, {
  required String offer,
  required String container,
  required String machine,
  PlanningTaskEnded? ended,
  List<PlanningLanding> landed,
});

/// Starts the planner at [executable] with [environment] added to the window's own, which never passes on a Porelo
/// path it inherited, answering the process started.
typedef StartPlanner = Future<Process> Function(String executable, Map<String, String> environment);

/// Opens the planner's board reads from the address file under [runtimeDirectory], the account's own when null.
typedef OpenPlanner = Future<HttpPlanningSource> Function(PlannerProjects projects, {String? runtimeDirectory});

/// This computer's factors as the planning screen takes them: those its own machine gave, 1.0 before it gave any.
PlanningLimits planningLimitsHere() {
  final here = machineLimits.of(null);
  return PlanningLimits(services: here.services, machines: here.machines, polling: here.polling, retries: here.retries);
}

/// The planner this account runs, as [HttpPlanningSource.fromAddressFile] calls it, telling each task report it sends
/// of what came of it, so a report sent through the planning screen's run is known taken or not.
class WindowPlannerSource extends HttpPlanningSource implements TellsTaskReports {
  /// Calls the planner at [base] under [token], as [HttpPlanningSource] does.
  WindowPlannerSource(super.base, super.token, super.projects, {super.label, super.address, super.limits});

  /// Calls the planner whose address file is under [runtimeDirectory], read again before each proof, its waits
  /// following this computer's factors.
  static Future<HttpPlanningSource> fromAddressFile(PlannerProjects projects, {String? runtimeDirectory}) async {
    final limits = planningLimitsHere();
    final first = await PlannerAddress.read(runtimeDirectory: runtimeDirectory, limits: limits);
    return WindowPlannerSource(
      first.base,
      first.token,
      projects,
      address: () => PlannerAddress.read(runtimeDirectory: runtimeDirectory, limits: limits),
      limits: limits,
    );
  }

  @override
  Future<TaskEventResolution> taskEvent(
    String project,
    String task,
    PlanningTaskEvent event, {
    required String offer,
    required String container,
    required String machine,
    PlanningTaskEnded? ended,
    List<PlanningLanding> landed = const [],
    PlanningStartRefusal? refusal,
  }) => ReportAtPlanner.told(
    offer,
    () => super.taskEvent(
      project,
      task,
      event,
      offer: offer,
      container: container,
      machine: machine,
      ended: ended,
      landed: landed,
      refusal: refusal,
    ),
  );
}

/// A planner that names the file it writes its log into.
abstract interface class NamesItsLog {
  /// The log file the planner names, or null where it names none yet.
  String? get log;
}

/// The log file [address], the text of the planner's `planner.json`, names: null where it names none, or names it
/// as anything but an absolute path.
String? plannerLogOf(String address) {
  try {
    if (jsonDecode(address) case {'log': final String log}
        when log.trim().isNotEmpty && p.isAbsolute(log) && !_control.hasMatch(log)) {
      return log;
    }
  } on FormatException {
    // Not the planner's address: it names no log.
  }
  return null;
}

final _control = RegExp(r'[\x00-\x1f]');

/// A planner told the level the person chose for the logs: what its log is at, and why it did not take the level.
abstract interface class TakesTheLogLevel {
  /// The level the planner's log is at, as it answered the window's last level; null until it answered.
  LogLevel? get plannerLevel;

  /// Why the planner did not take the window's level, in words, or null where it did.
  String? get levelProblem;
}

/// A planning client that may not have reached its planning yet, and says why.
abstract interface class PlanningReach implements Listenable {
  /// What the planning place says instead of a board, or null once planning is reached.
  String? get notReached;

  /// Tries again to reach planning, as when the person refreshes.
  Future<void> reach();
}

/// A planner the window may have started itself, where none was serving.
abstract interface class StartedItsPlanner {
  /// The program the window started, while the planner that answers is the one it started; null for a planner it found
  /// running, and while none answers.
  String? get startedProgram;
}

/// A planner the window tells that a project is gone, so it neither polls it nor opens it again when it starts.
abstract interface class ForgetsProjects {
  /// Removes [project] from the planner the window reaches; answers null where it was removed or no planner is
  /// installed, and otherwise what the person should know of it, in words.
  Future<String?> forgetProject(String project);
}

/// A planner the window starts only when the person asks, as on Windows.
abstract interface class StartsWhenAsked {
  /// Whether the planning place offers to start the planner now.
  bool get startOffered;

  /// Starts the planner, as the person asked, and waits for its address.
  Future<void> startNow();
}

/// A planner that runs as the account's user service, as on Linux: the window starts none of its own, and offers the
/// service's own commands.
abstract interface class OffersThePlannerService implements PlanningReach {
  /// Where the service stood when last read; null before it was read, and on Windows.
  PlannerServiceState? get serviceState;

  /// The command that installs the package on this distribution, typed into a terminal for the person; null where the
  /// service is there, or this distribution is none the package is built for.
  String? get installLine;

  /// The running planner's version and the installed package's, where both are known and differ; null otherwise.
  ({String running, String installed})? get restartOffered;

  /// Whether [restartOffered] is the same pair a restart from the window just left answering: the restart did not
  /// change the running build, so it is not offered once more.
  bool get restartUnchanged;

  /// Whether a start or restart of the service is under way.
  bool get serviceBusy;

  /// Starts the service for good, the account lingering, as the person confirmed; answers null, or the refusal in
  /// its words.
  Future<String?> startService();

  /// Restarts the service, so the installed package runs; answers null, or the refusal in its words.
  Future<String?> restartService();
}

/// This computer's planner as the window's one provider of planning: found by its address file, told each project's
/// repository as the window knows it, and followed to a new address when the planner writes one, as after a restart on
/// another port. On Linux it is the account's user service, whose address is read only while it runs; on Windows the
/// window starts it where the person asks.
class LocalPlanner extends ChangeNotifier
    implements
        PlanningClient,
        PlanningReach,
        StartsWhenAsked,
        OffersThePlannerService,
        NamesItsLog,
        TakesTheLogLevel,
        NamesItsBuild,
        StartedItsPlanner,
        ForgetsProjects {
  /// Takes the projects the window knows and their repositories; [runtimeDirectory] is the one the planner writes its
  /// address under, `XDG_RUNTIME_DIR` when null and none on Windows, and [candidates] where the planner may be, in the
  /// order they are tried.
  /// [onWindows] is whether the window runs on Windows, where the planner is `porelo-planner.exe` on the path and its
  /// address lies in its own folder, so no runtime directory is passed.
  LocalPlanner({
    required this._projects,
    required this._repositories,
    String? Function()? chosenProject,
    this._changes,
    String? runtimeDirectory,
    List<String>? candidates,
    StartPlanner? start,
    OpenPlanner? open,
    this.wait = const Duration(seconds: 20),
    this.poll = const Duration(milliseconds: 200),
    this.follow = const Duration(seconds: 2),
    this.probeWait = const Duration(seconds: 2),
    bool? onWindows,
    Map<String, String>? environment,
    this._logLevel,
    TellPlannerLevel? tellLevel,
    this._poreloExecutable,
    AskPlannerBuild? askBuild,
    this._limitsAsked,
    PlannerService? service,
    Future<DateTime?> Function()? packagesChangedAt,
  }) : _service = service ?? PlannerService(run: _runsNothing),
       _packagesChangedAt = packagesChangedAt ?? _packageDatabaseChangedAt,
       _onWindows = onWindows ?? Platform.isWindows,
       _environment = environment ?? Platform.environment,
       _tellLevel = tellLevel ?? tellPlannerLevel,
       _askBuild = askBuild ?? askPlannerBuild,
       _chosen = chosenProject,
       // On Windows the planner keeps its address in its own folder under LOCALAPPDATA, whatever a runtime directory says.
       runtimeDirectory =
           (onWindows ?? Platform.isWindows) || runtimeDirectory == null || runtimeDirectory.trim().isEmpty
           ? null
           : runtimeDirectory,
       candidates = candidates ?? plannerCandidates(Platform.environment, onWindows: onWindows ?? Platform.isWindows),
       _start = start ?? _startOnItsOwn,
       _open = open ?? WindowPlannerSource.fromAddressFile {
    _changes?.addListener(notifyListeners);
    _logLevel?.addListener(_levelChosen);
  }

  /// The watched machines' projects, each told to the planner with its own repository's upstream as its clone URL.
  factory LocalPlanner.of(
    Machines machines, {
    String? runtimeDirectory,
    List<String>? candidates,
    StartPlanner? start,
    OpenPlanner? open,
    ValueListenable<LogLevel>? logLevel,
    // Required, so no window is made that runs this computer's systemctl but by choice: a test names a stand-in.
    required PlannerService service,
  }) => LocalPlanner(
    service: service,
    logLevel: logLevel,
    limitsAsked: machines.untilLocalLimitsAsked,
    // On Linux the service's unit names the Porelo its planner runs; only a planner the window starts is given one.
    poreloExecutable: Platform.isWindows ? _poreloOnce() : null,
    projects: () => plannedProjects(machines),
    repositories: (project) => plannerProjectOf(machines, project),
    chosenProject: () => machines.watching(machines.current)?.selectedProject?.name,
    changes: machines,
    runtimeDirectory: runtimeDirectory,
    candidates: candidates,
    start: start,
    open: open,
  );

  /// The provider's name, shown beside its answers.
  static const name = 'porelo-planner';

  /// Finds Porelo's executable for the planner, once, and says in the window's log why none is given where one was
  /// refused.
  static String? _poreloOnce() {
    final found = findPoreloExecutable();
    if (found.refused case final why?) {
      windowLog.warn('The planner is not given Porelo, so it reads public repositories only: $why.');
    }
    return found.path;
  }

  /// Porelo's executable, absolute with its links followed, given to a planner the window starts; null where the
  /// window found none it can vouch for.
  final String? _poreloExecutable;

  /// The runtime directory the planner writes its address under, `XDG_RUNTIME_DIR` when null; a blank one is none, and
  /// on Windows there is none: the planner writes it under `LOCALAPPDATA`.
  final String? runtimeDirectory;

  /// Where the planner may be, in the order they are tried.
  final List<String> candidates;

  /// How long the window waits for a planner it started to write its address.
  final Duration wait;

  /// How often it looks for that address meanwhile.
  final Duration poll;

  /// How often the address file of a planner found is read again, to follow the planner to a new address.
  final Duration follow;

  /// How long a connection to the port an address file names may take before the planner there is taken for alive.
  final Duration probeWait;

  final List<String> Function() _projects;
  final PlannerProjects _repositories;
  final String? Function()? _chosen;
  final Listenable? _changes;
  final StartPlanner _start;
  final OpenPlanner _open;
  final bool _onWindows;

  /// The account's planner service, read and driven on Linux only.
  final PlannerService _service;

  @override
  PlannerServiceState? get serviceState => _serviceState;
  PlannerServiceState? _serviceState;

  @override
  String? get installLine => _installLine;
  String? _installLine;

  @override
  ({String running, String installed})? get restartOffered => _restartOffered;
  ({String running, String installed})? _restartOffered;

  @override
  bool get restartUnchanged => _restartOffered != null && _restartOffered == _restartedFrom;

  /// The pair offered when the window last restarted the service, until a read offers another.
  ({String running, String installed})? _restartedFrom;

  /// When the package database stood changed at the last read of the installed version, once one was read.
  DateTime? _packagesSeen;
  bool _packagesKnown = false;

  @override
  bool get serviceBusy => _serviceBusy;
  bool _serviceBusy = false;

  /// When this computer's package database last changed, as a cheap sign that the installed version may have.
  final Future<DateTime?> Function() _packagesChangedAt;

  /// Counts the version reads, so an answer overtaken by a later read is dropped.
  int _versionsRead = 0;

  /// The window's environment, where the planner's address is looked for.
  final Map<String, String> _environment;
  final ValueListenable<LogLevel>? _logLevel;
  final TellPlannerLevel _tellLevel;
  final AskPlannerBuild _askBuild;
  int _levelsTold = 0;

  @override
  LogLevel? get plannerLevel => _plannerLevel;
  LogLevel? _plannerLevel;

  @override
  String? get levelProblem => _levelProblem;
  String? _levelProblem;

  Future<void>? _reaching;
  HttpPlanningSource? _source;

  /// The address file's text the source was opened from, and how the window keeps reading it.
  String? _address;
  Timer? _following;
  bool _checking = false;
  int _missing = 0;
  String? _notReached = plannerLookedFor;
  bool _disposed = false;

  /// Whether this window started a planner that has not gone since; it starts another only once one it found is gone.
  bool get started => _started;
  bool _started = false;

  @override
  String? get startedProgram => switch ((_process, _startedFirst, _address)) {
    (_?, final first?, final address?) when _source != null && _answersAt(address) == first => _startedProgram,
    _ => null,
  };

  /// The program of the planner the window started last.
  String? _startedProgram;

  /// Where the planner the window started first answered: an address read later that names another is another
  /// planner's, such as a person's own that took the address while the started one still runs.
  _Answers? _startedFirst;

  /// The planner this window started last, which runs on its own and outlives the window; null where the window found
  /// one serving.
  Process? _process;

  /// Where the planner this window started answers, as its address file said first after the start.
  _Answers? _startedAt;

  /// The start under way.
  Future<Object?>? _starting;

  @override
  String? get notReached => _notReached;

  /// On Windows the planner is started only on the person's ask, never by a look of the window's.
  @override
  bool get startOffered => _offered;
  bool _offered = false;
  bool _asked = false;

  @override
  Future<void> startNow() async {
    if (!_offered) return;
    _offered = false;
    _asked = true;
    // Asked again after a start that failed: one more start, the earlier planner ended first if it still runs.
    _started = false;
    _notReached = plannerLookedFor;
    notifyListeners();
    await _reaching;
    await reach();
  }

  /// The log file the planner's address file named when it was read last naming one: kept once that planner has gone,
  /// whose log tells why.
  @override
  String? get log => _log;

  String? _log;

  /// Finds the planner, starting it where none runs; asked while it looks, it answers that look's end, and asked
  /// after a failed look, it looks again, never starting a second planner.
  @override
  Future<void> reach() => _reaching ??= _reach().whenComplete(() {
    if (_source == null) _reaching = null;
  });

  /// What the planner's start and its source wait for: this computer's own machine asked for its factors, so both
  /// follow them from the start; null where nothing gives them.
  final Future<void> Function()? _limitsAsked;

  Future<void> _reach() async {
    if (_limitsAsked case final asked?) {
      var given = false;
      unawaited(
        Future<void>.delayed(Duration.zero, () {
          if (!given) _say(plannerWaitsForLimits);
        }),
      );
      await asked();
      given = true;
    }
    if (_disposed) return;
    if (await _look() != _Look.notRunning) return;
    if (!_onWindows) return _reachTheService();
    if (_started) {
      _offered = true;
      return _say('porelo-planner was started, but did not say where it answers yet.');
    }
    final programs = candidates.where(_aFile).toList();
    if (programs.isEmpty) return _say(plannerNotInstalledOnWindows);
    if (_disposed) return;
    if (!_asked) {
      _offered = true;
      return _say(plannerNotRunningOnWindows);
    }
    // One ask, one start: a planner gone later is offered again.
    _asked = false;
    final starting = _starting = _startOneOf(programs);
    final failure = await starting;
    if (identical(_starting, starting)) _starting = null;
    if (_disposed) return;
    if (failure != null) {
      // A start that failed may be asked for again, never a dead end.
      _offered = true;
      return _say('porelo-planner could not be started: $failure');
    }
    final waited = Stopwatch()..start();
    while (!_disposed) {
      await Future<void>.delayed(pollEvery(poll));
      if (await _look() != _Look.notRunning) return;
      if (waited.elapsed >= machineWait(wait)) {
        _offered = true;
        return _say(
          'porelo-planner was started, but did not say where it answers within ${machineWait(wait).inSeconds} s.',
        );
      }
    }
  }

  /// Where no planner answers on Linux: says where the account's user service stands, and offers its own commands;
  /// none is ever started here but by those. The address is followed whatever the service said, so a planner that
  /// writes one, the service started outside the window or one run by hand, is found.
  Future<void> _reachTheService() async {
    if (runtimeDirectory case final runtime? when !runtime.startsWith('/')) {
      return _say('porelo-planner cannot be reached: its runtime directory $runtime is not an absolute path.');
    }
    _following ??= Timer.periodic(pollEvery(follow), (_) => unawaited(_follow()));
    final state = await _service.read();
    if (_disposed) return;
    _serviceState = state;
    switch (state) {
      case PlannerServiceRunning():
        _installLine = null;
        _say(plannerServiceComing);
      case PlannerServiceStopped(failed: false):
        _installLine = null;
        _say(plannerServiceStopped);
      case PlannerServiceStopped(failed: true):
        _installLine = null;
        _say(plannerServiceFailed);
      case PlannerServiceMissing():
        final line = await _service.installLine();
        if (_disposed) return;
        _installLine = line;
        _say(plannerNotInstalled);
      case PlannerServiceUnclear(:final words):
        _installLine = null;
        _say('porelo-planner cannot be reached: $words');
    }
  }

  @override
  Future<String?> startService() => _serviceStep(_service.start, 'started');

  @override
  Future<String?> restartService() => _serviceStep(_service.restart, 'restarted');

  /// Runs one of the service's commands, once at a time, then looks for the planner again; busy until that look ends,
  /// so the place offers no second start while the first one's planner is waited for.
  Future<String?> _serviceStep(Future<String?> Function() step, String done) async {
    if (_onWindows || _serviceBusy || _disposed) return null;
    _serviceBusy = true;
    notifyListeners();
    try {
      return await _stepAndLook(step, done);
    } finally {
      _serviceBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<String?> _stepAndLook(Future<String?> Function() step, String done) async {
    final refused = await step();
    if (_disposed) return refused;
    if (refused != null) {
      // Where no planner answers, said where the place stands, beside the offer to try again. Where one answers, as
      // for a restart, its board stays: the refusal is answered to the caller, which tells the person who asked.
      if (_source == null) _say('The porelo-planner service could not be $done: $refused');
      return refused;
    }
    windowLog.info('The porelo-planner service was $done from the window.');
    // A restart that leaves the same pair answering did not help: the next read says so in place of the same offer.
    _restartedFrom = _restartOffered;
    _restartOffered = null;
    // systemctl took the step: the service no longer stands stopped, so nothing offers to start it meanwhile.
    _serviceState = const PlannerServiceRunning();
    notifyListeners();
    // The planner held is the one the service replaces: it is let go, and the new one found by its new address. A
    // look that hangs holds the step no longer than the start's own bound.
    await _reaching?.timeout(machineWait(wait), onTimeout: () {});
    if (_disposed) return null;
    final gone = _source;
    _source = null;
    _address = null;
    _reaching = null;
    _notReached = plannerServiceComing;
    notifyListeners();
    gone?.close();
    // systemctl answers once the unit is started, before the planner writes its address, and a unit that fails at
    // once answers the same: the address is waited for within the start's bound, then the service read again.
    final waited = Stopwatch()..start();
    while (!_disposed && waited.elapsed < machineWait(wait)) {
      if (await _look(quietly: true) == _Look.found) return null;
      await Future<void>.delayed(pollEvery(poll));
    }
    if (_disposed) return null;
    final state = await _service.read();
    if (_disposed) return null;
    _serviceState = state;
    final words =
        'The porelo-planner service was $done, but its planner did not say where it answers within '
        '${machineWait(wait).inSeconds} s; ${_stateWords(state)} `journalctl --user -u porelo-planner` says why.';
    _say(words);
    return words;
  }

  /// Where [state] says the service stands, in one clause.
  static String _stateWords(PlannerServiceState state) => switch (state) {
    PlannerServiceRunning() => 'systemctl says it runs.',
    PlannerServiceStopped(failed: true) => 'systemctl says it failed.',
    PlannerServiceStopped() => 'systemctl says it does not run.',
    PlannerServiceMissing() => 'systemctl no longer finds it.',
    PlannerServiceUnclear(:final words) => '$words.',
  };

  /// Reads the running planner's version and the installed package's, once for each address found, and offers the
  /// restart only where the planner that answers is the service's own process and an older build than the package:
  /// a planner run by hand, or one newer than the package, is never restarted to it.
  Future<void> _readTheVersions() async {
    if (_onWindows) return;
    final read = ++_versionsRead;
    final answering = switch (_address) {
      final address? => _pidOf(address),
      null => null,
    };
    // Kept, so a follow reads the installed version again only once the package database changed since.
    _packagesSeen = await _packagesChangedAt();
    _packagesKnown = true;
    final (running, installed, state) = await (build(), _service.installedVersion(), _service.read()).wait;
    if (_disposed || read != _versionsRead) return;
    _serviceState = state;
    final offered = switch ((running?.version, installed, state)) {
      (final running?, final installed?, PlannerServiceRunning(:final mainPid?))
          when mainPid == answering && plannerVersionOlder(running, installed) == true =>
        (running: running, installed: installed),
      _ => null,
    };
    final changed = offered != _restartOffered;
    _restartOffered = offered;
    if (offered != _restartedFrom) _restartedFrom = null;
    // Told also where the offer stays as it was, since the service's state was read anew.
    if (changed && offered != null) {
      windowLog.info(
        'The porelo-planner service runs ${offered.running}, older than the package installed, ${offered.installed}; '
        'the planning place offers its restart.',
      );
    }
    notifyListeners();
  }

  /// Starts the first of [programs] that can be started, or answers why none could.
  Future<Object?> _startOneOf(List<String> programs) async {
    Object? failure;
    for (final program in programs) {
      try {
        _started = true;
        if (_disposed) {
          _started = false;
          return null;
        }
        // A planner started before is not ended: it runs on its own, as the person's, and holds its address against a
        // second one, which then ends by itself.
        final process = await _start(program, {
          'XDG_RUNTIME_DIR': ?runtimeDirectory,
          poreloExecutableVariable: ?_poreloExecutable,
        });
        _startedProgram = program;
        _process = process;
        _startedAt = null;
        _startedFirst = null;
        return null;
      } on ProcessException catch (error) {
        // Not started at all, as for a file this account may not run: the next may be.
        _started = false;
        failure = error;
      } on Object catch (error) {
        return error;
      }
    }
    return failure;
  }

  /// Reads the planner's address; only a missing one means no planner runs, every other failure is said, but
  /// [quietly] where the board of the planner found still stands and says what fails.
  Future<_Look> _look({bool quietly = false}) async {
    try {
      var address = await _addressNow();
      // An address file a planner left when it ended names no planner: it is taken away, and one is started as where
      // there is none.
      if (address != null && await _removedIfStale(address)) return _Look.notRunning;
      final source = await _open(_repositories, runtimeDirectory: runtimeDirectory);
      // A planner may write its address between the two reads; the address opened is then read once more.
      address ??= await _addressNow();
      if (_disposed) {
        source.close();
        return _Look.found;
      }
      // The boards move to the new source when told, so the old one is closed only after.
      final old = _source;
      _source = source;
      _address = address;
      // While the started planner runs, it holds the address file against any other, so an address read is its own,
      // a new one included.
      if (_process != null && address != null) {
        _startedAt = _answersAt(address);
        _startedFirst ??= _startedAt;
      }
      if (address != null) _log = plannerLogOf(address) ?? _log;
      _missing = 0;
      _notReached = null;
      notifyListeners();
      old?.close();
      _following ??= Timer.periodic(pollEvery(follow), (_) => unawaited(_follow()));
      // A planner found, or found anew after a restart, is told the level the person chose.
      unawaited(_tellTheLevel());
      // A planner found anew, as after an upgrade's restart, may run another build than the one installed.
      unawaited(_readTheVersions());
      return _Look.found;
    } on PlanningRefusal catch (refusal) {
      if (refusal.name == 'NoAddress') return _Look.notRunning;
      if (!quietly) _say('porelo-planner cannot be reached: $refusal');
      return _Look.refused;
    } on Object catch (error) {
      if (!quietly) _say('porelo-planner cannot be reached: $error');
      return _Look.refused;
    }
  }

  /// The planner's address file as it reads now, or null where there is none to read.
  Future<String?> _addressNow() async {
    // On Windows the planner writes it under LOCALAPPDATA, as its package reads it there.
    final runtime = runtimeDirectory ?? _environment[_onWindows ? 'LOCALAPPDATA' : 'XDG_RUNTIME_DIR'];
    if (runtime == null || runtime.trim().isEmpty) return null;
    try {
      return await File([runtime, 'porelo-planner', 'planner.json'].join(Platform.pathSeparator)).readAsString();
    } on FileSystemException {
      return null;
    }
  }

  /// Whether [address], the address file's text, names a planner that is gone, and if so takes the file away: its
  /// process no longer runs, where the file names one and this is Linux, or nothing listens on its loopback port. The
  /// file is removed only while it still reads as [address], so a planner that wrote a new one meanwhile keeps it.
  Future<bool> _removedIfStale(String address) async {
    if (!await _gone(address)) return false;
    final runtime = runtimeDirectory ?? _environment[_onWindows ? 'LOCALAPPDATA' : 'XDG_RUNTIME_DIR'];
    if (runtime == null || runtime.trim().isEmpty) return false;
    final file = File([runtime, 'porelo-planner', 'planner.json'].join(Platform.pathSeparator));
    // Taken aside by one rename before it is read, so a new planner's file written between a read and a delete is
    // never the one deleted: a file taken aside that is not the gone planner's goes back where no newer one stands
    // yet. A planner writing in the moment between that look and the move back can still lose its file, which the
    // next follow then finds missing.
    final aside = File('${file.path}.gone-$pid');
    try {
      await file.rename(aside.path);
    } on PathNotFoundException {
      // Gone meanwhile, as when the planner took it away at its end, or taken aside by another window for a moment:
      // only a file still missing on a second look leaves room for a start.
      return await file.exists() ? false : _tookAway();
    } on FileSystemException catch (error) {
      windowLog.warn('The window could not take away the address file of a planner that is gone: $error');
      return false;
    }
    final String taken;
    try {
      taken = await aside.readAsString();
    } on Object catch (error) {
      windowLog.warn('The window could not read the planner\'s address file it took aside: $error');
      await _putBack(aside, file);
      return false;
    }
    if (taken != address) {
      await _putBack(aside, file);
      return false;
    }
    try {
      await aside.delete();
    } on FileSystemException catch (error) {
      windowLog.warn('The window could not delete the address file of a planner that is gone, set aside: $error');
    }
    return _tookAway();
  }

  /// Moves [aside], the address file of a planner that may run, back to [file], or deletes it where a newer one
  /// stands there already; says in the window's log what failed.
  Future<void> _putBack(File aside, File file) async {
    try {
      if (await file.exists()) {
        await aside.delete();
      } else {
        await aside.rename(file.path);
      }
    } on FileSystemException catch (error) {
      windowLog.warn('The window could not put the planner\'s address file back in place: $error');
    }
  }

  /// Says that a gone planner's address file was taken away, and leaves room for one more start.
  bool _tookAway() {
    windowLog.info('The planner\'s address file named a planner that is gone; the window took it away.');
    // A planner of this window's that ended leaves room for one more start.
    _started = false;
    return true;
  }

  /// Whether the planner [address] names is gone: its process id names no process, where the file gives one and this
  /// is Linux, else its loopback port refuses a connection. A port that answers, or a check that cannot be made, is
  /// not taken for gone.
  Future<bool> _gone(String address) async {
    final Object? json;
    try {
      json = jsonDecode(address);
    } on FormatException {
      return false;
    }
    if (json is! Map<String, dynamic> || json['port'] is! int) return false;
    // The process id alone decides where the file gives one on Linux, so the follow every few seconds opens no
    // connection to the planner.
    final pid = json['pid'];
    if (!_onWindows && pid is int && pid > 0) return !await Directory('/proc/$pid').exists();
    final port = json['port'] as int;
    final answer = Completer<bool>();
    // A planner that ends meanwhile resets the connection it took; the reset is then reported once more, outside the
    // call, and is caught here: the port did take the connection.
    runZonedGuarded(
      () async {
        try {
          final socket = await Socket.connect(InternetAddress.loopbackIPv4, port, timeout: serviceWait(probeWait));
          socket.done.ignore();
          socket.destroy();
          if (!answer.isCompleted) answer.complete(false);
        } on SocketException catch (error) {
          // Refused: nothing listens there. A wait that ran out is no proof the planner is gone.
          if (!answer.isCompleted) answer.complete(error.osError?.errorCode == (_onWindows ? 10061 : 111));
        }
      },
      (error, stack) {
        if (!answer.isCompleted) answer.complete(false);
      },
    );
    return answer.future;
  }

  /// Reads the address file of the planner found again: a new address is opened in place of the old one, and a file
  /// gone at two reads in a row means that planner is gone, so the planner is looked for, and started, as at first.
  Future<void> _follow() async {
    if (_disposed || _checking) return;
    _checking = true;
    try {
      final address = await _addressNow();
      if (_disposed) return;
      // With no planner held, as after a gone one's file was taken away and none could be started, a planner that
      // writes its address afterwards is found by the next follow.
      if (_source == null) {
        if (address != null && _reaching == null && !await _removedIfStale(address)) await reach();
        return;
      }
      if (address != null && !await _removedIfStale(address)) {
        _missing = 0;
        if (address != _address) {
          await _look(quietly: true);
        } else {
          await _readAgainWhereInstalled();
        }
        return;
      }
      if (_disposed) return;
      // Twice, so a planner writing its file anew is not taken for none; a file of a planner gone is none at once.
      if (address == null && ++_missing < 2) return;
      final gone = _source;
      _source = null;
      _address = null;
      _missing = 0;
      _reaching = null;
      // The planner found has gone: a planner of this window's among them, so another may be started.
      _started = false;
      notifyListeners();
      gone?.close();
      await reach();
    } finally {
      _checking = false;
    }
  }

  /// Reads the versions again where the package database changed since they were read, as an upgrade while the same
  /// planner answers does: the package does not restart the service, so the address stays and only this shows it.
  Future<void> _readAgainWhereInstalled() async {
    if (_onWindows || !_packagesKnown) return;
    final now = await _packagesChangedAt();
    if (_disposed || now == _packagesSeen) return;
    _packagesSeen = now;
    await _readTheVersions();
  }

  /// Asks the planner found what it was built as; null without asking where no planner is reached, and null where the
  /// ask failed, said in the window's log.
  @override
  Future<PlannerBuild?> build() async {
    if (_source == null) return null;
    try {
      return await _askBuild(runtimeDirectory: runtimeDirectory);
    } on Object catch (error) {
      windowLog.warn('The window could not ask porelo-planner what it was built as: $error');
      return null;
    }
  }

  void _levelChosen() => unawaited(_tellTheLevel());

  /// Tells the planner found the level the person chose, and keeps what it answered; an answer overtaken by a later
  /// level is dropped.
  Future<void> _tellTheLevel() async {
    final level = _logLevel?.value;
    if (level == null || _source == null || _disposed) return;
    final told = ++_levelsTold;
    LogLevel? answered;
    String? problem;
    try {
      answered = await _tellLevel(level, runtimeDirectory: runtimeDirectory);
    } on PlannerLevelRefused catch (refusal) {
      problem = refusal.words;
    } on PlanningRefusal catch (refusal) {
      problem = refusal.toString();
    } on Exception catch (error) {
      problem = '$error';
    }
    if (_disposed || told != _levelsTold) return;
    _plannerLevel = answered;
    _levelProblem = problem;
    notifyListeners();
  }

  void _say(String words) {
    if (_disposed) return;
    _notReached = words;
    notifyListeners();
  }

  @override
  List<PlanningProvider> get providers => switch (_source) {
    final source? => [PlanningProvider(name: name, connected: true, projects: _projects(), source: source)],
    null => const [],
  };

  @override
  String? get currentProvider => _source == null ? null : name;

  @override
  Future<String?> forgetProject(String project) async {
    final source = _source;
    if (source == null) {
      // Only an installed service's planner can keep the project; without the package, and on Windows, where no
      // service is read, there is none to keep it.
      if (_serviceState == null || _serviceState is PlannerServiceMissing) return null;
      return 'The planner was not reached, so it may still keep the planning of $project and open it again when it '
          'starts.';
    }
    try {
      await source.deleteProject(project);
      return null;
    } on PlanningRefusal catch (refusal) {
      if (refusal.name == 'WorkRecordUnavailable') {
        return 'The planner no longer plans $project; a save of its planning had not ended and goes on alone.';
      }
      return 'The planner did not let go of $project: ${refusal.description}';
    } on Object catch (error) {
      return 'The planner could not be told that $project is gone: $error';
    }
  }

  @override
  String? get chosenProject => _chosen?.call();

  /// How the window reports a task it started.
  PlanningReport? reports;

  /// Reports a task the window started through the offer it keeps for it, to the provider kept with that offer, and
  /// starts what the planner answers: the window's reports, which go through the provider's source since only its
  /// answer carries the follow-up orders. Refused where the window does not report its tasks.
  @override
  Future<void> taskEvent(
    String project,
    String task,
    PlanningTaskEvent event, {
    required String offer,
    required String container,
    required String machine,
    PlanningTaskEnded? ended,
    List<PlanningLanding> landed = const [],
    PlanningStartRefusal? refusal,
  }) async {
    // A refused start is reported by the window itself, never through the screen's run.
    if (refusal != null) {
      throw const PlanningRefusal('TaskEventConflict', {}, 'The window reports a refused start itself.');
    }
    final report = reports;
    if (report == null) {
      throw const PlanningRefusal('NotReporting', {}, 'This window does not report the tasks it starts.');
    }
    await report(
      project,
      task,
      event,
      offer: offer,
      container: container,
      machine: machine,
      ended: ended,
      landed: landed,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _following?.cancel();
    _changes?.removeListener(notifyListeners);
    _logLevel?.removeListener(_levelChosen);
    _source?.close();
    super.dispose();
  }

  /// On Windows a file is what can be run: it has no mode bits that say so.
  static bool _aFile(String path) => FileStat.statSync(path).type == FileSystemEntityType.file;

  /// When dpkg's or rpm's database last changed, as an install or upgrade writes it; null where neither is here.
  static Future<DateTime?> _packageDatabaseChangedAt() async {
    for (final path in const ['/var/lib/dpkg/status', '/var/lib/rpm/rpmdb.sqlite', '/var/lib/rpm/Packages']) {
      final stat = await FileStat.stat(path);
      if (stat.type != FileSystemEntityType.notFound) return stat.modified;
    }
    return null;
  }

  /// The process id the address file's text [address] names, or null where it names none.
  static int? _pidOf(String address) {
    try {
      if (jsonDecode(address) case {'pid': final int pid} when pid > 0) return pid;
    } on FormatException {
      // Not the planner's address: it names no process.
    }
    return null;
  }

  /// Where the address file's text [address] says the planner answers: its port and token, null where it says none.
  static _Answers? _answersAt(String address) {
    try {
      if (jsonDecode(address) case {'port': final Object port, 'token': final Object token}) return (port, token);
    } on FormatException {
      // Not the planner's address: it says nowhere.
    }
    return null;
  }

  // Detached: the planner runs on its own and outlives the window, writing its log where its address file names
  // it; its limits come first, as the planner takes them only before its mode.
  static Future<Process> _startOnItsOwn(String executable, Map<String, String> environment) => Process.start(
    executable,
    limitsArgumentsHere(),
    // Its own, so a Porelo path the window inherited never reaches the planner.
    environment: plannerEnvironment(Platform.environment, environment),
    includeParentEnvironment: false,
    mode: ProcessStartMode.detached,
  );
}

/// The service's commands of a planner made without them, as in a test: each one refused, none run.
Future<Ran> _runsNothing(
  String program,
  List<String> arguments, {
  String? inDirectory,
  Map<String, String> environment = const {},
  String? input,
}) => Future.error(ProcessException(program, arguments, 'this planner was made without the service commands'));

enum _Look { found, notRunning, refused }

/// Where a planner answers: the port and token its address file names.
typedef _Answers = (Object port, Object token);

/// Where the window may start the planner: on Windows ([onWindows]) `porelo-planner.exe` on [environment]'s path
/// folders that start at a drive's root and climb out of none, as its package and a ZIP put it there. None elsewhere:
/// on Linux the planner is the account's user service, which the window never starts itself.
List<String> plannerCandidates(Map<String, String> environment, {bool onWindows = false}) => onWindows
    ? [
        for (final entry in (environment['PATH'] ?? '').split(';'))
          // An entry with spaces may stand in quotes, as Windows keeps it.
          if (entry.length > 1 && entry.startsWith('"') && entry.endsWith('"')
                  ? entry.substring(1, entry.length - 1)
                  : entry
              case final folder when _absoluteOnWindows(folder) && !folder.split(RegExp(r'[\\/]')).contains('..'))
            '${folder.endsWith(r'\') ? folder.substring(0, folder.length - 1) : folder}\\$plannerOnThePath.exe',
      ]
    : const [];

/// Whether [path] is a Windows path from a drive's root, as `C:\Tools`: neither relative nor bound to a drive's own
/// current folder, as `C:Tools` is.
bool _absoluteOnWindows(String path) => RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path);

/// The projects the watched machines list, each once, without the default project, which has no repository of its own.
List<String> plannedProjects(Machines machines) => {
  for (final machine in machines.all)
    for (final project in machines.watching(machine)?.listedProjects ?? const <Project>[])
      if (project.name != defaultProject) project.name,
}.toList();

/// Where [project]'s planning is kept, as the watched machines list it, the machine shown first.
PlannerProject plannerProjectOf(Machines machines, String project) {
  final all = machines.all;
  final shown = all.isEmpty ? null : machines.current;
  return plannerProjectIn([
    for (final machine in [?shown, ...all.where((machine) => machine != shown)])
      ...?machines.watching(machine)?.listedProjects,
  ], project);
}

/// Where [project]'s planning is kept: the upstream of its own repository, the first remote clone URL of [known], else
/// the first upstream at all, which the planner then refuses in its own words; refused in words where none is named.
PlannerProject plannerProjectIn(Iterable<Project> known, String project) {
  final upstreams = [
    for (final listed in known.where((each) => each.name == project))
      listed.repositoryStates.where((each) => each.name == listed.ownRepository).firstOrNull?.upstream.trim() ?? '',
  ].where((upstream) => upstream.isNotEmpty);
  if ((upstreams.where(isRemoteCloneUrl).firstOrNull ?? upstreams.firstOrNull) case final upstream?) {
    return PlannerProject(upstream);
  }
  final words =
      'No watched machine names where $project\'s own repository is followed from, so porelo-planner cannot be told '
      'where its planning is kept.';
  // In the parameters as well, where the board reads a refusal's words.
  throw PlanningRefusal('NoRepository', {'project': project, 'detail': words}, words);
}

/// Whether [upstream] names a repository on another machine: a URL of a scheme other than `file`, or git's
/// `host:path` form, whose colon comes before any slash.
bool isRemoteCloneUrl(String upstream) {
  if (RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*)://').firstMatch(upstream) case final url?) {
    return url.group(1)!.toLowerCase() != 'file';
  }
  final colon = upstream.indexOf(':');
  final slash = upstream.indexOf('/');
  return colon > 0 && (slash < 0 || colon < slash);
}
