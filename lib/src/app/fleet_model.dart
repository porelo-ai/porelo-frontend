import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'clearance.dart';
import 'authorizations.dart';
import 'mailboxes.dart';
import 'fleet_backend.dart';
import 'folder_choice.dart' show folderShown;
import 'host_pull_requests.dart';
import '../telemetry/apart.dart';
import '../wire/limit_factors.dart';
import 'lost_contact.dart';
import 'outcome_words.dart';
import 'shown_address.dart' show saidShown;
import 'shown_text.dart' show lineShownWithin;
import 'start_refusals.dart' show TaskCalled, isStartRefusal, startRefusalWords;
import 'start_work.dart' show StartWork;
import 'window_log.dart';

/// What is said of a server prepared with no project, wherever its reach would be.
const noProjectYet = 'No project yet';

/// Whether the interface can currently reach the backend it is pointed at.
enum Reachability {
  /// Opening the socket, or asking what is there.
  connecting,

  /// Answering.
  connected,

  /// Nothing there, or the tunnel went away. Never the same thing as an empty machine.
  unreachable,

  /// Reachable, but serving no interface this build understands.
  incompatible,
}

/// SSH reachability, which remains reached when the daemon is stopped.
enum HostReachability {
  /// The owned SSH master answers.
  reached,

  /// The SSH connection is unavailable.
  notReached,

  /// The selected local key needs unlocking.
  waitingForKey,
}

/// One project and the work under it, as the frame draws them.
///
/// The project itself is the daemon's — assembled from the gate mirrors, the tasks that exist and
/// the files task starts recorded. Only the pairing with its tasks is done here.
@immutable
class ProjectOnScreen {
  /// Constructor taking the project and the work under it.
  const ProjectOnScreen({required this.project, required this.tasks, this.listed = true});

  /// What the daemon says the project is.
  final Project project;

  /// Its tasks, running or not.
  final List<Task> tasks;

  /// Whether the daemon lists it: tasks that name a project it does not know are kept under that name too.
  final bool listed;

  /// Name as the daemon reports it.
  String get name => project.name;

  /// What to call it on screen.
  String get label => name.isEmpty
      ? 'No project recorded'
      : name == defaultProject
      ? 'Default'
      : name;

  /// How many of its tasks are up, and how many it has.
  ///
  /// The daemon's own counts, not a count of [tasks]: it assembles them from the gate mirrors,
  /// the tasks that exist and the recorded project files, and knows about work this end may not
  /// have matched by name. Derive nothing here that the far end already knows, but one thing: a task whose agent
  /// said its work is done is up without running work, so it is left out of the count.
  int get running {
    final done = tasks.where((task) => task.running && !task.runningWork).length;
    return project.running - done < 0 ? 0 : project.running - done;
  }

  /// How many tasks it has, running or stopped.
  int get howMuchWork => project.tasks;

  /// Whether what needs its file can be done to it.
  bool get canBeActedOn => project.canBeActedOn;

  /// Whether work can start in it as it stands.
  bool get canStartWork => project.canStartWork;
}

/// A `Stop` that came back refusing, and what it said.
///
/// A refusal is the product working, not an error path: it needs a real place in the interface
/// where what is held is legible and the choice about it is made deliberately. It is never
/// softened into a "force" that quietly discards somebody's afternoon.
@immutable
class Refusal {
  /// Constructor taking which task refused and what it answered.
  const Refusal({required this.task, required this.shown, required this.result});

  /// The task that was left exactly as it was, by the name a call takes.
  final String task;

  /// What that task was called for a person when it was asked for.
  final String shown;

  /// What `Remove` answered, including what the task holds.
  final Removed result;

  /// Whether the task holds commits that never reached the gate.
  bool get holdsWork => result.outcome == Outcome.holdsWork;

  /// Whether nothing could say what it holds.
  bool get nothingKnows => result.outcome == Outcome.nothingKnows;

  /// Whether it is still running, which a removal needs it not to be.
  bool get stillRunning => result.outcome == Outcome.stillRunning;
}

/// What came of the person's Go on.
enum GoOn {
  /// The hold is gone: lifted by this Go on, or already lifted and no newer one stands.
  lifted,

  /// The hold named was already gone and a newer one stands, which is shown as its own.
  newerHold,

  /// The machine refused, or could not be asked.
  refused,
}

/// What the interface knows about one backend, and the selections made over it.
///
/// Everything the shell renders comes from here, so there is one place that knows whether the
/// machine is reachable — and one place that keeps the last answer when it stops being.
class FleetModel extends ChangeNotifier {
  /// Constructor taking the backend to talk to.
  ///
  /// [retryAfter] is how long to wait before trying a machine that stopped answering. A tunnel
  /// that drops has to recover without anybody restarting the interface, so this is a loop and
  /// not a button — the button is there as well, for somebody who does not want to wait.
  FleetModel(
    this.backend, {
    this.retryAfter = const Duration(seconds: 2),
    this.hostConnection,
    this.hostRefusal,
    this.prepareConnection,
    this.mayPrepareOnItsOwn,
    this.onRemoved,
    this.machine,
    this.noProject = false,
    this.protectionsAgainAfter = _pastTheKeptAnswer,
  }) {
    // Once, here: connect() runs again on every reconnect, and each listener it added stayed.
    clearance.addListener(_notify);
    mailboxes.addListener(_notify);
    authorizations.addListener(_notify);
    pullRequests.addListener(_notify);
    if (backend case ReadsHolds(:final holdsSeen)) {
      _holdsListening = holdsSeen.listenApart((holds) {
        _holds = holds;
        _notify();
      });
    }
  }

  StreamSubscription<HostHolds>? _holdsListening;
  HostHolds? _holds;

  /// What the machine last said of the holds on its unattended starts, only while it answers: a machine that does not is
  /// never shown as restarted nor as released, so this is null then, and null where the machine says nothing of them.
  HostHolds? get holds => _reachability == Reachability.connected ? _holds : null;

  /// The holds that stand on this machine now; null where it is not known.
  List<StartsHold>? get startsHeld => holds?.holds;

  /// Whether the machine does not answer, so that whether it was restarted, or let go, is not known.
  bool get holdsNotKnown => _reachability == Reachability.unreachable;

  /// Lets the hold [hold] go on this machine, as the person's Go on, asking nothing else of any other machine.
  ///
  /// A hold that no longer stands is read again and counts as lifted unless a newer one stands, which is then the
  /// outcome [GoOn.newerHold]; another refusal is [GoOn.refused] with the machine's words.
  Future<({GoOn outcome, String words})> goOn(StartsHold hold) async {
    final ReadsHolds lifting;
    switch (backend) {
      case final ReadsHolds reads:
        lifting = reads;
      default:
        return (outcome: GoOn.refused, words: '${backend.label} cannot be told to go on.');
    }
    try {
      await lifting.liftStartsHold(hold.kind, hold.id);
    } on LiftRefused catch (refusal) {
      if (!refusal.notHeld) return (outcome: GoOn.refused, words: '$refusal');
      await _readOnce();
      final standing = startsHeld;
      // Read again without an answer about the holds: whether it is lifted is not known, and it is never said lifted.
      if (standing == null) {
        return (outcome: GoOn.refused, words: '${backend.label} no longer said whether anything holds it back.');
      }
      final newer = standing.where((each) => each.kind == hold.kind && each.id != hold.id).isNotEmpty;
      return (outcome: newer ? GoOn.newerHold : GoOn.lifted, words: '');
    } on UnreadableAnswer catch (ex) {
      final words = '${lostContact(ex, backend.label)}. Whether the hold is lifted is not known.';
      _say(words, log: (LogLevel.warn, 'Whether a hold is lifted could not be read.'), error: ex);
      return (outcome: GoOn.refused, words: words);
    } on Disconnected catch (ex) {
      _lostContact(ex);
      return (outcome: GoOn.refused, words: status);
    } on FeatureNotSupported {
      return (outcome: GoOn.refused, words: '${backend.label} has no Go on; it needs a newer Porelo.');
    }
    _say('${machine ?? backend.label} goes on.', log: (LogLevel.info, 'A machine goes on after a hold.'));
    await _readOnce();
    return (outcome: GoOn.lifted, words: '');
  }

  /// Which machine this is.
  final FleetBackend backend;

  /// The machine's name as the window shows it, which its lines in the window's log carry; null where none is known.
  final String? machine;

  /// Whether the machine is a server prepared with no project: it has no daemon by design until a project is put on it,
  /// so it is never connected, never unreachable, and every word about its reach says [noProjectYet].
  final bool noProject;

  /// Told the container of each task the machine confirmed it removed.
  final void Function(String task)? onRemoved;

  /// Returns a transport refusal before any daemon open, including refresh and retry.
  final Future<String?> Function()? prepareConnection;

  bool _askedTry = false;

  /// Whether the last try was asked for and nothing has answered that yet; asking takes the answer.
  bool takeAskedTry() {
    final asked = _askedTry;
    _askedTry = false;
    return asked;
  }

  /// Whether a try nobody asked for may run [prepareConnection] now; the words why not, or null if it may.
  final String? Function()? mayPrepareOnItsOwn;

  /// The host transport state, separate from this daemon's readiness.
  final HostReachability? Function()? hostConnection;

  /// The public vault or transport refusal beside a reached host.
  final String? Function()? hostRefusal;

  /// The current SSH reachability for an imported host.
  HostReachability? get hostReachability => hostConnection?.call();

  /// The public transport or vault refusal, independent of daemon status.
  String? get hostProblem => hostRefusal?.call();

  /// The person's words for host reachability, when this is a card-based host.
  String? get hostState => switch (hostReachability) {
    HostReachability.reached => 'Reached',
    HostReachability.notReached => 'Not reached',
    HostReachability.waitingForKey => 'Waiting for your key',
    null => null,
  };

  /// How long to wait before trying a machine that stopped answering.
  final Duration retryAfter;

  /// How long after a start the machine's protections are asked a second time.
  final Duration protectionsAgainAfter;

  static const Duration _pastTheKeptAnswer = Duration(seconds: ContractCapabilities.keptSeconds + 1);

  /// Blocked connections on this machine, watched for as long as it is.
  ///
  /// Per machine and not per selection: a question has a deadline and is never asked twice, so a
  /// machine somebody happens not to be looking at is exactly the one whose work expires unseen.
  late final clearance = Clearance(called: shownOf);

  /// Messages on this machine that wait for a person, asked of the machine for as long as it is
  /// watched: a held message waits for somebody, and the machine nobody looks at is where it waits.
  final mailboxes = Mailboxes();

  /// What a person has to authorize on this machine before work can use it, for as long as it is
  /// watched: the question waits for somebody, and not only for whoever started the work.
  final authorizations = Authorizations();

  /// The pull requests open on this machine's host forge, for each project it carries, for as long as it is
  /// watched: each waits for a person's approval and merge there.
  final pullRequests = HostPullRequests();

  ServiceInfo? _info;
  StreamSubscription<List<Task>>? _watching;
  Timer? _retry;
  bool _disposed = false;

  Reachability _reachability = Reachability.connecting;

  /// Whether this machine has answered since this window opened.
  bool get answered => _answered;
  bool _answered = false;

  /// When the machine last gave this window its list of work, null where it has not yet.
  DateTime? get lastAnswered => _lastAnswered;
  DateTime? _lastAnswered;

  /// Why the machine is not to be called into now, kept while it is away and through each new try; null once it
  /// answered, or went away for another reason.
  NotNow? get notNow => _notNow;
  NotNow? _notNow;

  /// Whether it went away, or a try to reach it failed, and it has not answered since.
  bool get away => _away;
  bool _away = false;

  /// Whether the window tries it again by itself now, after it went away.
  bool get triedAgainOnItsOwn => _reachability == Reachability.connecting && _away && _triesOnItsOwn;
  bool _triesOnItsOwn = false;

  String _status = 'Starting up.';
  bool _busy = false;
  bool _live = false;
  List<Task> _tasks = const <Task>[];
  List<Project> _known = const <Project>[];
  String? _selectedProject;
  String? _selectedTask;
  Refusal? _refusal;
  final Map<String, String> _said = <String, String>{};

  /// Whether the backend is answering.
  Reachability get reachability => _reachability;

  /// Completes once connecting is over, answered or not: what asks the daemon right after a
  /// machine was added waits for this rather than asking a socket that is not open yet. A server with no project has
  /// nothing to ask and never connects, so it counts as asked at once.
  Future<void> untilAsked() {
    if (noProject || _reachability != Reachability.connecting) return Future<void>.value();
    final over = Completer<void>();
    void check() {
      if (_reachability == Reachability.connecting || over.isCompleted) return;
      removeListener(check);
      over.complete();
    }

    addListener(check);
    return over.future;
  }

  /// The last thing that happened, in words, for the status line.
  String get status => _status;

  /// The last thing an action on [task] came to, in words, or null when nothing was done to it.
  String? saidAbout(String task) => _said[task];

  /// Whether something is running now. Deliberately separate from [status], which has to stay
  /// readable while it does.
  bool get busy => _busy;

  /// Whether the task list is arriving by itself. False against a backend without `Watch`.
  bool get liveUpdates => _live;

  /// Whether the list stopped arriving by itself and the window opens the watch again by itself.
  bool get watchesAgain => _watchOver && retryAfter != Duration.zero;

  /// What the backend said it is, once connected.
  ServiceInfo? get info => _info;

  /// Whether the machine offers the function of the contract named [contract], as it last said; true while it never
  /// said, so nothing is taken for missing before it is known.
  bool offers(String contract) => _capabilities?.offers(contract) ?? true;

  /// What the machine last said it offers and protects; null while it never said.
  ContractCapabilities? get capabilities => _capabilities;
  ContractCapabilities? _capabilities;
  int _capabilitiesAsked = 0;

  /// Asks the machine anew what it offers and protects: a protection it could not probe in time is missing from one
  /// answer and there in the next. One that offers other functions than before was exchanged, and is connected to anew.
  /// What it said before stays where it does not answer.
  Future<void> readCapabilities() async {
    final reads = backend;
    if (reads is! ReadsCapabilities || _reachability != Reachability.connected) return;
    final asked = ++_capabilitiesAsked;
    final ContractCapabilities now;
    try {
      now = await (reads as ReadsCapabilities).capabilities();
    } on FeatureNotSupported {
      if (_disposed) return;
      return connect(onItsOwn: true);
    } on Exception catch (error) {
      windowLog.warn(
        'What ${backend.label} offers could not be read again: $error',
        machine: machine,
        sent: 'What a machine offers could not be read again.',
        error: error,
      );
      return;
    }
    // A later question, or a connection made meanwhile, answers later than this one.
    if (_disposed || asked != _capabilitiesAsked || _reachability != Reachability.connected) return;
    final was = _capabilities;
    if (was != null && !setEquals(was.functions, now.functions)) return connect(onItsOwn: true);
    _capabilities = now;
    if (was == null || !setEquals(was.protections, now.protections)) _notify();
  }

  /// Every task on the machine, as last answered.
  List<Task> get tasks => _tasks;

  /// The authoritative project list, without groups synthesized for orphaned tasks.
  List<Project> get listedProjects => List<Project>.unmodifiable(_known);

  /// When [listedProjects] was last read, by this computer's clock; null until it was on this connection.
  DateTime? get projectsReadAt => _projectsReadAt;
  DateTime? _projectsReadAt;

  /// Every project the daemon lists, each with the work under it.
  ///
  /// Asked for rather than derived from the task list. A project that has never run anything is
  /// invisible to a client that derives them, and that is the project most likely to need
  /// attention.
  List<ProjectOnScreen> get projects {
    final under = <String, List<Task>>{};
    for (final task in _tasks) {
      under.putIfAbsent(task.project, () => <Task>[]).add(task);
    }
    final screen =
        <ProjectOnScreen>[
          for (final project in _known)
            ProjectOnScreen(
              project: project,
              tasks: (under.remove(project.name) ?? <Task>[])..sort((a, b) => a.name.compareTo(b.name)),
            ),
        ]..sort(
          (a, b) => a.name == defaultProject
              ? -1
              : b.name == defaultProject
              ? 1
              : a.name.compareTo(b.name),
        );

    // Whatever is left belongs to no project the daemon lists — a task that recorded no project,
    // or one recorded under a name it no longer knows. Listing it is the point: work that belongs
    // nowhere is not work that stops existing.
    for (final orphaned in under.entries) {
      screen.add(
        ProjectOnScreen(
          project: Project(
            name: orphaned.key,
            securityClass: orphaned.value.first.securityClass,
            file: '',
            mirror: '',
            pending: 0,
            tasks: orphaned.value.length,
            running: orphaned.value.where((task) => task.running).length,
          ),
          tasks: orphaned.value..sort((a, b) => a.name.compareTo(b.name)),
          listed: false,
        ),
      );
    }
    return screen;
  }

  /// The selected project, or null before anything is chosen.
  ProjectOnScreen? get selectedProject {
    final name = _selectedProject;
    if (name == null) return null;
    for (final project in projects) {
      if (project.name == name) return project;
    }
    return null;
  }

  /// The selected task, or null when none is.
  Task? get selectedTask {
    final name = _selectedTask;
    if (name == null) return null;
    for (final task in _tasks) {
      if (task.name == name) return task;
    }
    return null;
  }

  /// Whether this connection's list of work has arrived: until then it answers and lists nothing,
  /// which is not a machine with nothing on it.
  bool get listRead => _listRead;
  bool _listRead = false;

  /// Whether a connection was made and what is there is being read for the first time on it.
  bool get opening => _opening;
  bool _opening = false;

  /// The work under the selected project.
  List<Task> get workInView => selectedProject?.tasks ?? const <Task>[];

  /// Opens the backend, reads what is there and follows it.
  Future<void> connect({bool onItsOwn = false}) async {
    if (noProject) return _say('$noProjectYet: this server has no daemon until a project is put on it.');
    if (!onItsOwn) _askedTry = true;
    _triesOnItsOwn = onItsOwn;
    _reachability = Reachability.connecting;
    _listRead = false;
    _protectionsAgain?.cancel();
    _followAgain?.cancel();
    _opening = true;
    _say('Connecting to ${backend.label}.', log: (LogLevel.debug, 'Connecting to a machine.'), onItsOwn: onItsOwn);
    try {
      final held = onItsOwn ? mayPrepareOnItsOwn?.call() : null;
      final transportRefusal = held ?? await prepareConnection?.call();
      if (_disposed) return;
      if (transportRefusal != null) {
        throw Disconnected(transportRefusal, reason: DisconnectionReason.setupRefused);
      }
      final info = await backend.open();
      if (_disposed) return;
      _info = info;
      _capabilities = info.capabilities;
      _capabilitiesAsked++;
      _retry?.cancel();
      _reachability = Reachability.connected;
      // The projects read on an earlier connection are no word on this one.
      _projectsReadAt = null;
      _answered = true;
      _away = false;
      _notNow = null;
      _say(
        'Connected to ${backend.label}, ${info.product} ${info.version}.',
        log: (LogLevel.info, 'Connected to a machine.'),
        onItsOwn: onItsOwn,
      );
      await _readLimits();
      if (_limitsProblem == null && _settingsProblem == null && !_firstLimits.isCompleted) _firstLimits.complete();
      if (_disposed) return;
      // Whatever its watches said before is asked again on this connection.
      pullRequests.reconnected();
      await _readOnce();
      _opening = false;
      _notify();
      // Dropped while it was connecting — a stored list replacing the machine the window opened
      // with does that. Following now would listen through what dispose() already closed.
      if (_disposed) return;
      _follow();
      clearance.watch(backend);
      mailboxes.watch(backend);
      authorizations.watch(backend);
    } on Disconnected catch (ex) {
      if (_disposed) return;
      _reachability = Reachability.unreachable;
      _notNow = ex is NotNow ? ex : null;
      _away = true;
      _opening = false;
      _holds = null;
      final why = ex.reasonWords;
      final about = hostReachability == HostReachability.reached || hostReachability == HostReachability.waitingForKey
          ? '$hostState: ${backend.label}. Daemon unavailable'
          : '${backend.label} cannot be reached';
      _say(
        // A VM the person stopped is no fault, so its own words stand alone.
        '${ex is NotNow && ex.stopped ? '' : '$about: '}$why${why.endsWith('.') ? '' : '.'}',
        log: ex is NotNow && ex.stopped
            ? (LogLevel.info, 'A VM or distribution is stopped.')
            : (LogLevel.warn, 'A machine could not be reached.'),
        onItsOwn: onItsOwn,
        diagnostic: ex.message,
        error: ex,
      );
      _tryAgainLater();
    } on StateError catch (ex) {
      if (_disposed) return;
      _reachability = Reachability.incompatible;
      _notNow = null;
      _opening = false;
      _say(ex.message, log: (LogLevel.warn, 'A machine does not fit this window.'), onItsOwn: onItsOwn, error: ex);
    }
  }

  /// Completes once a connection read the factors and the account settings, or the model is let go; a connection that
  /// failed, or could not read them, leaves it waiting for the next, so nothing that follows them starts on a default.
  Future<void> untilLimitsAsked() => _firstLimits.future;
  final Completer<void> _firstLimits = Completer<void>();

  /// Why its factors could not be read on the last connection, where they could not.
  String? get limitsProblem => _limitsProblem;
  String? _limitsProblem;

  /// Reads the machine's factors once per connection and keeps them for its name; a line Porelo itself would refuse,
  /// or no answer, is said and leaves the factors it gave before (1.0 for one never read). A machine that offers
  /// neither them nor the account settings is asked for neither, and nothing waits for them.
  Future<void> _readLimits() async {
    final name = machine;
    _limitsProblem = null;
    if (!offers(PoreloFunction.machine)) {
      _settingsProblem = null;
      return;
    }
    try {
      final line = await backend.limitsLine();
      final factors = LimitFactors.parse(line);
      if (name != null) machineLimits.keep(name, line, factors);
    } on FormatException catch (error) {
      _limitsProblem = 'it gave limits the window cannot read: ${error.message}';
      _say(
        '${backend.label} gave limits the window cannot read: ${error.message}',
        log: (LogLevel.warn, 'The limits of a machine could not be read.'),
        error: error,
      );
    } on UnreadableAnswer catch (error) {
      _limitsProblem = 'it gave limits the window cannot read: ${error.message}';
      _say(
        '${backend.label} gave limits the window cannot read: ${error.message}',
        log: (LogLevel.warn, 'The limits of a machine could not be read.'),
        error: error,
      );
    } on Exception catch (error) {
      // Not given this time: the factors it gave before stay, and the next connection asks again. What else this
      // connection does goes on, and fails by itself where the connection is gone.
      _limitsProblem = 'it did not give them: $error';
      _say(
        '${backend.label} did not give its limits: $error',
        log: (LogLevel.warn, 'A machine did not give its limits.'),
        error: error,
      );
    }
    await _readSettings();
  }

  /// Why the person's account settings could not be read on the last connection, where they could not.
  String? get settingsProblem => _settingsProblem;
  String? _settingsProblem;

  /// Reads the person's account settings once per connection, as the factors are read: one that failed is said and
  /// keeps what it gave before, none where it never gave them, and the connection goes on either way.
  Future<void> _readSettings() async {
    final name = machine;
    _settingsProblem = null;
    try {
      final settings = await backend.accountSettings();
      if (name != null) machineSettings.keep(name, settings);
    } on UnreadableAnswer catch (error) {
      _settingsProblem = 'it gave account settings the window cannot read: ${error.message}';
      _say(
        '${backend.label} gave account settings the window cannot read: ${error.message}',
        log: (LogLevel.warn, 'The account settings of a machine could not be read.'),
        error: error,
      );
    } on Exception catch (error) {
      _settingsProblem = 'it did not give them: $error';
      _say(
        '${backend.label} did not give its account settings: $error',
        log: (LogLevel.warn, 'A machine did not give its account settings.'),
        error: error,
      );
    }
  }

  /// Asks again now, for a backend that cannot tell us by itself.
  ///
  /// [quietly] is for asking again in the background: nothing said, nothing drawn as busy.
  Future<void> refresh({bool quietly = false}) async {
    if (_info == null) {
      await connect();
      return;
    }
    mailboxes.askAgain();
    pullRequests.askAgain();
    if (!quietly && _watchOver && _watching == null && !_opening && _reachability == Reachability.connected) {
      _watchFailures = 0;
      _follow();
    }
    if (quietly) {
      await _readOnce();
      return;
    }
    _busy = true;
    _notify();
    try {
      // Lost contact is said by the read, and a count of the tasks last known would replace it.
      if (!await _readOnce()) return;
      // Named for its machine: a count of none here read as none running while a host's task ran.
      _say(
        'Refreshed ${backend.label}: ${_tasks.length} ${_tasks.length == 1 ? 'task' : 'tasks'} there.',
        log: (LogLevel.info, 'A machine was read again.'),
      );
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Selects a project. Selecting never changes anything about it.
  void selectProject(String? name) {
    if (_selectedProject == name) return;
    _selectedProject = name;
    _selectedTask = null;
    _notify();
  }

  /// A `Stop` that refused, until it is answered or dismissed.
  Refusal? get refusal => _refusal;

  /// Stops a task, keeping it: its container is its workspace, and removing is [removeWork].
  Future<void> stopWork(String task) async {
    final shown = shownOf(task);
    await _acting(about: task, () async {
      _sayStopped(shown, await backend.stopTask(task));
      await _readOnce();
    });
  }

  /// Ends the open view of [task], whoever opened it: its viewer closes, the task goes on. Its row tells that it did.
  Future<void> closeView(String task) async {
    final shown = shownOf(task);
    await _acting(() async {
      try {
        await backend.closeView(task);
      } on DaemonRefusal catch (refused) {
        if (refused.name != 'ViewNotClosed') rethrow;
        _say(
          'The view of $shown did not end in time and may still be open. Close it again.',
          log: (LogLevel.warn, 'A view was not closed.'),
          error: refused,
        );
      }
      await _readOnce();
    });
  }

  /// Removes a task, or takes the refusal and keeps it for somebody to decide about.
  ///
  /// [rescue] pushes what it holds into the mirror first; [force] stops it if it runs and
  /// discards what never reached the gate. Neither is a default.
  Future<void> removeWork(String task, {bool rescue = false, bool force = false}) async {
    // Taken before the task leaves the list.
    final shown = shownOf(task);
    await _acting(about: task, () async {
      final result = await backend.removeTask(task, rescue: rescue ? true : null, force: force ? true : null);
      _say(
        removeWords(shown, result),
        log: result.removed ? (LogLevel.info, 'A task was removed.') : (LogLevel.warn, 'A task was not removed.'),
      );
      _refusal = result.removed ? null : Refusal(task: task, shown: shown, result: result);
      if (result.removed) onRemoved?.call(task);
      await _readOnce();
    });
  }

  /// Removes a task, stopping it first only once the machine has said it holds nothing.
  ///
  /// **Asked while it still runs.** A running task that holds work answers `HOLDS_WORK`, and the
  /// rescue that offers needs the container up; stopping first would leave nothing to rescue from.
  /// `STILL_RUNNING` means it holds nothing, so it is stopped and removed.
  Future<void> removeEvenIfRunning(String task) async {
    await removeWork(task);
    if (_refusal?.stillRunning ?? false) {
      _refusal = null;
      await stopAndRemove(task);
    }
  }

  /// Stops a task and then removes it: the answer to a removal refused because it still runs.
  Future<void> stopAndRemove(String task) async {
    await stopWork(task);
    await removeWork(task);
  }

  /// Takes a task down so it can be created again from scratch. Answers whether the way is clear.
  ///
  /// **The removal can refuse, and then nothing is started.** `Remove` answers `HOLDS_WORK` for a
  /// task with commits that never reached the gate; starting after it would lose the reason.
  ///
  /// The point of recreating is a **newly built environment**: a task keeps the image it started
  /// with, so picking up a new one means being created again rather than started again.
  ///
  /// [whyNot] is asked right before the removal, on the list as it was read after a stop: where it says why, nothing is
  /// removed and that is said.
  Future<bool> clearTheWayToRecreate(String task, {String? Function()? whyNot}) async {
    final shown = shownOf(task);
    var cleared = false;
    await _acting(about: task, () async {
      if (_tasks.any((each) => each.name == task && each.running)) {
        _sayStopped(shown, await backend.stopTask(task));
        // Not read, nobody knows whether it can be made again: why it was not read is said, and nothing is removed.
        if (!await _readOnce()) return;
      }
      if (whyNot?.call() case final why?) return _say('$shown was not removed: $why.');
      final removed = await backend.removeTask(task);
      _say(
        removeWords(shown, removed),
        log: removed.removed ? (LogLevel.info, 'A task was removed.') : (LogLevel.warn, 'A task was not removed.'),
      );
      _refusal = removed.removed ? null : Refusal(task: task, shown: shown, result: removed);
      cleared = removed.removed;
      await _readOnce();
    });
    return cleared && _refusal == null;
  }

  /// How [task] is started again, on every way there is: one made without a gate gets an empty folder again and names
  /// no repository; one that only reads names its kind, as a machine brings a task back only as the one it was made; every
  /// other one, and one whose kind the machine did not say, goes as it stands.
  ({bool noGate, bool readOnly, bool allRepositories, String? repository}) againAs(Task task) {
    if (task.madeWithoutAGate) return (noGate: true, readOnly: false, allRepositories: false, repository: null);
    final every = task.readsEveryRepository;
    return (
      noGate: false,
      readOnly: task.readsOneRepository,
      allRepositories: every,
      repository: every ? null : projectOf(task)?.repositoryOf(task),
    );
  }

  /// What is still to be said of the runtime before [task] is made or started again, or null where nothing is. **It
  /// stops no start**: a check that fails and a machine that does not know it both answer null. Nobody waits for it once
  /// [abandoned] completes.
  Future<RuntimeNotice?> runtimeNoticeBefore(Task task, {Future<void>? abandoned}) async {
    final project = projectNameOf(task);
    if (project == null) return null;
    final again = againAs(task);
    try {
      final answer = await backend.canStart(
        project: project,
        agent: task.agent.isEmpty ? null : task.agent,
        repository: again.repository,
        noGate: again.noGate,
        abandoned: abandoned,
      );
      return answer.runtimeNotice;
    } on Exception {
      return null;
    }
  }

  /// Why [task] is not taken down to be made again, or null where it can be: a machine without a gate makes only a task
  /// that has none, one without projects of its own none that only reads, and removing any other would lose it.
  String? whyNotRecreated(Task task) {
    if (_whyItsFolderIsLost(task) case final why?) return why;
    if (task.madeWithoutAGate) return null;
    final here = machine ?? 'the machine';
    if (task.readsOneRepository || task.readsEveryRepository) {
      return offers(PoreloFunction.projects) ? null : '$here could not start it there again as it was made';
    }
    if (offers(PoreloFunction.gate)) return null;
    return task.workspace == null
        ? '$here offers no gate and does not say how it was made, so it may not start there again'
        : '$here offers no gate, so it could not start there again as it was made';
  }

  /// Why making [task] again could lose the folder of the machine it was given, or null where it cannot: a machine that
  /// gives folders says of every task which one it has, or that it has none, unless it cannot read the task's record, and
  /// one that gives none cannot give it again.
  String? _whyItsFolderIsLost(Task task) {
    final here = machine ?? 'the machine';
    final gives = _capabilities?.offers(StartWork.hostFolderFunction) ?? false;
    return switch (task.hostFolder) {
      null when gives => '$here does not say whether it was given a folder, so it could start there again without it',
      final folder? when folder.isNotEmpty && !folder.startsWith('/') =>
        '$here does not say which folder it was given, so it could start there again without it',
      final folder? when !gives && folder.isNotEmpty =>
        'it was given the folder ${folderShown(folder)}, and $here does not offer to give it one again',
      _ => null,
    };
  }

  /// Why nothing here can name [task] to the machine for a start, or null where it can.
  String? whyNotNamed(Task task) => task.task.isEmpty
      ? 'the machine does not say its name within the project'
      : projectNameOf(task) == null
      ? 'the machine lists no project it could start in'
      : null;

  /// Starts a listed task: Start decides by its state, and what it did is said.
  Future<void> startAgain(Task task) async {
    final file = projectNameOf(task);
    if (file == null || task.task.isEmpty) {
      return _say(
        '${task.shown} was not started: ${whyNotNamed(task)}.',
        log: (LogLevel.warn, 'A task was not started.'),
      );
    }
    final again = againAs(task);
    await _acting(about: task.name, () async {
      final StartProgress started;
      try {
        started = await backend.startAgain(
          project: file,
          task: task.task,
          repository: again.repository,
          noGate: again.noGate,
          readOnly: again.readOnly,
          allRepositories: again.allRepositories,
        );
      } on Exception catch (refused) {
        // Only Start's refusals: a lost connection, an older machine, a timeout or a socket's fault goes on as before.
        if (!isStartRefusal(refused)) rethrow;
        // In the words every start path says a refusal in, never the wire's type name.
        _say(
          '${task.shown} was not started: '
          '${startRefusalWords(refused, machine: machine ?? 'the machine', called: calledIn(task.project), agentCalled: agentShown)}',
          log: (LogLevel.warn, 'A task was not started.'),
          error: refused,
        );
        return;
      }
      _say(startWords(task.shown, started, afterARestart: task.takenDownByARestart), log: _startLevel(started));
      await _readOnce();
    });
  }

  /// The project [task] belongs to, or null when nothing here knows it.
  Project? projectOf(Task task) =>
      projects.where((each) => each.name == task.project).map((each) => each.project).firstOrNull;

  /// The name every call takes for the project [task] belongs to, or null when the machine does
  /// not list that project — a task left over from one it no longer has.
  String? projectNameOf(Task task) => projects
      .where((each) => each.name == task.project && each.canStartWork)
      .map((each) => each.project.name)
      .firstOrNull;

  /// Puts a refusal away without acting on it, leaving the task exactly as it is.
  void letItBe() {
    if (_refusal == null) return;
    _refusal = null;
    _notify();
  }

  /// Runs one action, keeping the interface honest about what happened either way.
  ///
  /// [about] keeps the outcome with that task too, for a view that shows no status line.
  Future<void> _acting(Future<void> Function() action, {String? about}) async {
    _busy = true;
    _notify();
    try {
      await action();
    } on UnreadableAnswer catch (ex) {
      _say(
        '${lostContact(ex, backend.label)}.',
        log: (LogLevel.warn, 'An answer of a machine could not be read.'),
        error: ex,
      );
    } on Disconnected catch (ex) {
      _lostContact(ex);
    } on DaemonRefusal catch (ex) {
      // A named refusal from the daemon is an answer. It gets said, not swallowed.
      _say('Refused: ${ex.name}.', log: (LogLevel.warn, 'A machine refused.'), error: ex);
    } on FeatureNotSupported catch (ex) {
      _say('$ex', log: (LogLevel.warn, 'A machine does not offer what was asked.'), error: ex);
    } finally {
      if (about != null) _said[about] = _status;
      _busy = false;
      _notify();
    }
  }

  /// Selects a piece of work under the selected project.
  ///
  /// A name that is not there yet is allowed: a selection restored from the last run arrives
  /// before the machine has answered, and [_adopt] drops one that turns out not to exist.
  void selectTask(String? name) {
    if (_selectedTask == name) return;
    _selectedTask = name;
    _notify();
  }

  bool _readingProjects = false;

  /// Asks for the project list again, at most one at a time.
  ///
  /// `Watch` can push several changes in a row; overlapping reads would answer out of order and
  /// leave the older one on screen.
  Future<void> _readProjectsAgain() async {
    if (_readingProjects) return;
    _readingProjects = true;
    try {
      _known = await backend.projects();
      _projectsReadAt = DateTime.now();
      _followPullRequests();
      await _readTheVault();
      _notify();
    } on UnreadableAnswer catch (ex) {
      // The watch says nothing of this: what was read before stays, and the next change asks again.
      windowLog.warn(
        '${lostContact(ex, backend.label)}.',
        machine: machine,
        sent: 'An answer of a machine could not be read.',
        error: ex,
      );
    } on DaemonRefusal catch (ex) {
      // A machine being shut down answers so: what was read before stays, and the next change asks again.
      windowLog.warn(
        '${backend.label} did not list its projects: ${ex.name}.',
        machine: machine,
        sent: 'A machine did not list its projects.',
        error: ex,
      );
    } on Disconnected {
      // The watch reports a lost connection; this one staying quiet keeps one event from being
      // announced twice.
    } finally {
      _readingProjects = false;
    }
  }

  /// Reads the projects and tasks again; false where contact was lost or an answer could not be read, which it then
  /// says.
  Future<bool> _readOnce() async {
    try {
      // Nothing refreshes the project list on its own — `WatchProjects` is not used yet — so it is
      // asked for again beside the tasks, after anything that would have changed it.
      _known = await backend.projects();
      _projectsReadAt = DateTime.now();
      _followPullRequests();
      final heard = _heard;
      final tasks = await backend.tasks();
      // What the machine pushed meanwhile may be newer than this answer, and what is newer still is pushed too.
      if (heard == _heard) _adopt(tasks);
      await _readTheVault();
      windowLog.debug(
        'Asked ${backend.label} for its projects and tasks: ${_known.length} projects, ${_tasks.length} tasks.',
        machine: machine,
        sent: 'Asked a machine for its projects and tasks.',
      );
      return true;
    } on UnreadableAnswer catch (ex) {
      // It is there: what was read before stays, and the rest of the connection goes on.
      _say(
        '${lostContact(ex, backend.label)}.',
        log: (LogLevel.warn, 'An answer of a machine could not be read.'),
        error: ex,
      );
      return false;
    } on Disconnected catch (ex) {
      _lostContact(ex);
      return false;
    }
  }

  /// The path of this machine's vault while it does not read open and work here has a conversation, whose messages then
  /// wait, empty where the machine names no path; null while none is known to wait for it.
  String? get lockedVault => _hasAConversation ? _lockedVault : null;
  String? _lockedVault;
  int _vaultAsked = 0;

  bool get _hasAConversation => _tasks.any((task) => task.conversation != null);

  Future<void> _readTheVault() async {
    if (_disposed) return;
    final was = _lockedVault;
    final asked = ++_vaultAsked;
    if (!_hasAConversation || !offers(PoreloFunction.vault)) {
      _lockedVault = null;
    } else {
      try {
        final vault = await backend.credentials();
        // An older answer never replaces a newer one: the vault may have been opened between them.
        if (_disposed || asked != _vaultAsked) return;
        _lockedVault = vault.readable ? null : vault.vault;
      } on Exception catch (error) {
        if (error is Disconnected && error is! UnreadableAnswer) rethrow;
        // Not known this time: what was known stays, and the next read asks again.
        windowLog.warn(
          'Whether the vault is open could not be read: $error',
          machine: machine,
          sent: 'Whether a vault is open could not be read.',
          error: error,
        );
      }
    }
    if (was != _lockedVault) _notify();
  }

  void _follow() {
    _followAgain?.cancel();
    _watching?.cancel();
    _watching = backend.watch().listenApart(
      (tasks) {
        final afterFailures = _watchFailures > 0;
        _watchOver = false;
        _watchFailures = 0;
        _live = true;
        _heard++;
        _adopt(tasks);
        // A project's counts — how much work, how much of it running, how much waiting at the
        // gate — are the daemon's, and `WatchProjects` is not used yet. `Watch` is the only signal
        // that work moved, so it is also the signal that those counts are stale. Without this the
        // work pane updated and the row above it did not.
        unawaited(_readProjectsAgain());
        // What failed may have been the machine's Porelo being exchanged.
        if (afterFailures) unawaited(readCapabilities());
      },
      onError: (Object error) {
        // Over at its error, whenever its end follows: nothing of this watch is heard after it. Not by `cancelOnError`,
        // which tells of the error only once the cancelling is done, and that may wait for a machine that is gone.
        _watching?.cancel();
        _watching = null;
        if (error is FeatureNotSupported) {
          // Per feature, not per connection: this backend is older, so the list stops arriving
          // by itself and everything else carries on; it is not asked for a watch again on this connection.
          _live = false;
          _watchOver = false;
          _say(
            'This machine\'s Porelo cannot push changes; refresh to see them.',
            log: (LogLevel.info, 'A machine cannot push changes.'),
          );
          return;
        }
        if (error is Disconnected && error is! UnreadableAnswer) {
          _lostContact(error);
          return;
        }
        _watchFailures++;
        _followLater(_pauseAfterFailures, failed: true);
        final words = error is UnreadableAnswer ? '${lostContact(error, backend.label)}.' : '$error';
        if (_watchFailures == 1) {
          _say('Watching failed: $words', log: (LogLevel.warn, 'Watching a machine failed.'), error: error);
        } else {
          // Said once for a row of failures; the log has every one.
          windowLog.warn('Watching failed: $words', machine: machine, sent: 'Watching a machine failed.', error: error);
        }
      },
      onDone: () {
        _watching = null;
        _followLater(retryAfter, failed: false);
      },
    );
  }

  /// Opens the watch again after [pause], and reads the projects anew.
  ///
  /// A watch the daemon ended with a final reply, or that [failed], pushes nothing more, and the project list would
  /// stay as it was, a token wait the machine has ended since included. The pause keeps a daemon that ends every watch
  /// at once from being asked in a loop.
  void _followLater(Duration pause, {required bool failed}) {
    _live = false;
    _followAgain?.cancel();
    // A connection that is being made, or made anew, watches by itself.
    if (_disposed || _opening || _reachability != Reachability.connected) return;
    _watchOver = true;
    _notify();
    if (retryAfter == Duration.zero) return;
    _followAgain = Timer(
      retryWait(pause, machine: machine),
      apart('follow', () {
        if (_disposed || _reachability != Reachability.connected) return;
        _follow();
        // A daemon may send nothing on a watch until the work changes: what changed while none was open is read now.
        unawaited(_readProjectsAgain());
        // What ended the watch may have been the machine's Porelo being exchanged; after a failure that is asked
        // once a list arrives, since asking may connect anew and so watch again without the pause.
        if (!failed) unawaited(readCapabilities());
      }),
    );
  }

  /// Whether the last watch ended or failed and no list arrived since.
  bool _watchOver = false;

  /// How many watches failed in a row, without a list between them.
  int _watchFailures = 0;

  static const Duration _longestPause = Duration(minutes: 1);

  /// The wait after the last of [_watchFailures]: [retryAfter] after the first, doubled by each further one.
  Duration get _pauseAfterFailures {
    var pause = retryAfter;
    for (var each = 1; each < _watchFailures && pause < _longestPause; each++) {
      pause *= 2;
    }
    return pause < _longestPause ? pause : _longestPause;
  }

  Timer? _followAgain;

  /// How many lists the machine pushed.
  int _heard = 0;

  List<RunningStart>? _starts;

  /// The starts the machine lists beside [tasks], of the same answer; null where it says nothing of them.
  List<RunningStart>? get starts => _starts;

  /// The tasks whose start this window saw end well, by name and when they came up, until their terminal is opened.
  final _ready = <(String, String)>{};

  RunningStart? _startOf(Task task, {required bool failed}) => _starts
      ?.where((each) => each.failed == failed && each.isOf(name: task.name, project: task.project, task: task.task))
      .firstOrNull;

  /// What to call the task whose container is [name] for a person: as the machine lists it or its start, else as it was
  /// last listed here, else [name] by the rules of [taskNameShown]. **Never what a call takes**, and never asked with a
  /// task's name within its project: that is [shownOfTask].
  String shownOf(String name) =>
      _tasks.where((each) => each.name == name).firstOrNull?.shown ??
      _starts?.where((each) => each.container == name).firstOrNull?.shown ??
      _lastShown[name] ??
      taskNameShown([name]);

  /// What to call the task named [task] within [project] for a person: as the machine lists it or its start, else that
  /// name by the rules of [taskNameShown]. **Never asked with a container's name**: that is [shownOf].
  String shownOfTask({required String project, required String task}) =>
      _tasks.where((each) => each.project == project && each.task == task).firstOrNull?.shownInItsProject ??
      _starts?.where((each) => each.project == project && each.task == task).firstOrNull?.shown ??
      taskNameShown([task]);

  /// [shownOfTask] for words that name tasks of the project [home] unless they say another.
  TaskCalled calledIn(String home) =>
      (task, {project}) => shownOfTask(project: project ?? home, task: task);

  /// What each task that left the list was called while it stood there: what is said of it afterwards names it so.
  final _lastShown = <String, String>{};

  Map<String, String> _agentNames = const {};

  /// Takes what the machine calls its [agents], for whoever shows one.
  void nameAgents(List<Agent> agents) {
    final names = {
      for (final each in agents)
        if (each.label.trim().isNotEmpty) each.name: lineShownWithin(each.label.trim(), 200),
    };
    if (mapEquals(names, _agentNames)) return;
    _agentNames = names;
    _notify();
  }

  /// What to call [agent] for a person: the name its machine gives it, else the word itself.
  String agentShown(String agent) => _agentNames[agent] ?? lineShownWithin(agent, 200);

  /// Whether [task] is being started now, so that it is not up yet, though its container may be.
  bool isStarting(Task task) => _startOf(task, failed: false) != null;

  /// The failed start that left [task] behind; null where there is none.
  RunningStart? failedStartOf(Task task) => switch (_startOf(task, failed: true)) {
    // By its container alone: another task of that name, which stood before, did not fail.
    final start? when start.container != null => start,
    _ => null,
  };

  /// Whether [task] came up while this window watched and nobody opened its terminal here since.
  bool isReady(Task task) => _ready.contains((task.name, task.since)) && !isStarting(task);

  /// Whether [task] has no session yet, as far as this window knows: it starts, or came up and nobody opened it here.
  bool awaitsFirstTerminal(Task task) => isStarting(task) || isReady(task);

  /// Takes that the terminal of [task] was opened: it is no longer new to the person.
  void terminalOpened(Task task) {
    if (_ready.remove((task.name, task.since))) _notify();
  }

  void _adoptStarts(List<Task> tasks) {
    final before = _starts ?? const <RunningStart>[];
    final now = switch (backend) {
      final ReadsStarts reads => reads.startsWith(tasks),
      _ => null,
    };
    _starts = now;
    for (final each in before) {
      if (each.failed || now == null || now.any((other) => other.id == each.id)) continue;
      final up = tasks
          .where(
            (task) =>
                task.running &&
                task.mode != Mode.unattended &&
                each.isOf(name: task.name, project: task.project, task: task.task),
          )
          .firstOrNull;
      if (up != null) _ready.add((up.name, up.since));
    }
    _ready.removeWhere((key) => !tasks.any((task) => task.running && (task.name, task.since) == key));
  }

  /// Ends [start] on this machine, whoever began it, and says what became of it.
  Future<void> stopStart(RunningStart start) async {
    final name = lineShownWithin(start.shown, 80);
    await _acting(() async {
      final said = await switch (backend) {
        final ReadsStarts reads => reads.stopStart(start.id),
        _ => throw const FeatureNotSupported('StopStart'),
      };
      _say(
        said.stopped
            ? 'The start of $name was stopped.'
            : said.over
            ? 'The start of $name was over already.'
            : 'The start of $name was not stopped${said.detail.isEmpty ? '.' : ': ${saidShown(said.detail)}'}',
        log: (LogLevel.info, 'The stop of a start was answered.'),
      );
      await _readOnce();
    });
  }

  void _adopt(List<Task> tasks) {
    final endedBefore = {
      for (final task in _tasks)
        if (task.running) (task.name, task.since): task.activity == Activity.ended,
    };
    // Connecting has asked before the first list came. A start, wherever it was made, may have given the machine a
    // protection back, or be the first to run without one. A run begun again in a container still up is a start too.
    final started =
        _listRead &&
        tasks.any(
          (task) =>
              task.running &&
              switch (endedBefore[(task.name, task.since)]) {
                null => true,
                final ended => ended && task.activity != Activity.ended,
              },
        );
    for (final each in _tasks) {
      if (!tasks.any((task) => task.name == each.name)) _lastShown[each.name] = each.shown;
    }
    _adoptStarts(tasks);
    _tasks = tasks;
    _listRead = true;
    _lastAnswered = DateTime.now();
    // A selection that no longer exists is dropped rather than left pointing at nothing.
    final projectNames = projects.map((project) => project.name).toSet();
    if (_selectedProject != null && !projectNames.contains(_selectedProject)) {
      _selectedProject = null;
      _selectedTask = null;
    }
    if (_selectedTask != null && !tasks.any((task) => task.name == _selectedTask)) {
      _selectedTask = null;
    }
    _notify();
    if (started) _askTheProtectionsAgain();
  }

  /// Asks for the protections after a start, and once more when an answer the machine still kept from before it has run
  /// out.
  void _askTheProtectionsAgain() {
    if (backend is! ReadsCapabilities) return;
    unawaited(readCapabilities());
    _protectionsAgain?.cancel();
    _protectionsAgain = Timer(protectionsAgainAfter, apart('protections', () => unawaited(readCapabilities())));
  }

  Timer? _protectionsAgain;

  /// Watches the pull requests of every project this machine carries a repository of, as a host of it.
  void _followPullRequests() {
    if (_disposed || _reachability != Reachability.connected) return;
    pullRequests.follow(backend, <Project>[
      if (offers(PoreloFunction.gate))
        for (final project in _known)
          if (project.repositoryStates.any((repository) => repository.carriedHere == true)) project,
    ]);
  }

  void _lostContact(Disconnected ex) {
    if (_disposed) return;
    // The last known list is kept on purpose. Clearing it would show a machine with nothing
    // running on it, which is the one reading a lost tunnel must never produce.
    _reachability = Reachability.unreachable;
    _notNow = ex is NotNow ? ex : null;
    _away = true;
    _holds = null;
    _live = false;
    // The reconnect watches anew, so nothing else does.
    _followAgain?.cancel();
    _watching?.cancel();
    _watching = null;
    _watchOver = false;
    _watchFailures = 0;
    pullRequests.lostContact();
    final why = ex.reasonWords;
    _say(
      '${backend.label} stopped answering: $why${why.endsWith('.') ? '' : '.'}',
      log: (LogLevel.warn, 'A machine stopped answering.'),
      diagnostic: ex.message,
      error: ex,
    );
    _tryAgainLater();
  }

  /// Tries again on its own, so a tunnel coming back does not need anybody to notice.
  ///
  /// A cut stream is resumed rather than left dead: reconnecting reads the list again and starts
  /// watching again, which is the whole of what was lost.
  void _tryAgainLater() {
    if (_disposed || _retryPaused || retryAfter == Duration.zero) return;
    _retry?.cancel();
    _retry = Timer(
      retryWait(retryAfter, machine: machine),
      apart('reconnect', () {
        if (_disposed) return;
        unawaited(connect(onItsOwn: true));
      }),
    );
  }

  bool _retryPaused = false;

  /// Stops reconnect timers while the window observing this connection is detached.
  void pauseAutomaticRetry() {
    _retryPaused = true;
    _retry?.cancel();
    _retry = null;
  }

  /// Resumes a disconnected machine when a window starts observing it again.
  void resumeAutomaticRetry() {
    if (!_retryPaused) return;
    _retryPaused = false;
    if (_reachability == Reachability.unreachable) _tryAgainLater();
  }

  /// Says something in the status line, for an action that happened elsewhere.
  void say(String words) => _say(words);

  /// Says what a stop did: at WARN unless it stopped the task and left nothing running.
  void _sayStopped(String shown, Stopped result) {
    final clean = result.outcome == Outcome.stopped && (result.surviving ?? 0) == 0 && result.survivors.isEmpty;
    _say(
      stopWords(shown, result),
      log: clean ? (LogLevel.info, 'A task was stopped.') : (LogLevel.warn, 'A task was not stopped whole.'),
    );
  }

  /// INFO for a start that worked or found the task running, WARN for a failure, a refusal or a partial start.
  static (LogLevel, String) _startLevel(StartProgress result) {
    const worked = (LogLevel.info, 'A task was started.');
    const failed = (LogLevel.warn, 'A task was not started, or not whole.');
    final started = result.helpersStarted;
    final recorded = result.helpersRecorded;
    return switch (result.action) {
      null => (result.exitCode ?? 0) == 0 ? worked : failed,
      StartAction.resume when started != null && recorded != null && started < recorded => failed,
      StartAction.resume || StartAction.rerun || StartAction.create || StartAction.running => worked,
      _ => failed,
    };
  }

  /// Puts [status] on the status line and, where [log] gives a level and the sentence a collector is told, into the
  /// window's log. Adds [diagnostic] only when it is not already in [status].
  ///
  /// A line of a try nobody asked for ([onItsOwn]) is not logged in the same words as the last one: a machine that
  /// stays unreachable is tried every few seconds, and its log would hold nothing else. What a person asked for is
  /// logged every time.
  void _say(String status, {(LogLevel, String)? log, bool onItsOwn = false, String? diagnostic, Object? error}) {
    _status = status;
    if (log case (final level, final sent)? when !(onItsOwn && status == _lastLogged)) {
      if (level != LogLevel.debug) _lastLogged = status;
      final words = diagnostic == null || status.contains(diagnostic) ? status : '$status $diagnostic';
      windowLog.write(level, words, machine: machine, sent: sent, error: error);
    }
    _notify();
  }

  String? _lastLogged;

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (!_firstLimits.isCompleted) _firstLimits.complete();
    _retry?.cancel();
    _followAgain?.cancel();
    _protectionsAgain?.cancel();
    _watching?.cancel();
    unawaited(_holdsListening?.cancel());
    clearance
      ..removeListener(_notify)
      ..dispose();
    mailboxes
      ..removeListener(_notify)
      ..dispose();
    authorizations
      ..removeListener(_notify)
      ..dispose();
    pullRequests
      ..removeListener(_notify)
      ..dispose();
    super.dispose();
  }
}
