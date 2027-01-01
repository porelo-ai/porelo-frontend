import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:porelo_contracts_daemon/agents.dart';
import 'package:porelo_contracts_daemon/egress.dart';
import 'package:porelo_contracts_daemon/gate.dart';
import 'package:porelo_contracts_daemon/machine.dart';
import 'package:porelo_contracts_daemon/projects.dart';
import 'package:porelo_contracts_daemon/task_care.dart';
import 'package:porelo_contracts_daemon/task_control.dart';
import 'package:porelo_contracts_daemon/task_files.dart';
import 'package:porelo_contracts_daemon/task_history.dart';
import 'package:porelo_contracts_daemon/task_reports.dart';
import 'package:porelo_contracts_daemon/vault.dart';

import 'mock_daemon.dart';

/// A machine, answered by a [MockDaemon] the way a real one would answer.
///
/// The point is that it **acts on what it is told**, rather than returning a fixed answer to each
/// method. A stand-in that says a task was removed and then goes on listing it makes a working
/// interface look like one where nothing happens — which is exactly how that was found, by hand,
/// after the tests were green.
///
/// Shared by `tool/mock_daemon.dart`, which is what a person opens the interface against, and by
/// the tests that hold this to the behavior the interface is built on. One stand-in with one
/// behavior: two would drift, and a drifted mock is worse than no mock.
class MockMachine {
  /// Puts a machine behind [daemon].
  ///
  /// [situation] is one of the names in [situations]. [pace] is how fast a launch prints — a real
  /// one takes minutes, a person watching wants to see the lines arrive, and a test wants neither.
  MockMachine(
    this.daemon, {
    this.situation = 'work',
    this.pace = const Duration(milliseconds: 400),
    List<({String name, String url, String commit})> seededProjects = const [],
  }) {
    _seeded.addAll(seededProjects);
    tasks = const {'empty', 'host'}.contains(situation) ? <MockTask>[] : _aMachineWithWorkOnIt();
    if (situation == 'host') _waiting.clear();
    if (situation == 'pull-request') {
      // Its agent said its work is done, and it rests with its container up.
      tasks.add(
        MockTask('porelo-checkout-done', 'checkout', activity: 'DONE', mode: 'SHELL', minutesAgo: 30)..state = 'done',
      );
    }
    daemon.version = '0.1.0+mock';
    // A function without a contract of its own.
    daemon.offered = {...daemon.offered, 'HostDirectory'};
    daemon.method('List', (_) => _listAnswer.toJson());
    _answers('LiftStartsHold', LiftStartsHoldRequest.fromJson, (asked) => _liftStartsHold(asked).toJson());
    daemon.method('Agents', (_) => _agents.toJson());
    // pushes, not stream: Watch never ends, and a held-back stream would deliver every change one
    // change late.
    daemon.pushes('Watch', (_) async* {
      yield _snapshot.toJson();
      yield* _changes.stream.map((change) => change.toJson());
    });
    daemon.stream(
      'Start',
      (parameters) => _launch(_asked(StartRequest.fromJson, parameters)).map((each) => each.toJson()),
      isFinal: (reply) => switch (StartAnswer.fromJson(reply)) {
        StartAnswer(exitCode: _?) || StartAnswer(action: _?) => true,
        _ => false,
      },
    );
    daemon.stream(
      'StartReview',
      (parameters) => _startReview(_asked(StartReviewRequest.fromJson, parameters)).map((each) => each.toJson()),
      isFinal: (reply) => StartReviewAnswer.fromJson(reply).start.exitCode != null,
    );
    _answers('Stop', StopRequest.fromJson, (asked) => _stop(asked).toJson());
    // The demo's finite output ends on its last chunk, without repeating that chunk as a final reply.
    daemon.stream('Tail', (parameters) => _tail(_asked(TailRequest.fromJson, parameters)).map((each) => each.toJson()));
    _answers('Logs', LogsRequest.fromJson, (asked) => _logs(asked).toJson());
    _answers('LogBefore', LogBeforeRequest.fromJson, (asked) => _logBefore(asked).toJson());
    _answers('Screen', ScreenRequest.fromJson, (asked) => _screen(asked).toJson());
    _answers('ScreenBefore', ScreenBeforeRequest.fromJson, (asked) => _screenBefore(asked).toJson());
    daemon.method('Projects', (_) => ProjectsAnswer(projects: _projects).toJson());
    daemon.method('Sets', (_) => _sets.toJson());
    _answers('Egress', EgressRequest.fromJson, (asked) => _egress(asked).toJson());
    _answers('SetEgress', SetEgressRequest.fromJson, (asked) => _setEgress(asked).toJson());
    _answers('WidenTask', WidenTaskRequest.fromJson, (asked) => _widenTask(asked).toJson());
    _answers('Pending', PendingRequest.fromJson, (asked) => _pending(asked).toJson());
    _answers('Review', ReviewRequest.fromJson, (asked) => _review(asked).toJson());
    _answers('ReviewPage', ReviewPageRequest.fromJson, (asked) => _reviewPage(asked).toJson());
    _answers('ReviewSummary', ReviewSummaryRequest.fromJson, (asked) => _reviewSummary(asked).toJson());
    _answers('Approve', ApproveRequest.fromJson, (asked) => _approve(asked).toJson());
    _answers('Reject', RejectRequest.fromJson, (asked) => _reject(asked).toJson());
    _answers('Landed', LandedRequest.fromJson, (asked) => _landed(asked).toJson());
    _answers('ReviewOpen', ReviewOpenRequest.fromJson, (asked) => _reviewOpen(asked).toJson());
    // Prompts streams and only streams: answering it once would look like it worked and then
    // deliver nothing ever again.
    daemon.pushes('Prompts', (_) async* {
      // Anything raised before anybody was watching is handed over first. A real daemon has the
      // task blocked and waiting either way; without this a test would have to win a race that
      // says nothing about the interface.
      for (final asked in _raisedBeforeAnybodyWatched) {
        yield asked.toJson();
      }
      _raisedBeforeAnybodyWatched.clear();
      _watched = true;
      yield* _asking.stream.map((asked) => asked.toJson());
    });
    _answers('Decide', DecideRequest.fromJson, (asked) => _decide(asked).toJson());
    _answers('PullRequests', PullRequestsRequest.fromJson, (asked) => _pullRequests(asked).toJson());
    // pushes, not stream: a watch of a forge does not end, and a held-back stream would say a merge one change late.
    daemon.pushes('WatchPullRequests', (parameters) async* {
      final project = _asked(WatchPullRequestsRequest.fromJson, parameters).project;
      yield WatchPullRequestsAnswer(pullRequests: _openPullRequests(project), ended: const []).toJson();
      yield* _pullRequestChanges.stream.where((change) => change.$1 == project).map((change) => change.$2.toJson());
    });
    _answers('Remove', RemoveRequest.fromJson, (asked) => _remove(asked).toJson());
    _answers('Reports', ReportsRequest.fromJson, (asked) => _reports(asked).toJson());
    // pushes, not stream: Shown follows a task's drafts until its reader leaves, also after the task is removed.
    daemon.pushes(
      'Shown',
      (parameters) => _shownWatch(_asked(ShownRequest.fromJson, parameters)).map((each) => each.toJson()),
    );
    _answers('ShownContent', ShownContentRequest.fromJson, (asked) => _shownContent(asked).toJson());
    _answers('Panic', PanicRequest.fromJson, (asked) => _panic(asked).toJson());
    _answers('RemoveProject', RemoveProjectRequest.fromJson, (asked) => _deleteProject(asked).toJson());
    _answers('RefreshTask', RefreshTaskRequest.fromJson, (asked) => _refreshTask(asked).toJson());
    daemon.method('Doctor', (_) => _doctor.toJson());
    daemon.method('Providers', (_) => _providers.toJson());
    _answers('ImportCredential', ImportCredentialRequest.fromJson, (asked) => _importCredential(asked).toJson());
    daemon.method(
      'CredentialReceiver',
      (_) =>
          const CredentialReceiverAnswer(outcome: 'READY', key: 'bW9jay1rZXk=', until: '2099-01-01T00:00:00Z').toJson(),
    );
    _answers('SealCredential', SealCredentialRequest.fromJson, (asked) => _sealCredential(asked).toJson());
    daemon.method(
      'ImportableCredentials',
      (_) => const ImportableCredentialsAnswer(rows: [_theKeyItsAgentHolds]).toJson(),
    );
    // A stand-in has nothing to open: what arrives is taken as stored.
    daemon.method('ReceiveCredential', (_) => const ReceiveCredentialAnswer(outcome: 'STORED', detail: '').toJson());
    // Which node this is. Random per mock instance, so two mocks are two nodes and one mock
    // reached twice is one — which is the thing a client has to be able to tell.
    daemon.method('Node', (_) => NodeAnswer(id: _nodeId, matrixPort: 8008).toJson());
    daemon.rooms['checkout/$_planChat'] = MockRoom('#porelo-checkout-$_planChat:localhost');
    _answers('Backups', BackupsRequest.fromJson, (asked) => _backups(asked).toJson());
    _answers('WorkHeld', WorkHeldRequest.fromJson, (asked) => _workHeld(asked).toJson());
    _answers('ImageSettings', ImageSettingsRequest.fromJson, (asked) => _imageSettings(asked).toJson());
    _answers('Folder', FolderRequest.fromJson, (asked) => _folder(asked).toJson());
    _answers('Checkout', CheckoutRequest.fromJson, (asked) => _checkout(asked).toJson());
    _answers('FirstStart', FirstStartRequest.fromJson, (asked) => _firstStart(asked).toJson());
    _answers('ConfirmFirstStart', ConfirmFirstStartRequest.fromJson, (asked) => _confirmFirstStart(asked).toJson());
    _answers('DeleteBackup', DeleteBackupRequest.fromJson, (asked) => _deleteBackup(asked).toJson());
    _answers('RestoreBackup', RestoreBackupRequest.fromJson, (asked) => _restoreBackup(asked).toJson());
    _answers('SyncUpstream', SyncUpstreamRequest.fromJson, (asked) => _syncUpstream(asked).toJson());
    _answers('NarrowTask', NarrowTaskRequest.fromJson, (asked) => _narrowTask(asked).toJson());
    _answers('SetClearance', SetClearanceRequest.fromJson, (asked) => _setClearance(asked).toJson());
    daemon.stream(
      'Prepare',
      (parameters) => _prepare(_asked(PrepareRequest.fromJson, parameters)).map((each) => each.toJson()),
    );
    daemon.stream(
      'PushToCentral',
      (parameters) => _pushToCentral(_asked(PushToCentralRequest.fromJson, parameters)).map((each) => each.toJson()),
      isFinal: (reply) => PushToCentralAnswer.fromJson(reply).pushed != null,
    );
    _answers('Label', LabelRequest.fromJson, (asked) => _label(asked).toJson());
    _answers('HandIn', HandInRequest.fromJson, (asked) => _handIn(asked).toJson());
    _answers('TakeBack', TakeBackRequest.fromJson, (asked) => _takeBack(asked).toJson());
    _answers('FilesOf', FilesOfRequest.fromJson, (asked) => _filesOf(asked).toJson());
    _answers('TakeOut', TakeOutRequest.fromJson, (asked) => _takeOut(asked).toJson());
    _answers('HandIns', HandInsRequest.fromJson, (asked) => _handIns(asked).toJson());
    _answers('CanStart', CanStartRequest.fromJson, (asked) => _canStart(asked).toJson());
    daemon.method('Credentials', (_) => _credentials.toJson());
    daemon.method('CredentialDeclare', (parameters) => _credentialDeclare(parameters).toJson());
    _answers('CredentialForget', CredentialForgetRequest.fromJson, (asked) => _credentialForget(asked).toJson());
    _answers('CredentialCheck', CredentialCheckRequest.fromJson, (asked) => _credentialCheck(asked).toJson());
    daemon.method('SshKeys', (_) => const SshKeysAnswer(keys: _sshKeys).toJson());
    daemon.method('Lock', (_) => _lock().toJson());
    _answers('EnrollDevice', EnrollDeviceRequest.fromJson, (asked) => _enrollDevice(asked).toJson());
    daemon.method('Keyslots', (_) => KeyslotsAnswer(slots: _slotListing).toJson());
    _answers('RevokeKeyslot', RevokeKeyslotRequest.fromJson, (asked) => _revokeKeyslot(asked).toJson());
    _answers('UnlockWithShare', UnlockWithShareRequest.fromJson, (asked) => _unlockWithShare(asked).toJson());

    if (situation == 'no-watch') daemon.remove('Watch');
  }

  /// What is still to be said before the first task under a weaker runtime starts here; a start that names its id
  /// takes it away.
  RuntimeNotice? runtimeNotice;

  /// Has the call [name] answered by [answer], given the request as [read] reads it.
  void _answers<R>(String name, R Function(Object?) read, Map<String, Object?> Function(R asked) answer) =>
      daemon.method(name, (parameters) => answer(_asked(read, parameters)));

  /// [parameters] as [read] reads them, refused as the daemon refuses a request that is none of its contract.
  static R _asked<R>(R Function(Object?) read, Map<String, dynamic> parameters) {
    try {
      return read(parameters);
    } on BrokenAnswer catch (broken) {
      final place = broken.place ?? '';
      // Never given a default: this run and this project are different intentions, and choosing is not the daemon's.
      if (place == 'scope' && parameters[place] == null) throw const MockRefusal('ScopeRequired');
      throw MockRefusal('InvalidParameter', <String, dynamic>{'parameter': place});
    }
  }

  AgentsAnswer get _agents => AgentsAnswer(
    agents: situation == 'no-agent'
        ? const []
        : const [
            Agent(
              name: 'an-agent',
              label: 'An Agent',
              binary: '/usr/bin/an-agent',
              version: '2.4.0',
              from: '/usr/share/porelo/agents/an-agent.yml',
              services: [],
              found: 'SIGNED_IN',
              foundProvider: 'a-provider',
              foundPaths: ['/home/person/.an-agent/credentials'],
              canLogIn: false,
              loginCommand: [],
              loginArguments: [],
              loginDocumentation: '',
              allowedDomains: ['api.anthropic.com'],
              refusedDomains: ['telemetry.example.test'],
              // What its commits are attributed to, which is what tells somebody looking at
              // one whether an agent or a person wrote it.
              commitsAs: GitIdentity(name: 'An Agent', email: 'an-agent@porelo.invalid'),
              artifacts: [
                InstallArtifact(
                  url: 'https://example.test/an-agent-2.4.0.tar.gz',
                  sha256: '3b1f8e2a9c4d5067a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718',
                  target: '/opt/an-agent',
                  unverified: false,
                  reason: '',
                ),
              ],
            ),
            Agent(
              name: 'other-agent',
              label: 'Another Agent',
              binary: '/usr/bin/other-agent',
              version: '',
              from: '/etc/porelo/agents/other-agent.yml',
              services: [],
              found: '',
              foundProvider: '',
              foundPaths: [],
              canLogIn: false,
              loginCommand: [],
              loginArguments: [],
              loginDocumentation: '',
              allowedDomains: ['api.example.test'],
              refusedDomains: [],
              // One that names no identity, which is a state to render rather than a blank to fill in.
              commitsAs: GitIdentity(name: '', email: ''),
              // Knowingly unverified, with the reason that makes it a decision rather than
              // an oversight. The daemon refuses to build one with neither.
              artifacts: [
                InstallArtifact(
                  url: 'https://example.test/other-agent-latest.tar.gz',
                  sha256: '',
                  target: '/opt/other-agent',
                  unverified: true,
                  reason: 'upstream publishes no digest for the rolling build',
                ),
              ],
            ),
          ],
    // One that could not be read. Shown rather than dropped: missing from a list looks
    // exactly like never installed, and only one of those is worth fixing.
    failures: const {'broken-agent': 'its manifest could not be parsed'},
    // Installed and never started, because a copy in a more specific directory wins. Nothing
    // else in the product surfaces this, and a packaged agent hidden by a hand-placed copy
    // was found on a real machine the day the field landed.
    shadowed: const [
      ShadowedAgent(
        path: '/usr/libexec/porelo/agents/an-agent',
        usedInstead: '/home/somebody/.local/share/porelo/agents/an-agent',
      ),
    ],
  );

  /// Situations worth opening the interface against, named for the situation rather than for the
  /// requirement that happened to need one.
  static const situations = <String, String>{
    'work': 'two projects, one of them with work stopped',
    'empty': 'a machine nothing has ever run on',
    'host': 'a fresh machine with checkout and no earlier work',
    'no-watch': 'a backend too old to have Watch, so nothing arrives by itself',
    'holds-work': 'a task that refuses to be removed because it holds unpushed commits',
    'nothing-knows': 'a task nothing can say anything about, which is refused too',
    'newer-outcome': 'an Outcome value added after this build shipped',
    'failing-start': 'a launch that prints for a while and then comes back non-zero',
    'start-waits': 'a start waiting on a homeserver that can be made to fail',
    'out-of-time': 'an unattended run killed by its own time limit, with its log kept',
    'no-agent': 'a run asked for when no agent is installed, which is a refusal not a failure',
    'helper-survives': 'an emergency stop that leaves a helper running, to be killed by hand',
    'vault-locked': 'a vault nothing can read, so nothing can say what it holds',
    'no-credential': 'a vault with no credential for the provider a run would use',
    'upstream-unreadable': "a repository whose server refuses this machine's key, with no mirror yet",
    'pull-request': "a pull request waiting on the host's forge, which m merges, and a task that said done",
    'central-ahead': "a host whose approved main of payments-api is ahead of central, t has central refuse the token",
  };

  /// The daemon answering for this machine.
  final MockDaemon daemon;

  /// Which situation this machine is in.
  final String situation;

  /// How fast a launch prints.
  final Duration pace;

  /// What is on the machine.
  late List<MockTask> tasks;

  /// The holds on this machine's unattended starts as List and Watch answer them; null answers none, as a machine
  /// that does not know the field does, an empty list answers that no hold stands.
  List<StartsHold>? startsHeld;

  /// When this machine last started, as List and Watch answer it; null answers none.
  String? restartedAt;

  /// The holds a lift was asked for, each by its kind and id, in order, the refused ones included.
  final lifts = <(String kind, String id)>[];

  /// The tasks a lift names as put on the come-back list.
  List<String> comeBack = const [];

  /// Why Panic cannot write its hold, as the machine words it; null writes it.
  String? emergencyHoldFails;

  /// Counts the emergency stops' holds set, so each new one has an id of its own.
  var _emergencies = 0;

  /// Sets the hold an emergency stop sets, as Panic and `porelo panic` do, [by] naming who; one already standing is
  /// kept with its id and its time. Answers the hold that stands.
  StartsHold holdForEmergency({String by = 'person:socket', String since = '2026-12-10T18:00:00Z'}) {
    final standing = _emergencyHold;
    if (standing != null) return standing;
    final hold = StartsHold(kind: 'emergency', id: 'e-${++_emergencies}', since: since, by: by);
    startsHeld = [...?startsHeld, hold];
    _changes.add(_snapshot);
    return hold;
  }

  StartsHold? get _emergencyHold => startsHeld?.where((each) => each.kind == 'emergency').firstOrNull;

  /// Restarts this machine as of [at]: a hold of kind `restart` named [id] stands until it is lifted, and an
  /// unattended running task named in [interrupted] is held, as the machine marks it.
  void restart({required String id, required DateTime at, List<String> interrupted = const []}) {
    final since = restartedAt = at.toUtc().toIso8601String();
    startsHeld = [
      ...?startsHeld?.where((each) => each.kind != 'restart'),
      StartsHold(kind: 'restart', id: id, since: since),
    ];
    comeBack = interrupted;
    for (final name in interrupted) {
      markAfterRestart(name, 'HELD', push: false);
    }
    _changes.add(_snapshot);
  }

  /// Sets a hold of any kind, as a newer machine might.
  void hold(String kind, String id, {String since = '2026-01-01T00:00:00Z', String? by}) {
    startsHeld = [...?startsHeld, StartsHold(kind: kind, id: id, since: since, by: by)];
    _changes.add(_snapshot);
  }

  /// Marks task [name] as the machine marks one a restart took: [state] is HELD, WAITING, BACK, NOT_BACK or PERSON.
  void markAfterRestart(String name, String state, {String? why, bool push = true}) {
    _named(name)
      ?..afterRestart = state
      ..afterRestartWhy = why;
    if (push) _changes.add(_snapshot);
  }

  MockTask? _named(String name) => tasks.where((task) => task.name == name).firstOrNull;

  /// What Watch answers now.
  WatchAnswer get _snapshot =>
      WatchAnswer(tasks: _listing, unrecognized: const [], startsHeld: startsHeld, restartedAt: restartedAt);

  /// What List answers now, the same.
  ListAnswer get _listAnswer =>
      ListAnswer(tasks: _listing, unrecognized: const [], startsHeld: startsHeld, restartedAt: restartedAt);

  LiftStartsHoldAnswer _liftStartsHold(LiftStartsHoldRequest asked) {
    final LiftStartsHoldRequest(:kind, :id) = asked;
    lifts.add((kind, id));
    final standing = startsHeld?.where((each) => each.kind == kind && each.id == id).isNotEmpty ?? false;
    if (!standing) {
      throw MockRefusal('NotHeld', <String, dynamic>{'kind': kind, 'id': id});
    }
    if (kind != 'restart' && kind != 'emergency') {
      throw MockRefusal('NotLiftable', <String, dynamic>{'kind': kind});
    }
    startsHeld = [
      for (final each in startsHeld!)
        if (each.kind != kind || each.id != id) each,
    ];
    // An emergency stop's lift starts nothing the stop stopped.
    final listed = kind == 'restart' ? comeBack : const <String>[];
    if (kind == 'restart') comeBack = const [];
    _changes.add(_snapshot);
    return LiftStartsHoldAnswer(listed: listed);
  }

  final _changes = StreamController<WatchAnswer>.broadcast();
  Completer<void>? _waitingStart;

  /// Fails the dependency of the waiting start, driven by a test or the mock keyboard.
  void failWaitingStart() {
    final waiting = _waitingStart;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  /// Whether the pull request of the situation that has one is still open.
  late bool _pullRequestOpen = situation == 'pull-request';

  final _pullRequestChanges = StreamController<(String, WatchPullRequestsAnswer)>.broadcast();

  /// The one pull request on the host's forge, as `PullRequests` names it: a repository the host carries.
  HostPullRequest _pullRequest(String state) => HostPullRequest(
    repository: 'checkout',
    number: 1,
    title: 'Round pennies the way the ledger does',
    head: '3f2a9c1e5b7d40a8c6e1f2b3a4d5c6e7f8091a2b',
    author: 'Agent Pi <agent-pi@example.org>',
    committer: 'Agent Pi <agent-pi@example.org>',
    trailers: const ['Assisted-by: an-agent, a-model'],
    state: state,
  );

  /// What this machine's host forge has open for [project]: the one pull request, in its situation.
  List<HostPullRequest> _openPullRequests(String project) => [
    if (_pullRequestOpen && project == 'checkout') _pullRequest('open'),
  ];

  PullRequestsAnswer _pullRequests(PullRequestsRequest asked) =>
      PullRequestsAnswer(pullRequests: _openPullRequests(asked.project), ended: const []);

  /// Merges the open pull request, and tells every open `WatchPullRequests` it ended.
  void mergePullRequest() {
    if (!_pullRequestOpen) return;
    _pullRequestOpen = false;
    _pullRequestChanges.add((
      'checkout',
      WatchPullRequestsAnswer(pullRequests: const [], ended: [_pullRequest('merged')]),
    ));
  }

  /// How many commits the host's main of payments-api is ahead of central, in the situation that has one.
  int _centralAhead = 2;
  DateTime _centralMeasured = DateTime.now().subtract(const Duration(minutes: 5));

  /// Whether the central forge refuses the token of the next push to it.
  bool centralRefusesToken = false;

  /// Brings the host's main to central, stage by stage, as `PushToCentral` streams it; refuses the token where
  /// [centralRefusesToken] says so, before anything is pushed.
  Stream<PushToCentralAnswer> _pushToCentral(PushToCentralRequest asked) async* {
    final named = switch (asked.repositories) {
      final names? when names.isNotEmpty => names,
      _ => const ['payments-api'],
    };
    if (asked.project != 'checkout' || named.any((name) => name != 'payments-api')) {
      throw MockRefusal('HostPushRefused', <String, dynamic>{
        'reason': 'selection',
        'code': 64,
        'repository': '',
        'pushed': <String>[],
        'upToDate': <String>[],
      });
    }
    if (centralRefusesToken) {
      throw MockRefusal('CentralTokenRefused', <String, dynamic>{
        'credential': 'mock-forge.central',
        'storeCommand': <String>[],
        'repository': 'payments-api',
        'pushed': <String>[],
        'upToDate': <String>[],
        'forge': 'central.example.test',
        'status': 401,
      });
    }
    if (_centralAhead == 0) {
      throw MockRefusal('NothingToPush', <String, dynamic>{
        'pushed': <String>[],
        'upToDate': <String>['payments-api'],
      });
    }
    for (final stage in const ['reading', 'pushing', 'pushed']) {
      await Future<void>.delayed(pace);
      yield PushToCentralAnswer(repository: 'payments-api', stage: stage);
    }
    _centralAhead = 0;
    _centralMeasured = DateTime.now();
    yield const PushToCentralAnswer(pushed: ['payments-api'], upToDate: []);
  }

  /// Adds a task and tells every open `Watch` about it.
  void addTask(String name, String project) {
    tasks.add(MockTask(name, project));
    _changes.add(_snapshot);
  }

  /// The task in [container] reports [text] of [kind] back to its starter, as its agent does over its own socket, and
  /// every open `Watch` is told by the row's new last number. Driven by a test alone: no situation reports anything.
  void report(String container, String kind, String text) {
    final kept = _reported.putIfAbsent(container, () => <TaskReport>[]);
    kept.add(TaskReport(seq: kept.length + 1, kind: kind, text: text, at: DateTime.now().toUtc().toIso8601String()));
    _named(container)?.reports = kept.length;
    _changes.add(_snapshot);
  }

  /// The task in [container] shows [bytes] as a draft of [kind], as its agent does with `Show`, and every open `Shown`
  /// of it is told. [sha256] and [size] stand in for what the machine names where a test makes them differ from the
  /// bytes. Driven by a test alone.
  int show(
    String container,
    String kind,
    List<int> bytes, {
    String name = '',
    int? width,
    int? height,
    String? sha256,
    int? size,
  }) {
    final number = (_drafted[container] ?? 0) + 1;
    _drafted[container] = number;
    _draftBytes['$container/$number'] = Uint8List.fromList(bytes);
    final draft = ShownDraft(
      number: number,
      at: DateTime.now().toUtc().toIso8601String(),
      kind: kind,
      size: size ?? bytes.length,
      sha256: sha256 ?? crypto.sha256.convert(bytes).toString(),
      width: width,
      height: height,
      name: name,
    );
    _shown.putIfAbsent(container, () => <ShownDraft>[]).add(draft);
    _shownChanges.add((container, ShownAnswer(drafts: [draft])));
    return number;
  }

  /// Pushes draft [number] of [container] out, as the bound does, and every open `Shown` of it is told.
  void dropDraft(String container, int number) {
    final kept = _shown[container];
    final draft = kept?.where((draft) => draft.number == number).firstOrNull;
    if (kept == null || draft == null) return;
    kept.remove(draft);
    _draftBytes.remove('$container/$number');
    _shownChanges.add((
      container,
      ShownAnswer(
        drafts: [
          ShownDraft(
            number: draft.number,
            at: draft.at,
            kind: draft.kind,
            size: draft.size,
            sha256: draft.sha256,
            width: draft.width,
            height: draft.height,
            name: draft.name,
            dropped: true,
          ),
        ],
      ),
    ));
  }

  /// Refuses a task name that is no task's, as the machine does; one never seen simply has no drafts, and a removed
  /// task's drafts stay.
  String _draftsTask(String name) =>
      name.isNotEmpty ? name : throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'task'});

  /// The drafts each task keeps, by its name, oldest first.
  final _shown = <String, List<ShownDraft>>{};

  /// The last number each task's drafts reached, so a dropped one's number is never given again.
  final _drafted = <String, int>{};

  /// Each kept draft's bytes, by `<task>/<number>`.
  final _draftBytes = <String, Uint8List>{};

  /// Each `Shown` change, by its task.
  final _shownChanges = StreamController<(String, ShownAnswer)>.broadcast();

  /// How many bytes one `ShownContent` answer holds; a real daemon gives at most 256 KiB.
  int shownPiece = 256 * 1024;

  /// The `ShownContent` calls answered, as `<task>/<number>@<offset>`, so a test sees what was read.
  final shownContentRead = <String>[];

  Stream<ShownAnswer> _shownWatch(ShownRequest asked) async* {
    final name = _draftsTask(asked.task);
    // Listened to before the kept ones are sent, so nothing shown meanwhile is lost.
    final changes = StreamIterator(_shownChanges.stream.where((change) => change.$1 == name));
    try {
      yield ShownAnswer(drafts: [...?_shown[name]]);
      while (await changes.moveNext()) {
        yield changes.current.$2;
      }
    } finally {
      await changes.cancel();
    }
  }

  ShownContentAnswer _shownContent(ShownContentRequest asked) {
    final name = _draftsTask(asked.task);
    final number = asked.number;
    final bytes = _draftBytes['$name/$number'];
    if (bytes == null) {
      throw MockRefusal('NoSuchDraft', <String, dynamic>{'task': name, 'number': number});
    }
    final from = switch (asked.offset) {
      final offset? when offset >= 0 => offset,
      _ => 0,
    };
    shownContentRead.add('$name/$number@$from');
    final to = from + shownPiece < bytes.length ? from + shownPiece : bytes.length;
    return ShownContentAnswer(
      data: base64.encode(from < bytes.length ? bytes.sublist(from, to) : const <int>[]),
      more: to < bytes.length,
    );
  }

  /// The reports each task made, by its name, oldest first.
  final _reported = <String, List<TaskReport>>{};

  /// How many reports one `Reports` answer holds, as Porelo's bound of an answer's bytes would leave out the rest.
  int reportsPerAnswer = 100;

  /// What `Reports` answers in place of the reports, where a test sets it: a refusal by its error's name.
  String? reportsRefused;

  ReportsAnswer _reports(ReportsRequest asked) {
    if (reportsRefused case final refused?) throw MockRefusal(refused, const <String, dynamic>{});
    if (_named(asked.task) == null) throw const MockRefusal('NoSuchTask', <String, dynamic>{});
    final kept = _reported[asked.task] ?? const <TaskReport>[];
    final later = kept.where((report) => report.seq > (asked.after ?? 0)).toList();
    return ReportsAnswer(
      reports: later.take(reportsPerAnswer).toList(),
      last: kept.length,
      more: later.length > reportsPerAnswer,
    );
  }

  /// Stops answering.
  Future<void> close() async {
    failWaitingStart();
    _bound?.cancel();
    await _changes.close();
    await _asking.close();
    await _pullRequestChanges.close();
    await _shownChanges.close();
  }

  /// The logs this machine has.
  ///
  /// A real daemon checks a name against the files that are there and refuses one that is not.
  /// Nothing lists them — which is why the interface has to ask, and why this has to be able to
  /// refuse a name rather than only a method.
  ///
  /// **Two of these are not `.log`, on purpose.** A daemon that served only `.log` files hid
  /// `events.jsonl`, which is what the firewall blocked and therefore the file somebody needs when
  /// a task starts and then does nothing. A mock that serves only `.log` files would let a suffix
  /// rule grow at this end without a single test going red.
  static const logs = <String>{'agent.log', 'gate.log', 'events.jsonl', 'reader.err'};

  final _asking = StreamController<PromptsAnswer>.broadcast();
  final _raisedBeforeAnybodyWatched = <PromptsAnswer>[];
  bool _watched = false;

  void _raise(PromptsAnswer event) {
    if (_watched) {
      _asking.add(event);
    } else {
      _raisedBeforeAnybodyWatched.add(event);
    }
  }

  /// Raises a blocked connection, and gives back the question so it can be answered or expired.
  ///
  /// Driven by whoever is testing, never by a clock — the same rule the automated tests follow.
  PromptsAnswer blocks(String destination, {String task = 'porelo-checkout-shell'}) {
    final parts = destination.split(':');
    final asked = PromptsAnswer(
      task: task,
      key: 'tcp/$destination',
      destination: parts.first,
      protocol: 'tcp',
      port: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
      at: DateTime.now().toUtc().toIso8601String(),
      prefix: 'egress/deny',
      deadline: DateTime.now().add(const Duration(minutes: 3)).toUtc().toIso8601String(),
    );
    _raise(asked);
    return asked;
  }

  /// Lets a question run out, which is the one case nothing asks about again.
  void expires(PromptsAnswer asked) => _raise(
    PromptsAnswer(
      task: asked.task,
      key: asked.key,
      destination: asked.destination,
      protocol: asked.protocol,
      port: asked.port,
      at: DateTime.now().toUtc().toIso8601String(),
      prefix: '',
      deadline: '',
      verdict: 'timeout',
    ),
  );

  DecideAnswer _decide(DecideRequest asked) {
    // The answer comes back on the same stream, which is also how a client sees the echo of its
    // own decision. It must not be applied twice.
    _raise(
      PromptsAnswer(
        task: asked.task,
        key: asked.key,
        destination: asked.address,
        protocol: 'tcp',
        port: 0,
        at: DateTime.now().toUtc().toIso8601String(),
        prefix: '',
        deadline: '',
        verdict: asked.allow == true ? 'allow' : 'deny',
      ),
    );
    return const DecideAnswer(ok: true);
  }

  /// What is waiting at the gate, by ref name. Approving or dropping one takes it out.
  ///
  /// **The name is the ref's short form, never the whole ref** — the contract says so and `Review`, `Approve` and
  /// `Reject` take it: `<name>` under `refs/porelo/incoming/`, and a rescue's `<task>-rescued` for
  /// `refs/porelo/rescued/<task>`. This served whole refs once, which is a fixture describing something the daemon
  /// cannot produce.
  ///
  /// `migrate` belongs to a task on this machine and `drop-dead-code` does not, deliberately:
  /// several containers over time share one ref, so a ref whose container is gone is an ordinary
  /// state rather than a broken one.
  final Map<String, PendingPush> _waiting = {
    'migrate': const PendingPush(
      name: 'migrate',
      commit: '9a3c1f2',
      subject: 'Round to the nearest penny, not away from zero',
      waiting: '4 minutes',
      at: '2026-09-07T14:12:00Z',
      fetch:
          'git fetch ssh://porelo@build-01/srv/checkout/.porelo/mirror '
          'refs/porelo/incoming/migrate:refs/remotes/porelo/migrate',
      runtime: 'standard',
      lacks: <String>[],
      weaker: false,
    ),
    'drop-dead-code': const PendingPush(
      name: 'drop-dead-code',
      commit: '7f21b0e',
      subject: 'Delete the retry loop nothing calls any more',
      waiting: '26 minutes',
      at: '2026-09-07T13:50:00Z',
      fetch: '',
      runtime: 'standard',
      lacks: <String>[],
      weaker: false,
    ),
  };

  /// What was forwarded, and onto which branch, so a manual run can see it happened.
  final List<String> forwarded = <String>[];

  /// Which push each branch was forwarded from, and the commit it holds since.
  final Map<String, ({String name, String commit})> _branchHolds = <String, ({String name, String commit})>{};

  PendingAnswer _pending(PendingRequest asked) => PendingAnswer(
    mirror: '/srv/checkout/.porelo/mirror',
    mode: 'gatekeeping',
    seededFrom: '',
    pending: _waiting.values.toList(),
  );

  /// How many files or commits one page of a review holds, and at most how many bytes of its log or
  /// diff, cut at a line end; null answers every review whole.
  int? reviewPageSize;

  /// One waiting push's whole review, every part of it, as `Review` and `ReviewPage` serve it.
  ({String diff, String log, List<ReviewFile> files, List<ReviewCommit> commits}) _wholeReview(String name) {
    final oneFile = name == 'drop-dead-code';
    final diff = oneFile ? _deletionDiff : _changeDiff;
    final subject = _waiting[name]?.subject ?? '';
    final commit = _waiting[name]?.commit ?? '';
    return (
      diff: diff,
      log:
          'commit ${oneFile ? '7f21b0e' : '9a3c1f2'}\n'
          'Author: an agent <agent@porelo>\n\n'
          '    $subject',
      files: [
        for (final patch in diff.split(RegExp(r'^(?=diff --git )', multiLine: true)))
          if (patch.startsWith('diff --git '))
            ReviewFile(
              path: RegExp(r' b/(\S+)').firstMatch(patch)?.group(1) ?? '',
              status: patch.contains('\ndeleted file mode') ? 'D' : 'M',
              added: RegExp(r'^\+(?!\+\+ )', multiLine: true).allMatches(patch).length,
              removed: RegExp(r'^-(?!-- )', multiLine: true).allMatches(patch).length,
              rank: 'ORDINARY',
              reason: '',
            ),
      ],
      commits: [
        ReviewCommit(
          commit: commit,
          subject: subject,
          author: 'an agent <agent@porelo>',
          committer: 'an agent <agent@porelo>',
          trailers: const [],
          message: subject,
        ),
      ],
    );
  }

  ReviewAnswer _review(ReviewRequest asked) {
    final name = asked.name;
    final whole = _wholeReview(name);
    final push = _waiting[name];
    final commit = push?.commit ?? '';
    final size = reviewPageSize;
    if (size == null) {
      return ReviewAnswer(
        commit: commit,
        base: '',
        diff: whole.diff,
        log: whole.log,
        files: whole.files,
        commits: whole.commits,
        runtime: push?.runtime,
        lacks: push?.lacks,
        weaker: push?.weaker ?? true,
      );
    }
    final files = _entriesPage(whole.files, 0, size);
    final commits = _entriesPage(whole.commits, 0, size);
    final log = _textPage(whole.log, 0, size);
    final diff = _textPage(whole.diff, 0, size);
    return ReviewAnswer(
      commit: commit,
      base: '',
      diff: diff.text,
      log: log.text,
      files: files.entries,
      commits: commits.entries,
      runtime: push?.runtime,
      lacks: push?.lacks,
      weaker: push?.weaker ?? true,
      paged: files.next == null && commits.next == null && log.next == null && diff.next == null
          ? null
          : ReviewPaged(
              files: whole.files.length,
              commits: whole.commits.length,
              logBytes: utf8.encode(whole.log).length,
              diffBytes: utf8.encode(whole.diff).length,
              filesNext: files.next,
              commitsNext: commits.next,
              logNext: log.next,
              diffNext: diff.next,
              base: '',
            ),
    );
  }

  /// Each waiting push's review summary, by its name: `migrate` with the owner's review still partial and nothing found
  /// so far, `drop-dead-code` complete with a finding and a thread open. A push named nowhere here answers no run.
  final Map<String, ReviewSummaryAnswer> summaries = {
    'migrate': const ReviewSummaryAnswer(
      openFindings: 0,
      openThreads: 0,
      runs: [ReviewRun(name: 'owner review', completeness: 'partial', findings: 0)],
    ),
    'drop-dead-code': const ReviewSummaryAnswer(
      openFindings: 1,
      openThreads: 1,
      runs: [ReviewRun(name: 'owner review', completeness: 'complete', findings: 1)],
    ),
  };

  /// A waiting push's review summary at the commit asked, refused as the daemon refuses it.
  ReviewSummaryAnswer _reviewSummary(ReviewSummaryRequest asked) {
    // No default repository stands in for an empty one, as the daemon reads it.
    if (asked.repository.isEmpty) {
      throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'repository'});
    }
    final name = asked.name;
    final waiting = _waiting[name];
    if (waiting == null) throw MockRefusal('NoSuchPush', <String, dynamic>{'name': name});
    _refuseMoved(waiting, asked.commit);
    return summaries[name] ?? const ReviewSummaryAnswer(openFindings: 0, openThreads: 0, runs: []);
  }

  static void _refuseMoved(PendingPush waiting, String reviewed) {
    if (reviewed == waiting.commit) return;
    throw MockRefusal('MovedSinceReview', <String, dynamic>{
      'name': waiting.name,
      'reviewed': reviewed,
      'now': waiting.commit,
    });
  }

  /// The rest of a review, page by page, for the commit `Review` named; refused as the daemon refuses it.
  ReviewPageAnswer _reviewPage(ReviewPageRequest asked) {
    final name = asked.name;
    final waiting = _waiting[name];
    if (waiting == null) {
      throw MockRefusal('Failed', <String, dynamic>{'message': 'nothing waits as $name'});
    }
    _refuseMoved(waiting, asked.commit);
    final ReviewPageRequest(:against, :from) = asked;
    if (against.isNotEmpty && !RegExp(r'^([0-9a-f]{40}|[0-9a-f]{64})$').hasMatch(against)) {
      throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'against'});
    }
    final whole = _wholeReview(name);
    final size = reviewPageSize ?? 1 << 30;
    Never refuseFrom() => throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'from'});
    ({List<T> entries, int? next}) entriesOf<T>(List<T> all) =>
        from < 0 || from >= all.length ? refuseFrom() : _entriesPage(all, from, size);
    ({String text, int? next}) textOf(String text) {
      final bytes = utf8.encode(text);
      if (from < 0 || from >= bytes.length || (from > 0 && bytes[from - 1] != 0x0a)) refuseFrom();
      return _textPage(text, from, size);
    }

    switch (asked.part) {
      case 'files':
        final page = entriesOf(whole.files);
        return ReviewPageAnswer(files: page.entries, next: page.next);
      case 'commits':
        final page = entriesOf(whole.commits);
        return ReviewPageAnswer(commits: page.entries, next: page.next);
      case 'log' || 'diff':
        final page = textOf(asked.part == 'log' ? whole.log : whole.diff);
        return ReviewPageAnswer(text: page.text, next: page.next);
      default:
        throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'part'});
    }
  }

  static ({List<T> entries, int? next}) _entriesPage<T>(List<T> all, int from, int size) {
    final end = from + size < all.length ? from + size : all.length;
    return (entries: all.sublist(from, end), next: end < all.length ? end : null);
  }

  /// At most [size] bytes of [text] from [from], cut at a line end, and at least one line.
  static ({String text, int? next}) _textPage(String text, int from, int size) {
    final bytes = utf8.encode(text);
    var end = from;
    while (end < bytes.length) {
      final lineEnd = bytes.indexOf(0x0a, end);
      final next = lineEnd < 0 ? bytes.length : lineEnd + 1;
      if (end > from && next - from > size) break;
      end = next;
    }
    return (text: utf8.decode(bytes.sublist(from, end)), next: end < bytes.length ? end : null);
  }

  ApproveAnswer _approve(ApproveRequest asked) {
    final name = asked.name;
    final branch = asked.branch ?? '';
    if (branch.isEmpty) {
      throw const MockRefusal('BranchRequired');
    }
    // As Porelo does: a branch already holding other work is never overwritten, and nothing is pushed.
    final holder = _branchHolds[branch];
    if (holder != null && holder.name != name) {
      throw MockRefusal('BranchExists', <String, dynamic>{'branch': branch, 'at': holder.commit});
    }
    _branchHolds[branch] = (name: name, commit: _waiting[name]?.commit ?? '');
    _waiting.remove(name);
    forwarded.add('$name -> $branch');
    return ApproveAnswer(forwarded: name, branch: branch, endUnkept: endUnkept);
  }

  /// The sentence Approve, Reject and Landed answer as `endUnkept`, as a test sets it: the push's end could not be
  /// kept in its task's record. Null answers none, as when it was kept.
  String? endUnkept;

  RejectAnswer _reject(RejectRequest asked) {
    final RejectRequest(:name, :reviewed) = asked;
    // The real machine also refuses a commit that is not a full id; the mock's pushes hold short ones.
    if (reviewed.isEmpty) {
      throw const MockRefusal('Failed', <String, dynamic>{
        'message': 'reviewed must name the commit the person reviewed',
      });
    }
    final waiting = _waiting[name];
    if (waiting == null || waiting.commit != reviewed) {
      throw MockRefusal('NewerPushWaits', <String, dynamic>{
        'name': name,
        'reviewed': reviewed,
        'now': ?waiting?.commit,
      });
    }
    _waiting.remove(name);
    return RejectAnswer(rejected: name, told: true, endUnkept: endUnkept);
  }

  /// As Porelo does once the upstream holds the merge: the push waits no more.
  LandedAnswer _landed(LandedRequest asked) =>
      LandedAnswer(landed: true, commit: _waiting.remove(asked.name)?.commit ?? '', detail: '', endUnkept: endUnkept);

  /// What `ReviewOpen` answers for a push that no longer waits, by its name, as a test sets it.
  final Map<String, ReviewOpenAnswer> pushEnds = {};

  /// Every `ReviewOpen` call, as it arrived.
  final List<ReviewOpenRequest> reviewOpenAsked = [];

  ReviewOpenAnswer _reviewOpen(ReviewOpenRequest asked) {
    reviewOpenAsked.add(asked);
    final name = asked.place.gatePush?.name ?? '';
    final set = pushEnds[name];
    if (set != null) return set;
    final waiting = _waiting[name];
    if (waiting == null) throw const MockRefusal('PlaceUnreadable');
    return const ReviewOpenAnswer(decision: 'OPEN', points: [], findings: 0, held: 0, complete: true, version: '');
  }

  /// The sets a project is using, by project file.
  final Set<String> _using = <String>{'dart-packages'};

  /// The sets installed here, scanned rather than fixed.
  static const _installed = [
    EgressSet(name: 'dart-packages', label: 'Dart packages', domains: ['pub.dev', 'storage.googleapis.com']),
    EgressSet(
      name: 'containers',
      label: 'Container registries',
      domains: ['registry.fedoraproject.org', 'quay.io', 'docker.io'],
    ),
    EgressSet(name: 'forges', label: 'Code forges', domains: ['github.com', 'gitlab.com']),
  ];

  SetsAnswer get _sets =>
      const SetsAnswer(sets: _installed, locations: ['/etc/porelo/egress.d', '/usr/share/porelo/egress.d']);

  EgressAnswer _egress(EgressRequest asked) {
    final installed = _agents.agents;
    final project = _projects.where((each) => each.name == asked.project).firstOrNull;
    final named = project?.repositories
        .where((each) => asked.repository == null ? each.own : each.name == asked.repository)
        .firstOrNull
        ?.agent;
    final chosen =
        asked.agent ??
        (named != null && named.isNotEmpty
            ? named
            : installed.length == 1
            ? installed.single.name
            : null);
    if (chosen == null && installed.length > 1) {
      throw MockRefusal('Failed', <String, dynamic>{
        'message':
            'Several agents are installed (${installed.map((each) => each.name).join(', ')}), so --agent is required',
      });
    }
    final agent = installed.where((each) => each.name == chosen).firstOrNull;
    if (agent == null) {
      throw MockRefusal('Failed', <String, dynamic>{'message': 'No installed agent named ${chosen ?? ''}'});
    }
    return EgressAnswer(
      hosts: [
        for (final host in agent.allowedDomains) EgressHost(host: host, origin: 'agent ${agent.name}'),
        const EgressHost(host: 'github.com', origin: 'upstream'),
        ..._hostsOf(_using),
      ],
      refused: agent.refusedDomains,
      removed: const [],
    );
  }

  static List<EgressHost> _hostsOf(Iterable<String> sets) => [
    for (final name in sets)
      for (final host in _domainsOf(name)) EgressHost(host: host, origin: 'set $name'),
  ];

  SetEgressAnswer _setEgress(SetEgressRequest asked) {
    final adding = asked.addSets ?? const <String>[];
    final removing = asked.removeSets ?? const <String>[];
    final preview = asked.dryRun == true;

    for (final name in <String>[...adding, ...removing]) {
      if (!_installed.any((set) => set.name == name)) {
        return SetEgressAnswer(
          outcome: 'NO_SUCH_SET',
          opens: const [],
          closes: const [],
          cost: '',
          detail: '$name is not installed on this machine',
        );
      }
    }

    if (!preview) {
      _using
        ..addAll(adding)
        ..removeAll(removing);
    }
    return SetEgressAnswer(
      outcome: preview ? 'PREVIEWED' : 'CHANGED',
      opens: _hostsOf(adding),
      closes: _hostsOf(removing),
      // Filled only when *this* change makes a forge reachable for a guarded project, and never
      // repeated on a later edit.
      cost: adding.contains('forges')
          ? 'the gate now rests on the container holding no credential rather than on the '
                'host being unreachable'
          : '',
      detail: '',
    );
  }

  /// Sets or clears the caption a task reads by.
  ///
  /// It acts: the caption really lands on the task, and **nothing about the identity moves** — the
  /// container name, and with it the gate ref and the log files, read exactly as before. A
  /// stand-in that answered `LABELLED` and went on showing the old caption would make a working
  /// interface look like one where nothing happens.
  LabelAnswer _label(LabelRequest asked) {
    final caption = (asked.label ?? '').trim();
    final task = _named(asked.task);
    if (task == null) return const LabelAnswer(outcome: 'NOT_A_TASK', label: '');
    task.label = caption;
    _changes.add(_snapshot);
    return LabelAnswer(outcome: caption.isEmpty ? 'CLEARED' : 'LABELLED', label: caption);
  }

  /// Whether the store is open. Shutting it really does shut it: nothing is sealed or stored until it is opened again.
  bool _open = true;

  CredentialsAnswer get _credentials => CredentialsAnswer(
    vault: '/home/somebody/.local/share/porelo/vault.bin',
    exists: true,
    // Plain entries alone, and it has none: a provider's key is a record.
    credentials: const [],
    // An unlocked store holding nothing answers true; only a shut one answers false.
    readable: _open && situation != 'vault-locked',
    // Read with the store shut too: the list holds no secret.
    records: _records.values.toList(),
  );

  /// The adapters this stand-in has: Porelo's own `git`, and a GitHub adapter whose instance a project names.
  static const _adapters = [
    AdapterInfo(
      adapter: 'git',
      builtIn: true,
      services: [
        AdapterService(
          name: 'git',
          contract: 'Git',
          version: 1,
          functions: ['fetch', 'push'],
          credentialKinds: ['token', 'ssh-key', 'basic'],
        ),
      ],
      gitAddresses: [],
      instances: [],
    ),
    AdapterInfo(
      adapter: 'github',
      builtIn: false,
      services: [
        AdapterService(
          name: 'review',
          contract: 'Review',
          version: 2,
          functions: ['read', 'open', 'comment', 'thread-open', 'thread-resolve', 'account', 'sign-in'],
          credentialKinds: ['token'],
        ),
        AdapterService(
          name: 'build',
          contract: 'Build',
          version: 3,
          functions: ['read-status', 'read-log'],
          credentialKinds: ['token'],
        ),
      ],
      gitAddresses: ['https://github.com/', 'ssh://git@github.com/'],
      instances: [
        AdapterInstance(service: 'review', address: 'https://github.com/', projects: ['a-project'], signIn: 'READY'),
      ],
    ),
  ];

  /// The credentials this machine holds, by id.
  final Map<String, CredentialRecord> _records = {
    'key-github-com': const CredentialRecord(
      id: 'key-github-com',
      instance: CredentialInstance(adapter: 'github', address: 'https://github.com/'),
      holder: CredentialHolder(kind: 'PERSON'),
      account: CredentialAccount(id: '1', login: 'somebody'),
      kind: 'ssh-key',
      parameters: {},
      carried: [],
      source: 'VAULT',
      protected: true,
      present: true,
      confirmed: true,
    ),
    'a-provider-api-key': const CredentialRecord(
      id: 'a-provider-api-key',
      instance: CredentialInstance(adapter: 'a-provider', address: 'https://api.anthropic.com/'),
      holder: CredentialHolder(kind: 'PERSON'),
      kind: 'api-key',
      parameters: {},
      carried: [],
      source: 'VAULT',
      protected: true,
      present: true,
      confirmed: false,
    ),
  };

  /// Records a value still to be stored would make once its store command ran, by id.
  final Map<String, CredentialRecord> _toStore = {};

  /// What a store command the machine named did once it ran: the waiting record [id] is written with its value, as
  /// the daemon writes record and secret together. Answers whether one was waiting.
  bool storeCommandRan(String id) {
    final record = _toStore.remove(id);
    if (record == null) return false;
    _records[id] = CredentialRecord(
      id: record.id,
      instance: record.instance,
      exception: record.exception,
      holder: record.holder,
      account: record.account,
      kind: record.kind,
      parameters: record.parameters,
      carried: record.carried,
      source: record.source,
      location: record.location,
      protected: record.protected,
      present: true,
      expires: record.expires,
      confirmed: record.confirmed,
    );
    return true;
  }

  /// The instance [address] belongs to, by the adapters' git addresses and their instances; null where none does.
  static CredentialInstance? _instanceOf(String address) {
    final scp = RegExp(r'^([^@/]+)@([^:/]+):(.*)$').firstMatch(address);
    final normal = scp == null ? address : 'ssh://${scp.group(1)}@${scp.group(2)}/${scp.group(3)}';
    for (final adapter in _adapters) {
      final covers = [...adapter.gitAddresses, for (final instance in adapter.instances) instance.address];
      if (covers.any(normal.startsWith)) {
        final host = Uri.tryParse(normal)?.host ?? '';
        return CredentialInstance(adapter: adapter.adapter, address: 'https://$host/');
      }
    }
    return null;
  }

  /// Records a credential whose value is already somewhere; for one still to be stored it records nothing and names
  /// the command that stores record and value together. No value arrives here. A member the daemon does not know is
  /// refused, as the daemon refuses it.
  CredentialDeclareAnswer _credentialDeclare(Map<String, dynamic> parameters) {
    final asked = _asked(CredentialDeclareRequest.fromJson, parameters);
    final known = asked.toJson();
    final unknown = parameters.entries.where((each) => each.value != null && !known.containsKey(each.key)).firstOrNull;
    if (unknown != null) {
      throw MockRefusal('InvalidParameter', <String, dynamic>{'parameter': unknown.key});
    }
    final CredentialDeclareRequest(:id, :instance, :kind, :holder) = asked;
    final source = asked.source ?? 'VAULT';
    final dryRun = asked.dryRun == true;
    final record = CredentialRecord(
      id: id,
      instance: instance,
      exception: asked.exception,
      holder: holder,
      account: switch (asked.account) {
        final login? => CredentialAccount(login: login),
        null => null,
      },
      kind: kind,
      parameters: asked.parameters ?? const {},
      carried: const [],
      source: source,
      location: asked.location,
      protected: source == 'VAULT',
      present: source != 'VAULT',
      confirmed: false,
    );
    CredentialDeclareAnswer answer(
      String outcome, {
      String detail = '',
      String? collidesWith,
      List<String> storeCommand = const [],
      String storeStdin = '',
      bool replaced = false,
      bool recorded = false,
    }) => CredentialDeclareAnswer(
      record: record,
      storeCommand: storeCommand,
      storeStdin: storeStdin,
      replaced: replaced,
      recorded: recorded,
      outcome: outcome,
      collidesWith: collidesWith,
      identity: '',
      detail: detail,
    );
    if (!RegExp(r'^[a-z][a-z0-9-]{0,62}$').hasMatch(id)) {
      return answer('ID_INVALID', detail: 'that id is not one Porelo takes');
    }
    if (!_adapters.any((each) => each.adapter == instance.adapter)) {
      return answer('ADAPTER_UNKNOWN', detail: "this machine has no adapter '${instance.adapter}'");
    }
    final same = _records.values
        .where(
          (each) =>
              each.id != id &&
              each.instance.address == instance.address &&
              each.instance.path == instance.path &&
              each.kind == kind &&
              each.holder.kind == holder.kind &&
              '${each.exception?.toJson()}' == '${record.exception?.toJson()}',
        )
        .firstOrNull;
    if (same != null) {
      return answer('COLLIDES', detail: '${same.id} already answers the same need as $id', collidesWith: same.id);
    }
    final replaced = _records.containsKey(id);
    if (source == 'VAULT') {
      if (!dryRun) _toStore[id] = record;
      return answer(
        'MISSING_VALUE',
        storeCommand: [
          'porelo',
          'credentials',
          'declare',
          '--id=$id',
          '--instance=${instance.adapter}@${instance.address}${instance.path ?? ''}',
          '--holder=${holder.kind}',
          if (asked.account case final login?) '--account=$login',
          '--kind=$kind',
          if (asked.fromFile case final file?) '--from-file=$file',
        ],
        storeStdin: kind == 'ssh-key' && asked.fromFile == null ? 'the private key file' : '',
        replaced: replaced,
      );
    }
    if (!dryRun) _records[id] = record;
    return answer('READY', replaced: replaced, recorded: !dryRun);
  }

  /// Forgets a record by id; its value stays where it is, and the answer says where.
  CredentialForgetAnswer _credentialForget(CredentialForgetRequest asked) {
    final gone = _records.remove(asked.id);
    return CredentialForgetAnswer(
      forgotten: gone != null,
      leftBehind: gone == null || gone.source == 'AGENT'
          ? ''
          : gone.source == 'VAULT'
          ? 'the vault entry credential/${asked.id}'
          : 'the ${gone.source.toLowerCase()} ${gone.location ?? ''}'.trim(),
    );
  }

  /// The account's ssh keys, in the four shapes Porelo's own listing showed: one it signs
  /// with, one only ssh itself can use, one behind a passphrase, and a public half with no private.
  static const _sshKeys = [
    SshKey(
      path: '/home/somebody/.ssh/id_ed25519',
      type: 'ssh-ed25519',
      fingerprint: 'SHA256:q3Xh0mZ7cK2bY9pWfL1eR4tU8vN6sA5dG0jH3iK7oP2',
      comment: 'somebody@laptop',
      encrypted: false,
      privateHalf: true,
      usable: true,
      found: 'DIRECTORY',
      obstacle: '',
    ),
    SshKey(
      path: '/home/somebody/.ssh/id_rsa',
      type: 'ssh-rsa',
      fingerprint: 'SHA256:6y8MQv2Lk9Tn4Rb7Wc1Xd5Ze3Af0Bg8Ch6Di2Ej9Fk4',
      comment: 'old@thing',
      encrypted: false,
      privateHalf: true,
      usable: false,
      found: 'DIRECTORY',
      obstacle:
          'this machine signs with Ed25519 and this is ssh-rsa; it can still be used where '
          'it lies, by ssh itself',
    ),
    SshKey(
      path: '/srv/keys/id_work',
      type: 'ssh-ed25519',
      fingerprint: 'SHA256:5dtfO1pQ8rS3tU6vW9xY2zA5bC8dE1fG4hI7jK0lM3n',
      comment: 'locked@company',
      encrypted: true,
      privateHalf: true,
      usable: false,
      found: 'CONFIGURED',
      obstacle:
          'a passphrase protects it, and nothing here can ask for one. Use it where it lies, '
          "or store a copy without a passphrase: 'ssh-keygen -p -f /srv/keys/id_work'",
    ),
    SshKey(
      path: '/home/somebody/.ssh/company_key',
      type: 'ssh-ed25519',
      fingerprint: 'SHA256:MNa4pQ7rS0tU3vW6xY9zA2bC5dE8fG1hI4jK7lM0nO3',
      comment: 'company@forge',
      encrypted: false,
      privateHalf: false,
      usable: false,
      found: 'DIRECTORY',
      obstacle: 'only the public half is here; the private key is what a machine signs with',
    ),
  ];

  /// Which record a need would use, and whether it would work: the credentials of the need's instance with its
  /// holder, of the kind asked where one is, serving its service; two are a collision, as the daemon refuses them.
  CredentialCheckAnswer _credentialCheck(CredentialCheckRequest asked) {
    final need = asked.need;
    final address = need.address ?? '';
    CredentialCheckAnswer answer(
      String outcome,
      String detail, {
      CredentialRecord? record,
      CredentialInstance? instance,
      List<String> collidesWith = const [],
    }) => CredentialCheckAnswer(
      outcome: outcome,
      record: record,
      instance: instance,
      collidesWith: collidesWith,
      storeCommand: const [],
      storeStdin: '',
      detail: detail,
    );
    if (address.startsWith('/') || address.startsWith('file://')) {
      return answer('NOT_NEEDED', 'a local path needs nothing');
    }
    final instance = need.instance ?? _instanceOf(address);
    if (instance == null) return answer('INSTANCE_UNKNOWN', 'no adapter here covers $address');
    final Need(:service, :holder, :kind) = need;
    final candidates = _records.values
        .where(
          (each) =>
              each.instance.address == instance.address &&
              each.holder.kind == holder.kind &&
              (kind == null || each.kind == kind) &&
              (each.exception == null || each.exception!.service == service),
        )
        .toList();
    if (candidates.isEmpty) {
      return answer('NO_CREDENTIAL', 'no credential here answers $service at ${instance.address}', instance: instance);
    }
    if (candidates.length > 1) {
      final ids = [for (final each in candidates) each.id];
      return answer('COLLIDES', '${ids.join(' and ')} answer equally', instance: instance, collidesWith: ids);
    }
    final record = candidates.single;
    final vaultShut = record.source == 'VAULT' && !(_open && situation != 'vault-locked');
    return answer(
      vaultShut
          ? 'VAULT_LOCKED'
          : record.present
          ? 'READY'
          : 'MISSING_VALUE',
      vaultShut ? 'the vault is shut' : 'it would use ${record.id}',
      record: record,
      instance: instance,
    );
  }

  LockAnswer _lock() {
    final wasOpen = _open;
    _open = false;
    return LockAnswer(
      keyring: true,
      wasCached: wasOpen,
      // A running task's proxy read the secret at start and holds it where locking cannot reach.
      holding: _running(),
    );
  }

  /// How many tasks are up, of [project] where one is named.
  int _running([String? project]) => _of(project).where((task) => task.running).length;

  Iterable<MockTask> _of(String? project) => tasks.where((task) => project == null || task.project == project);

  /// The vault's keyslots, as Porelo's proposal has them: the recovery passphrase, and every device
  /// enrolled here, each with the share that opens it. **The share is never in a reply.**
  final List<({Keyslot slot, String share})> _slots = [
    (
      slot: const Keyslot(
        id: 'slot-0',
        name: 'recovery passphrase',
        storage: '',
        enrolled: '2026-09-01T10:00:00Z',
        lastUsed: '',
        self: false,
        recovery: true,
      ),
      share: '',
    ),
  ];

  /// Which slot opened the vault last, the only way the node learns which one is the caller's.
  String _openedBy = '';

  /// Shuts the store again when a bounded unlock runs out, the way the kernel discards the key.
  Timer? _bound;

  List<Keyslot> get _slotListing => [
    for (final (:slot, share: _) in _slots) _slotAs(slot, self: slot.id == _openedBy, lastUsed: slot.lastUsed),
  ];

  static Keyslot _slotAs(Keyslot slot, {required bool self, required String lastUsed}) => Keyslot(
    id: slot.id,
    name: slot.name,
    storage: slot.storage,
    enrolled: slot.enrolled,
    lastUsed: lastUsed,
    self: self,
    recovery: slot.recovery,
  );

  Keyslot _slotOf(String id) => _slotListing.firstWhere((each) => each.id == id);

  EnrollDeviceAnswer _enrollDevice(EnrollDeviceRequest asked) {
    final EnrollDeviceRequest(:name, :share, :storage) = asked;
    const storages = <String>{'USER_SCOPED', 'APPLICATION_SCOPED', 'FIDO2', 'TPM2'};
    if (!storages.contains(storage)) return const EnrollDeviceAnswer(outcome: 'UNKNOWN_STORAGE', detail: '');
    List<int> bytes;
    try {
      bytes = base64.decode(share);
    } on FormatException {
      bytes = const <int>[];
    }
    if (bytes.length != 32) return const EnrollDeviceAnswer(outcome: 'BAD_SHARE', detail: '');
    // Enrolling adds a keyslot to an open vault; a shut one has no key to add it with.
    if (!_open || situation == 'vault-locked') return const EnrollDeviceAnswer(outcome: 'VAULT_LOCKED', detail: '');
    final known = _slots.where((each) => each.share == share).firstOrNull;
    if (known != null) {
      return EnrollDeviceAnswer(outcome: 'ALREADY_ENROLLED', slot: _slotOf(known.slot.id), detail: '');
    }
    final id = 'slot-${_slots.length}';
    _slots.add((
      slot: Keyslot(
        id: id,
        name: name,
        storage: storage,
        enrolled: DateTime.now().toUtc().toIso8601String(),
        lastUsed: '',
        self: false,
        recovery: false,
      ),
      share: share,
    ));
    return EnrollDeviceAnswer(outcome: 'ENROLLED', slot: _slotOf(id), detail: '');
  }

  RevokeKeyslotAnswer _revokeKeyslot(RevokeKeyslotRequest asked) {
    final id = asked.id;
    String outcome;
    if (!_slots.any((each) => each.slot.id == id)) {
      outcome = 'NO_SUCH_SLOT';
    } else if (_slots.length == 1) {
      outcome = 'LAST_WAY_IN';
    } else {
      _slots.removeWhere((each) => each.slot.id == id);
      if (_openedBy == id) _openedBy = '';
      outcome = 'REVOKED';
    }
    return RevokeKeyslotAnswer(outcome: outcome, remaining: _slotListing, detail: '');
  }

  UnlockWithShareAnswer _unlockWithShare(UnlockWithShareRequest asked) {
    final at = _slots.indexWhere((each) => each.share.isNotEmpty && each.share == asked.share);
    if (at < 0) return const UnlockWithShareAnswer(outcome: 'SHARE_REJECTED', until: '', detail: '');
    final (:slot, :share) = _slots[at];
    _openedBy = slot.id;
    _slots[at] = (slot: _slotAs(slot, self: false, lastUsed: DateTime.now().toUtc().toIso8601String()), share: share);
    // A share for a vault that is already open is not refused: it reads the vault again and replaces
    // the bound, so asking for another hour is expressible (measured on the daemon).
    _open = true;
    _bound?.cancel();
    var until = '';
    if (asked.minutes case final minutes?) {
      final end = DateTime.now().toUtc().add(Duration(minutes: minutes));
      until = end.toIso8601String();
      _bound = Timer(Duration(minutes: minutes), () => _open = false);
    }
    return UnlockWithShareAnswer(outcome: 'UNLOCKED', until: until, slot: _slotOf(slot.id), detail: '');
  }

  /// Whether work can start, answered before anything is created.
  ///
  /// It acts on the situation rather than answering canned: the three outcomes that mean
  /// different actions are each reachable, and `credential` names the key that was looked for
  /// rather than the one that ought to apply.
  CanStartAnswer _canStart(CanStartRequest asked) {
    final agent = asked.agent ?? '';
    // Without an agent neither one nor what it signs in with is asked for.
    if (asked.noAgent == true) {
      if (situation == 'upstream-unreadable') {
        return _readiness('UPSTREAM_KEY_REFUSED', detail: '$_refusedKey Run: $_keyFix');
      }
      return _readiness('READY', ready: true, detail: 'no agent runs');
    }
    if (situation == 'no-agent') {
      return _readiness('NO_AGENT', detail: 'nothing is installed here to run work with');
    }
    if (situation == 'vault-locked' || !_open) {
      return _readiness('VAULT_LOCKED', agent: agent, detail: 'the vault is locked, so nothing can say what it holds');
    }
    if (situation == 'no-credential') {
      return _readiness(
        'CREDENTIAL_MISSING',
        agent: agent,
        provider: 'a-provider',
        // The provider's name, which is what is actually looked up — an older vault answers
        // under the agent's own name, and naming the wrong one reports a key missing from a
        // vault that has it.
        credential: 'a-provider',
        detail: "the vault holds no credential for 'a-provider'",
      );
    }
    if (situation == 'upstream-unreadable') {
      return _readiness('UPSTREAM_KEY_REFUSED', agent: agent, detail: '$_refusedKey Run: $_keyFix');
    }
    if (asked.online == true) {
      if (asked.repository == null) {
        return _readiness('ONLINE_REFUSED', detail: 'an online start names the repository its work is for');
      }
      if (!certifies) return _readiness('SIGNING_KEY_MISSING', detail: _noKey, addKeyCommand: _addKey);
    }
    if (agent == 'other-agent') {
      return _readiness(
        'NO_PROVIDER_CHOSEN',
        agent: agent,
        detail: 'names no default provider, so one has to be chosen',
      );
    }
    return _readiness(
      'READY',
      ready: true,
      agent: agent.isEmpty ? 'an-agent' : agent,
      provider: 'a-provider',
      credential: 'a-provider',
      agentSource: agent.isEmpty ? 'SIGNED_IN' : 'FLAG',
      agentFoundIn: agent.isEmpty ? '/home/person/.an-agent/credentials' : '',
    );
  }

  /// What Porelo says it tried when the upstream refused, and the command that fixes it.
  static const _refusedKey = "git@github.com refused the deploy key 'checkout-deploy' from the vault.";
  static const _keyFix = 'porelo project key checkout';

  CanStartAnswer _readiness(
    String outcome, {
    bool ready = false,
    String agent = '',
    String provider = '',
    String credential = '',
    String detail = '',
    String agentSource = '',
    String agentFoundIn = '',
    List<String> addKeyCommand = const [],
  }) => CanStartAnswer(
    ready: ready,
    missing: const [],
    outcome: outcome,
    agent: agent,
    provider: provider,
    credential: credential,
    storeCommand: const [],
    importCommand: const [],
    agentSource: agentSource,
    agentFoundIn: agentFoundIn,
    signedIn: const [],
    loginCommand: const [],
    detail: detail,
    host: '',
    hostKeys: const [],
    settingsToAllow: const [],
    settingsHash: '',
    file: '',
    commit: '',
    sources: const [],
    addKeyCommand: addKeyCommand,
    runtimeNotice: runtimeNotice,
  );

  /// Removes what Porelo built for a project, or says what it would remove.
  ///
  /// **It refuses rather than decides**, on the same two things the daemon does: a ref nobody has
  /// reviewed, and a task that is up. `keeps` names the operator's own file so a confirmation can
  /// say it survives without this end having to know which things are Porelo's.
  RemoveProjectAnswer _deleteProject(RemoveProjectRequest asked) {
    final name = asked.name;
    final preview = asked.dryRun == true;
    final force = asked.force == true;
    const signer = MachineKey(principal: '', key: '', line: '', fingerprint: '');

    if (!_projects.any((project) => project.name == name)) {
      return const RemoveProjectAnswer(
        outcome: 'NO_SUCH_PROJECT',
        removes: [],
        keeps: [],
        unreviewed: [],
        running: [],
        detail: 'nothing here knows that project',
        keys: [],
        signer: signer,
      );
    }

    // What a person recognizes, in the order somebody would think of them.
    final removes = [
      Removal(kind: 'MIRROR', what: '/srv/$name/.porelo/mirror'),
      Removal(kind: 'IMAGE', what: 'porelo/$name:latest'),
      Removal(kind: 'BUILD', what: '/srv/$name/.porelo/build'),
      Removal(kind: 'REGISTRY', what: name),
      for (final task in _of(name)) Removal(kind: 'TASK', what: task.name),
    ];
    // The gate is the checkout project's, so only that one can hold unreviewed work here.
    final unreviewed = name == 'checkout' ? _waiting.keys.toList() : <String>[];
    final running = [
      for (final task in _of(name))
        if (task.running) task.name,
    ];

    String outcome;
    if (preview) {
      outcome = 'PREVIEWED';
    } else if (!force && unreviewed.isNotEmpty) {
      outcome = 'HOLDS_WORK';
    } else if (!force && running.isNotEmpty) {
      outcome = 'TASKS_RUNNING';
    } else {
      outcome = 'DELETED';
      tasks = tasks.where((task) => task.project != name).toList();
      // Gone from the listing as well as from the task list: a project still on screen after it
      // was removed is the one reading that would send somebody looking for what is left of it.
      _removedProjects.add(name);
      _changes.add(_snapshot);
    }

    return RemoveProjectAnswer(
      outcome: outcome,
      removes: removes,
      // Named by the contract, because a client cannot know which things are Porelo's — and one
      // that guessed would sooner or later name the operator's own file among the casualties.
      keeps: ['/srv/$name/project.yml'],
      unreviewed: unreviewed,
      running: running,
      detail: outcome == 'HOLDS_WORK' || outcome == 'TASKS_RUNNING' ? 'nothing was removed' : '',
      keys: const [],
      signer: signer,
    );
  }

  /// Stops every running task at once, and never removes anything.
  ///
  /// It acts: the tasks really do stop being listed as running, and `Start` brings them back —
  /// a stand-in that answered *stopped* and went on listing them as up is how a working interface
  /// looks like one where nothing happens.
  PanicAnswer _panic(PanicRequest asked) {
    final preview = asked.dryRun == true;
    final stopping = tasks.where((task) => task.running).toList();
    final said = [
      for (final task in stopping)
        PanickedTask(
          name: task.name,
          helpers: task.helpers,
          // A dry run attempts nothing, so nothing can have survived it — which is not the
          // same as nothing surviving, and must never be drawn as though it were.
          surviving: situation == 'helper-survives' && !preview && task.name == 'porelo-checkout-shell'
              ? const ['porelo-checkout-shell-gate (pid 4711)']
              : const [],
        ),
    ];

    // The hold is written before any task is stopped, and one that cannot be written stops them all the same.
    final hold = preview || emergencyHoldFails != null ? _emergencyHold : holdForEmergency();
    if (!preview) {
      for (final task in stopping) {
        task.stop();
      }
      _changes.add(_snapshot);
    }

    return PanicAnswer(
      tasks: said,
      // A helper that outlived its stop. Named rather than counted, because somebody has to kill
      // it by hand — and a machine where this is empty proves nothing about one where it is not.
      surviving: situation == 'helper-survives' && !preview
          ? const ['porelo-checkout-shell-gate (pid 4711)']
          : const [],
      unrecorded: const [],
      previewed: preview,
      journalled: '',
      hold: hold,
      holdFailed: emergencyHoldFails,
    );
  }

  /// What each running task has been let reach beyond what its project declares.
  ///
  /// Kept, because the point of this stand-in is to act: a second call asking for the same name
  /// must answer `NO_CHANGE`, and a widened task must go on being widened.
  final Map<String, Set<String>> _granted = <String, Set<String>>{};

  /// Projects it was started with beside its own, each on the repository it was given.
  final List<({String name, String url, String commit})> _seeded = <({String name, String url, String commit})>[];

  /// Takes names back from a running task.
  ///
  /// **It stops new connections and not the ones already running.** Nothing here models that,
  /// because nothing here has traffic; the interface says it, and this is where the wording is
  /// checked against a real reply.
  NarrowTaskAnswer _narrowTask(NarrowTaskRequest asked) {
    final name = asked.task;
    final scope = _scope(asked.scope);

    final task = _named(name);
    if (task == null || !task.running) {
      return _narrowed('NOT_RUNNING', detail: 'there is no running container called $name');
    }

    // Anything not granted to this run is ignored rather than an error.
    final already = _granted[name] ?? const <String>{};
    final closes = asked.domains.where(already.contains).toList();
    if (closes.isEmpty) {
      return _narrowed('NO_CHANGE', detail: 'none of those is granted to this run');
    }
    if (asked.dryRun == true) {
      return _narrowed('PREVIEWED', closes: closes);
    }

    _granted[name]?.removeAll(closes);

    if (scope == 'RUN_AND_PROJECT' && _fileOf(task.project).isEmpty) {
      return _narrowed(
        'NO_PROJECT_FILE',
        closes: closes,
        detail: 'taken back from the run; no project file is recorded, so nothing was written',
      );
    }
    return _narrowed('NARROWED', closes: closes, persisted: scope == 'RUN_AND_PROJECT');
  }

  static NarrowTaskAnswer _narrowed(
    String outcome, {
    List<String> closes = const [],
    bool persisted = false,
    String detail = '',
  }) => NarrowTaskAnswer(outcome: outcome, closes: closes, persisted: persisted, detail: detail);

  /// Turns enforcement on or off on a task that is already running.
  ///
  /// **It opens nothing.** The ruleset stays loaded whichever mode is chosen; what changes is
  /// whether a blocked connection produces a question.
  SetClearanceAnswer _setClearance(SetClearanceRequest asked) {
    final SetClearanceRequest(task: name, :mode) = asked;

    if (!const <String>['prompt', 'allow', 'deny', 'off'].contains(mode)) {
      return _clearance('UNKNOWN_MODE', detail: '"$mode" is not a mode this machine knows');
    }
    final task = _named(name);
    if (task == null) {
      return _clearance('NO_SUCH_TASK', detail: 'nothing here knows $name');
    }
    if (!task.running) {
      return _clearance('NOT_RUNNING', detail: '$name is not up');
    }

    final was = task.clearance;
    // Not a failure: it was already in that mode and nothing was restarted.
    if (was == mode) return _clearance('UNCHANGED', was: was);
    if (asked.dryRun == true) return _clearance('PREVIEWED', was: was, now: mode);

    task.clearance = mode;
    _changes.add(_snapshot);
    return _clearance('CHANGED', was: was, now: mode);
  }

  // `now` is empty when nothing changed, exactly as the contract says.
  static SetClearanceAnswer _clearance(String outcome, {String was = '', String now = '', String detail = ''}) =>
      SetClearanceAnswer(outcome: outcome, was: was, now: now, detail: detail);

  /// The scope of a widening or a narrowing, as the contract spells it.
  ///
  /// No default, and the daemon will not invent one: this run and this project are different
  /// intentions and choosing between them is not the daemon's to do. **Any other spelling is
  /// refused**: accepting it let `NarrowTask` go out as `runAndProject` and be read as run-only.
  static String _scope(String scope) => switch (scope) {
    '' => throw const MockRefusal('ScopeRequired'),
    'RUN' || 'RUN_AND_PROJECT' => scope,
    _ => throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'scope'}),
  };

  WidenTaskAnswer _widenTask(WidenTaskRequest asked) {
    final name = asked.task;
    final scope = _scope(asked.scope);

    final task = _named(name);
    if (task == null || !task.running) {
      return _widened('NOT_RUNNING', detail: 'there is no running container called $name');
    }
    if (task.securityClass == 'offline') {
      return _widened('REFUSED_BY_CLASS', detail: "an offline project's tasks reach nothing");
    }

    // In the order asked for, and only what it does not have already.
    final already = _granted[name] ?? const <String>{};
    final opens = asked.domains.where((host) => !already.contains(host)).toList();
    if (opens.isEmpty) {
      return _widened('NO_CHANGE', detail: 'it can reach all of that already');
    }
    if (asked.dryRun == true) return _widened('PREVIEWED', opens: opens);

    _granted.putIfAbsent(name, () => <String>{}).addAll(opens);

    // The run was widened either way. Whether the file was written is the other half, and a
    // project whose file has moved is the case where the two answers differ.
    if (scope == 'RUN_AND_PROJECT' && _fileOf(task.project).isEmpty) {
      return _widened(
        'NO_PROJECT_FILE',
        opens: opens,
        detail: 'the run can reach it; no project file is recorded, so nothing was written',
      );
    }
    return _widened('WIDENED', opens: opens, persisted: scope == 'RUN_AND_PROJECT');
  }

  static WidenTaskAnswer _widened(
    String outcome, {
    List<String> opens = const [],
    bool persisted = false,
    String detail = '',
  }) => WidenTaskAnswer(outcome: outcome, opens: opens, persisted: persisted, detail: detail);

  String _fileOf(String project) => _projects.where((each) => each.name == project).firstOrNull?.file ?? '';

  static List<String> _domainsOf(String name) =>
      _installed.where((set) => set.name == name).firstOrNull?.domains ?? const [];

  /// Whether this machine can run a task.
  ///
  /// **One `DEGRADED` and the rest fine**, because a report that is all green proves nothing about
  /// the screen that has to tell three states apart — and degraded is the one that leaves a
  /// machine running while being worth knowing about.
  DoctorAnswer get _doctor => DoctorAnswer(
    probes: [
      _probe('podman', 'OK', '5.2.1', ''),
      _probe('hook registration', 'OK', 'registered for this user', ''),
      _probe('rootless network', 'OK', 'pasta', ''),
      _probe('pasta', 'OK', 'pasta knows --map-host-loopback', ''),
      _probe('nft', 'OK', 'v1.0.9', ''),
      _probe('git', 'OK', '2.45.2', ''),
      _probe('nsenter', 'OK', 'util-linux 2.40', ''),
      _probe('SELinux policy', 'OK', 'loaded', ''),
      _probe(
        'keyring',
        'DEGRADED',
        'libkeyutils is not installed, so no passphrase can be cached and every vault command asks again',
        'install keyutils',
      ),
    ],
    // DEGRADED leaves it ready: the machine runs tasks, and the report says how well.
    ready: true,
  );

  static Probe _probe(String name, String state, String detail, String action) =>
      Probe(name: name, state: state, detail: detail, action: action);

  /// Which providers this machine has.
  ProvidersAnswer get _providers => const ProvidersAnswer(
    providers: [
      Provider(
        name: 'a-provider',
        label: 'A Provider',
        upstream: 'api.anthropic.com',
        dialects: ['api-key', 'oauth'],
        authenticated: true,
        credentialType: 'api-key',
        credentialName: 'a-provider',
        storeCommand: 'porelo vault put a-provider',
      ),
      // Not authenticated: its vault keeps nothing for it.
      Provider(
        name: 'other-provider',
        label: 'Another Provider',
        upstream: 'api.other.test',
        dialects: ['oauth'],
        authenticated: false,
        credentialType: '',
        credentialName: 'other-provider',
        storeCommand: 'porelo vault put other-provider --type oauth',
      ),
    ],
    readable: true,
  );

  /// The one API key an agent holds here in a file of its own.
  static const _theKeyItsAgentHolds = ImportableCredential(agent: 'an-agent', provider: 'a-provider', kind: 'api-key');

  /// Seals an API key of this stand-in, of its vault or of its agent, to a host's key: a placeholder, there is no value
  /// here to seal.
  SealCredentialAnswer _sealCredential(SealCredentialRequest asked) {
    SealCredentialAnswer said(String outcome, {String sealed = '', String name = '', String kind = ''}) =>
        SealCredentialAnswer(outcome: outcome, sealed: sealed, name: name, kind: kind, detail: '');
    if (asked.name case final name?) {
      if (!_credentials.readable) return said('VAULT_LOCKED');
      // By the provider's name alone, never by the record's id; there is no plain entry to find.
      final record = _providers.providers.any((each) => each.name == name)
          ? _records.values.where((each) => each.instance.adapter == name && each.source == 'VAULT').firstOrNull
          : null;
      if (record == null) return said('NO_SUCH_ENTRY');
      if (const {'oauth', 'access-token'}.contains(record.kind)) return said('SIGN_IN_INSTEAD', name: name);
      return said('SEALED', sealed: 'bW9jaw==', name: name, kind: record.kind);
    }
    const held = _theKeyItsAgentHolds;
    if ((asked.agent ?? held.agent) != held.agent || (asked.provider ?? held.provider) != held.provider) {
      return said('NOTHING_TO_IMPORT');
    }
    return said('SEALED', sealed: 'bW9jaw==', name: held.provider, kind: held.kind);
  }

  /// Imports the API key an agent already holds here, for the provider asked and stored under it.
  ImportCredentialAnswer _importCredential(ImportCredentialRequest asked) {
    final agent = asked.agent;
    // An empty name matches nothing, and omitting it means "the only one installed". Two
    // different things, kept apart here as they are on the daemon.
    if (agent != null && agent != 'an-agent') {
      return ImportCredentialAnswer(
        outcome: 'NO_SUCH_AGENT',
        name: '',
        type: '',
        length: 0,
        source: '',
        detail: "no agent called '$agent' is installed here",
      );
    }
    if (asked.provider != null && asked.provider != _theKeyItsAgentHolds.provider) {
      return const ImportCredentialAnswer(
        outcome: 'NOTHING_TO_IMPORT',
        name: '',
        type: '',
        length: 0,
        source: '',
        detail: '',
      );
    }
    return ImportCredentialAnswer(
      outcome: 'IMPORTED',
      name: _theKeyItsAgentHolds.provider,
      type: _theKeyItsAgentHolds.kind,
      length: 51,
      source: '/home/somebody/.config/an-agent/credentials.json',
      detail: '',
    );
  }

  /// What has been backed up, by project. **A record rather than a listing of files**: a bundle
  /// is written wherever an operator names it, so nothing could work this out afterwards.
  final Map<String, List<Backup>> _backupRecords = {
    'checkout': [
      Backup(
        taken: DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String(),
        bundle: '/srv/checkout/backups/before-sync.bundle',
        refs: 2,
        present: true,
        bytes: 4823 * 1024,
      ),
      // A bundle somebody moved. Listed, because it was taken — dropping it would say the backup
      // was never made, which is a different and worse statement.
      Backup(
        taken: DateTime.now().toUtc().subtract(const Duration(days: 2)).toIso8601String(),
        bundle: '/srv/checkout/backups/last-week.bundle',
        refs: 5,
        present: false,
        bytes: 0,
      ),
    ],
  };

  static const _home = '/home/person';

  /// The folders of this machine, each with those in it; one named here and not listed cannot be entered.
  static const _folders = <String, List<String>>{
    '/': <String>['home'],
    '/home': <String>['person'],
    _home: <String>['.config', 'locked', 'src'],
    '$_home/.config': <String>[],
    '$_home/src': <String>['app', 'empty'],
    '$_home/src/app': <String>['lib'],
    '$_home/src/app/lib': <String>[],
    '$_home/src/empty': <String>[],
  };

  /// The checkouts among them, each with its branch and its origin.
  static const _checkouts = <String, (String, String)>{
    '$_home/src/app': ('main', 'https://forge.example.test/team/app.git'),
  };

  static String _inFolder(String folder, String name) => folder == '/' ? '/$name' : '$folder/$name';

  static String? _above(String path) => path == '/' ? null : path.substring(0, path.lastIndexOf('/').clamp(1, 4096));

  static MockRefusal _folderRefused(String path) {
    final above = _above(path);
    final there = above != null && (_folders[above]?.contains(path.split('/').last) ?? false);
    return MockRefusal('FolderRefused', <String, dynamic>{'path': path, 'reason': there ? 'NO_ACCESS' : 'NOT_THERE'});
  }

  static MockRefusal _notGiven(String path, String reason) =>
      MockRefusal('HostDirectoryRefused', <String, dynamic>{'path': path, 'reason': reason});

  /// Refuses a folder that cannot be given to a task: one that is not among this machine's, or that it cannot open.
  static void _canGive(String path) {
    if (!path.startsWith('/')) {
      throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'hostDirectory'});
    }
    if (_folders.containsKey(path)) return;
    final there = _folders[_above(path)]?.contains(path.split('/').last) ?? false;
    throw _notGiven(path, there ? 'KEPT_CLOSED' : 'NOT_THERE');
  }

  static String _absolute(String path) =>
      path.startsWith('/') ? path : throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'path'});

  FolderAnswer _folder(FolderRequest asked) {
    final path = _absolute(asked.path ?? _home);
    final names = _folders[path] ?? (throw _folderRefused(path));
    return FolderAnswer(
      path: path,
      parent: _above(path),
      home: _home,
      checkout: _checkouts.containsKey(path),
      entries: [
        for (final name in names.where((each) => asked.hidden == true || !each.startsWith('.')).skip(asked.from ?? 0))
          FolderEntry(
            name: name,
            path: _inFolder(path, name),
            checkout: _checkouts.containsKey(_inFolder(path, name)),
            link: false,
            readable: _folders.containsKey(_inFolder(path, name)),
          ),
      ],
    );
  }

  CheckoutAnswer _checkout(CheckoutRequest asked) {
    final path = _absolute(asked.path);
    if (!_folders.containsKey(path)) throw _folderRefused(path);
    final (branch, origin) =
        _checkouts[path] ??
        (throw MockRefusal('FolderRefused', <String, dynamic>{'path': path, 'reason': 'NO_CHECKOUT'}));
    return CheckoutAnswer(path: path, branch: branch, origin: origin, central: origin);
  }

  /// A first start in a checkout: found Maven, once, and known after a yes.
  FirstStartAnswer _firstStart(FirstStartRequest asked) {
    final name = _firstProject(asked.checkout);
    final known = _firstStartsApproved.contains(asked.checkout);
    return FirstStartAnswer(
      outcome: known ? 'KNOWN' : 'ASK_NEW',
      found: known ? const [] : const [Finding(what: 'tool', value: 'maven', source: 'pom.xml', note: '')],
      hosts: known ? const [] : const ['repo.maven.apache.org'],
      marked: const [],
      file: known ? '' : 'project: $name\n',
      fileName: '',
      project: name,
      hash: known ? '' : 'mock-hash',
      notes: const [],
      kinds: known ? const [] : const [ProjectKind(key: 'java', name: 'Java')],
      tools: known
          ? const []
          : const [
              FirstStartTool(key: 'java', name: 'Java', asks: []),
              FirstStartTool(key: 'maven', name: 'Maven', asks: []),
            ],
      failures: const [],
    );
  }

  static String _firstProject(String checkout) => '${checkout.split('/').last}-project';

  /// A yes to the first start asked about.
  ConfirmFirstStartAnswer _confirmFirstStart(ConfirmFirstStartRequest asked) {
    _firstStartsApproved.add(asked.checkout);
    return ConfirmFirstStartAnswer(project: _firstProject(asked.checkout));
  }

  final Set<String> _firstStartsApproved = <String>{};

  /// What a task's image was built with: a project's from its `project.yml`, Default's from Porelo.
  ImageSettingsAnswer _imageSettings(ImageSettingsRequest asked) {
    final task = _named(asked.task);
    if (task == null) throw const MockRefusal('NoSuchTask');
    final source = task.project == 'default' ? 'porelo' : 'project.yml';
    ImageSetting from(String value, [String? where]) => ImageSetting(value: value, source: where ?? source);
    return ImageSettingsAnswer(
      known: true,
      baseImage: from('ubuntu:26.04'),
      packages: [from('jq')],
      tools: [from('git', 'porelo')],
      lines: [from('RUN apt-get install -y jq')],
      agent: from('claude', 'agent package'),
      agentVersion: '1.0.0',
      securityClass: from('standard'),
      recorded: '2026-11-05T09:00:00Z',
      removed: const [],
    );
  }

  /// What a task holds that never reached the gate.
  ///
  /// **Three answers, and the mock has to be able to give all three** — *holds nothing*, *holds
  /// this much*, and *nobody could look* — because a fake that only ever succeeded would prove
  /// none of what the screen is careful about.
  WorkHeldAnswer _workHeld(WorkHeldRequest asked) {
    final name = asked.task;
    final task = _named(name);
    // A name that is no task at all is a refusal, never an unreadable answer: those are different
    // failures, and merging them makes a wrong argument arrive as a legitimate reading.
    if (task == null) throw const MockRefusal('NoSuchTask');

    if (task.running) {
      // Current, so no instant: "holds" rather than "held".
      return WorkHeldAnswer(
        readable: true,
        changedFiles: name.endsWith('-shell') ? 3 : 0,
        unpushedCommits: name.endsWith('-shell') ? 2 : 0,
      );
    }
    if (name == 'porelo-checkout-tests') {
      // Killed, or stopped by a Porelo that left no note. Not "nothing".
      return const WorkHeldAnswer(readable: false, changedFiles: 0, unpushedCommits: 0);
    }
    // Stopped with a note: what was true then, and when.
    return WorkHeldAnswer(
      readable: true,
      changedFiles: 0,
      unpushedCommits: 4,
      asOf: DateTime.now().toUtc().subtract(const Duration(minutes: 40)).toIso8601String(),
    );
  }

  // Newest first, and empty is ordinary: a project nobody has backed up.
  BackupsAnswer _backups(BackupsRequest asked) => BackupsAnswer(backups: _backupRecords[asked.project] ?? const []);

  DeleteBackupAnswer _deleteBackup(DeleteBackupRequest asked) {
    final DeleteBackupRequest(:project, :bundle) = asked;
    final preview = asked.dryRun == true;
    final records = _backupRecords[project] ?? const <Backup>[];
    final record = records.where((each) => each.bundle == bundle).firstOrNull;
    if (record == null) {
      // Refused rather than obeyed: otherwise this is a file-deletion primitive wearing a
      // backup's name, reachable by anything that can open the socket.
      return const DeleteBackupAnswer(
        outcome: 'NO_SUCH_BACKUP',
        fileRemoved: false,
        refs: 0,
        detail: 'no record names that path',
      );
    }
    if (!preview) {
      _backupRecords[project] = records.where((each) => each.bundle != bundle).toList();
    }
    return DeleteBackupAnswer(
      outcome: preview ? 'PREVIEWED' : 'DELETED',
      // False with DELETED means the record was cleared for a bundle somebody had already
      // moved — a tidy-up, not a loss.
      fileRemoved: record.present,
      refs: record.refs,
      detail: '',
    );
  }

  RestoreBackupAnswer _restoreBackup(RestoreBackupRequest asked) {
    final RestoreBackupRequest(:project, :bundle) = asked;
    final preview = asked.dryRun == true;
    final records = _backupRecords[project] ?? const <Backup>[];
    if (!records.any((each) => each.bundle == bundle)) {
      return const RestoreBackupAnswer(
        outcome: 'NO_SUCH_BACKUP',
        mirror: '',
        unreviewed: [],
        detail: 'no record names that path',
      );
    }
    // The checkout gate holds unreviewed work, so restoring over it destroys the only copy
    // there has ever been. That is the refusal worth having.
    final unreviewed = project == 'checkout' ? _waiting.keys.toList() : <String>[];
    final refused = unreviewed.isNotEmpty && !preview && asked.force != true;
    return RestoreBackupAnswer(
      outcome: preview
          ? 'PREVIEWED'
          : refused
          ? 'HOLDS_WORK'
          : 'RESTORED',
      mirror: '/srv/$project/.porelo/mirror',
      // Filled under force too: it is what force destroyed, and that belongs in the record
      // afterwards rather than only in the warning.
      unreviewed: unreviewed,
      detail: '',
    );
  }

  SyncUpstreamAnswer _syncUpstream(SyncUpstreamRequest asked) => switch (asked.project) {
    // Offline: nothing was tried, and zero would read as up to date.
    'billing' => const SyncUpstreamAnswer(
      outcome: 'MEASURED',
      behind: 0,
      measured: false,
      reason: 'OFFLINE',
      detail: '',
    ),
    'never-run' => const SyncUpstreamAnswer(
      outcome: 'NO_MIRROR',
      behind: 0,
      measured: false,
      reason: 'NEVER_CHECKED',
      detail: '',
    ),
    _ => const SyncUpstreamAnswer(outcome: 'MEASURED', behind: 3, measured: true, reason: 'MEASURED', detail: ''),
  };

  /// What this mock answers when asked which node it is.
  final String _nodeId = 'mock-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';

  /// Projects removed by `RemoveProject`, which stop being listed.
  final Set<String> _removedProjects = <String>{};

  /// Every project on the machine, assembled the way the daemon assembles it.
  ///
  /// `never-run` is here on purpose: a project with no tasks, which a client deriving projects
  /// from the task list could never show. `no-file` is the other state worth having — listed, and
  /// nothing can act on it.
  List<Project> get _projects => [
    for (final project in _listedProjects)
      if (!_removedProjects.contains(project.name)) project,
    for (final (:name, :url, commit: _) in _seeded)
      if (!_removedProjects.contains(name) && !_listedProjects.any((each) => each.name == name))
        _project(
          name,
          file: '/srv/$name/project.yml',
          mirror: '/srv/$name/.porelo/mirror',
          repositories: [_repository(name, own: true, upstream: url)],
        ),
  ];

  List<Project> get _listedProjects => situation == 'host' ? _hostProjects : _everyProject;

  List<Project> get _hostProjects => [
    _project(
      'checkout',
      file: '/srv/checkout/project.yml',
      preparedState: 'ABSENT',
      behindReason: 'NEVER_CHECKED',
      pending: _waiting.length,
    ),
  ];

  List<Project> get _everyProject => [
    _project(
      'checkout',
      file: '/srv/checkout/project.yml',
      mirror: '/srv/checkout/.porelo/mirror',
      prepared: true,
      preparedState: 'READY',
      behind: 3,
      behindMeasured: DateTime.now().toUtc().subtract(const Duration(minutes: 20)).toIso8601String(),
      behindReason: 'MEASURED',
      pending: _waiting.length,
      repositories: switch (situation) {
        // A host of the project, carrying its repository on its forge: the window watches its pull requests.
        'pull-request' => [
          _repository(
            'checkout',
            own: true,
            upstream: 'http://127.0.0.1:3001/checkout/checkout.git',
            carriedHere: true,
          ),
        ],
        // A host of the project whose approved main is ahead of central until it is brought there.
        'central-ahead' => [
          _repository('checkout', own: true, upstream: '/srv/checkout'),
          _repository(
            'payments-api',
            own: false,
            upstream: 'http://127.0.0.1:3001/checkout/payments-api.git',
            carriedHere: true,
            central: _centralAhead == 0 ? 'up-to-date' : 'ahead',
            ahead: _centralAhead,
            aheadMeasured: _centralMeasured.toUtc().toIso8601String(),
          ),
        ],
        _ => const [],
      },
    ),
    _project(
      'billing',
      securityClass: 'offline',
      file: '/srv/billing/project.yml',
      prepared: true,
      preparedState: 'STALE',
      // An offline project reaches nothing, so nothing was tried. Distinct from zero.
      behindReason: 'OFFLINE',
    ),
    // Nothing has run here, so no image was ever built.
    _project(
      'never-run',
      securityClass: '',
      file: '/srv/never-run/project.yml',
      preparedState: 'ABSENT',
      behindReason: 'NEVER_CHECKED',
    ),
    _project(
      'moved-away',
      mirror: '/srv/moved/.porelo/mirror',
      prepared: true,
      preparedState: 'UNKNOWN',
      behindMeasured: DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String(),
      behindReason: 'FAILED',
      behindDetail: 'the upstream refused the connection',
      pending: 1,
    ),
  ];

  Project _project(
    String name, {
    String securityClass = 'guarded',
    String file = '',
    String mirror = '',
    bool prepared = false,
    String preparedState = '',
    int behind = 0,
    String behindMeasured = '',
    String behindReason = '',
    String behindDetail = '',
    int pending = 0,
    List<Repository> repositories = const [],
  }) => Project(
    name: name,
    securityClass: securityClass,
    file: file,
    carried: false,
    hostedHere: false,
    mirror: mirror,
    pending: pending,
    tasks: _of(name).length,
    running: _running(name),
    prepared: prepared,
    lastUsed: '',
    repositories: repositories,
    preparedState: preparedState,
    behind: behind,
    behindMeasured: behindMeasured,
    behindReason: behindReason,
    behindDetail: behindDetail,
    credentials: const {},
  );

  static Repository _repository(
    String name, {
    required bool own,
    required String upstream,
    bool? carriedHere,
    String? central,
    int? ahead,
    String? aheadMeasured,
  }) => Repository(
    name: name,
    own: own,
    upstream: upstream,
    mirror: '',
    pending: 0,
    behind: 0,
    behindMeasured: '',
    behindReason: '',
    behindDetail: '',
    ahead: ahead,
    aheadMeasured: aheadMeasured,
    central: central,
    carriedHere: carriedHere,
    tasks: 0,
    running: 0,
    egress: const [],
    limits: const ResolvedLimits(memory: '', cpus: '', pids: 0, memoryFrom: '', cpusFrom: '', pidsFrom: ''),
    agent: '',
    nickname: '',
    goesBy: '',
  );

  /// Which logs a task has. A task that was purged has none, and that is a normal answer.
  LogsAnswer _logs(LogsRequest asked) => LogsAnswer(
    logs: [
      for (final name in <String>{
        ...logs,
        for (final key in _logOutputs.keys)
          if (key.$1 == asked.task) key.$2,
      })
        Log(
          name: name,
          bytes: _sizes[name] ?? 182_311,
          at: '2026-09-07T14:12:00Z',
          // Absent for the two whose names say what they are, which is the case the interface
          // has to render as nothing rather than as a blank line.
          what: _what[name],
        ),
    ],
  );

  /// What each file holds, for the ones whose names do not say.
  ///
  /// **The daemon's sentence, not this end's.** It is here because the mock stands in for the
  /// daemon; the interface composes none of it and shows nothing where there is nothing.
  static const _what = <String, String>{
    'events.jsonl':
        'What the firewall blocked. Read this when a task starts and then does '
        'nothing.',
    'reader.err':
        'Standard error of the reader hook, which writes events.jsonl. Empty is normal; '
        'anything here means the record of blocks may be incomplete.',
  };

  static const _sizes = <String, int>{'gate.log': 4096, 'events.jsonl': 9_212, 'reader.err': 0};

  int _nextOutput = 0;
  final Map<(String, String), _MockOutput> _logOutputs = {};
  final Map<String, _MockOutput> _recordings = {};

  /// Begins a new log with [lines]; its positions belong to this reading alone.
  void recordLog(String task, String log, List<String> lines) =>
      _logOutputs[(task, log)] = _MockOutput('output-${_nextOutput++}', lines);

  /// Begins a new session recording with [lines], or keeps none when null.
  void recordScreen(String task, List<String>? lines) {
    if (lines == null) {
      _recordings.remove(task);
    } else {
      _recordings[task] = _MockOutput('output-${_nextOutput++}', lines);
    }
  }

  _MockOutput _logOutput(String task, String log) {
    if (!logs.contains(log) && !_logOutputs.containsKey((task, log))) _noSuchLog(task, log);
    return _logOutputs.putIfAbsent((task, log), () => _MockOutput('output-${_nextOutput++}', _logLines(log)));
  }

  Never _noSuchLog(String task, [String log = '']) =>
      throw MockRefusal('NoSuchLog', <String, dynamic>{'task': task, 'log': log});

  LogBeforeAnswer _logBefore(LogBeforeRequest asked) {
    final LogBeforeRequest(:task, :log, :of, :before, lines: count) = asked;
    final (:lines, :offset, :atStart) = _before(
      _logOutput(task, log),
      of: of,
      before: before,
      count: count,
      gone: () => _noSuchLog(task, log),
    );
    return LogBeforeAnswer(lines: lines, offset: offset, atStart: atStart);
  }

  ScreenAnswer _screen(ScreenRequest asked) {
    final output = _recordings[asked.task];
    final last = asked.last ?? 1000;
    final task = _named(asked.task);
    return ScreenAnswer(
      lines: output == null
          ? const []
          : output.lines.sublist(output.lines.length > last ? output.lines.length - last : 0),
      live: task != null && task.running && task.mode == 'SHELL',
      end: output?.end,
      of: output?.of ?? '',
    );
  }

  ScreenBeforeAnswer _screenBefore(ScreenBeforeRequest asked) {
    final ScreenBeforeRequest(:task, :of, :before, lines: count) = asked;
    final (:lines, :offset, :atStart) = _before(
      _recordings[task] ?? _noSuchLog(task),
      of: of,
      before: before,
      count: count,
      gone: () => _noSuchLog(task),
    );
    return ScreenBeforeAnswer(lines: lines, offset: offset, atStart: atStart);
  }

  static ({List<String> lines, int offset, bool atStart}) _before(
    _MockOutput output, {
    required String of,
    required int before,
    required int count,
    required Never Function() gone,
  }) {
    if (of != output.of || before > output.end) gone();
    final end = before == output.end ? output.lines.length : output.starts.indexOf(before);
    if (end < 0 || count < 1 || count > 1000) {
      throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'before'});
    }
    final first = end > count ? end - count : 0;
    return (
      lines: output.lines.sublist(first, end),
      offset: first < output.starts.length ? output.starts[first] : 0,
      atStart: first == 0,
    );
  }

  Stream<TailAnswer> _tail(TailRequest asked) async* {
    final output = _logOutput(asked.task, asked.log);
    final last = asked.last;
    final first = last != null && last < output.lines.length ? output.lines.length - last : 0;
    if (output.lines.isEmpty) {
      yield TailAnswer(lines: const [], offset: 0, of: output.of);
    }
    for (var at = first; at < output.lines.length; at++) {
      if (pace > Duration.zero) await Future<void>.delayed(pace);
      yield TailAnswer(lines: [output.lines[at]], offset: output.starts[at], of: output.of);
    }
  }

  List<String> _logLines(String log) {
    const red = '\u001B[31m';
    const green = '\u001B[32m';
    const plain = '\u001B[0m';
    return switch (log) {
      'gate.log' => <String>[
        'gate: mirror at refs/porelo/incoming',
        'gate: waiting for a decision',
        '${green}gate: 2 commits accepted$plain',
      ],
      // What the firewall blocked. Not a line format this end may parse — it is shown as written,
      // like every other log.
      'events.jsonl' => <String>[
        '{"at":"2026-09-07T14:11:58Z","action":"deny","host":"registry.example.com:443"}',
        '{"at":"2026-09-07T14:12:01Z","action":"allow","host":"github.com:443"}',
      ],
      // The reader hook's standard error. Empty is the normal case, which is why the listing
      // gives it zero bytes: anything in it means the record of blocks may be incomplete.
      'reader.err' => <String>['reader: NFLOG group 5 already bound, 3 events may be missing'],
      _ => <String>[
        'agent: reading the prompt',
        'agent: running the tests',
        '${red}agent: 1 test failed$plain',
        'agent: waiting',
      ],
    };
  }

  /// The tasks as listed, with what Start would do to each worked out from its state.
  List<Task> get _listing => [
    for (final task in tasks)
      task.listed(
        startAction: task.running
            ? 'RUNNING'
            : situation == 'vault-locked'
            ? 'NEEDS_VAULT'
            : 'RESUME',
        handInLimit: handInLimit,
        takeOutLimit: takeOutLimit,
      ),
  ];

  /// The bytes one file handed to a task may have, as a project's `limits.hand_in` sets it.
  int handInLimit = 64 * 1024 * 1024;

  /// The bytes one file taken out of a task may have, as a project's `limits.take_out` sets it.
  int takeOutLimit = 64 * 1024 * 1024;

  final Map<String, ({int bytes, String sha256, List<int> got})> _incoming =
      <String, ({int bytes, String sha256, List<int> got})>{};

  final Map<String, List<HandIn>> _handInRecord = {};

  /// Keeps one part of a file handed to a running task, and places the file once it is whole and
  /// its SHA-256 matches, as the machine does.
  HandInAnswer _handIn(HandInRequest asked) {
    final HandInRequest(task: name, name: file, :bytes, :sha256, :offset) = asked;
    final task = _runningOrRefused(name);
    if (file.isEmpty || file.contains('/') || file.startsWith('.')) {
      throw MockRefusal('FileNameRefused', <String, dynamic>{'name': file, 'reason': 'not a plain file name'});
    }
    if (bytes > handInLimit) {
      throw MockRefusal('FileTooLarge', <String, dynamic>{'bytes': bytes, 'limit': handInLimit});
    }
    final key = '$name/$file';
    var coming = _incoming[key];
    if (coming != null && (coming.bytes != bytes || coming.sha256 != sha256)) {
      throw MockRefusal('HandInInProgress', <String, dynamic>{
        'name': file,
        'received': coming.got.length,
        'bytes': coming.bytes,
      });
    }
    coming ??= _incoming[key] = (bytes: bytes, sha256: sha256, got: <int>[]);
    if (offset != coming.got.length) {
      throw MockRefusal('PartOutOfOrder', <String, dynamic>{'name': file, 'received': coming.got.length});
    }
    coming.got.addAll(base64.decode(asked.part));
    if (coming.got.length < bytes) return HandInAnswer(received: coming.got.length);
    _incoming.remove(key);
    final actual = crypto.sha256.convert(coming.got).toString();
    if (coming.got.length != bytes || actual != sha256) {
      throw MockRefusal('FileDiffers', <String, dynamic>{'expected': sha256, 'actual': actual});
    }
    final placed = HandedFile(
      name: file,
      bytes: bytes,
      sha256: sha256,
      at: DateTime.now().toUtc().toIso8601String(),
      by: 'somebody',
      run: '$name-run-1',
    );
    final event = task.files.any((each) => each.name == file) ? 'replaced' : 'given';
    task.files = [...task.files.where((each) => each.name != file), placed];
    _changes.add(_snapshot);
    (_handInRecord[name] ??= []).add(HandIn(event: event, file: placed));
    return HandInAnswer(received: bytes, file: placed);
  }

  /// The most entries one page of a task's folder holds.
  int entriesOfAPage = 1000;

  /// The most bytes one part of a file taken out of a task holds.
  int takeOutPart = 2 * 1024 * 1024;

  /// The copies made for the files being taken out, by the name each was answered with; one taken out here is gone.
  final Map<String, ({MockTask of, String path, Uint8List whole})> copies = {};
  int _copiesMade = 0;

  /// What lies at [path] in [task]; null for nothing. The folders above each thing are there with it.
  static MockInside? _insideAt(MockTask task, String path) {
    if (task.inside[path] case final there?) return there;
    final under = path == '/' ? '/' : '$path/';
    final folder = path == '/' || path == '/workspace' || task.inside.keys.any((each) => each.startsWith(under));
    return folder ? const MockInside.folder() : null;
  }

  /// One folder of a task, running or stopped, page by page.
  FilesOfAnswer _filesOf(FilesOfRequest asked) {
    final task = _named(asked.task) ?? (throw MockRefusal('NoSuchTask', <String, dynamic>{'task': asked.task}));
    final path = _absolute(asked.path ?? '/workspace');
    final there = _insideAt(task, path);
    if (there == null || there.kind != 'FOLDER' || !there.readable) {
      throw MockRefusal('FolderRefused', <String, dynamic>{
        'path': path,
        'reason': there == null
            ? 'NOT_THERE'
            : there.kind != 'FOLDER'
            ? 'NO_FOLDER'
            : 'NO_ACCESS',
      });
    }
    final under = path == '/' ? '/' : '$path/';
    final names = {
      if (path == '/') 'workspace',
      for (final each in task.inside.keys)
        if (each.startsWith(under)) each.substring(under.length).split('/').first,
    }.where((each) => asked.hidden == true || !each.startsWith('.')).toList()..sort();
    final from = asked.from ?? 0;
    return FilesOfAnswer.fromJson(<String, Object?>{
      'path': path,
      if (path != '/') 'parent': _above(path) ?? '/',
      'home': '/workspace',
      'entries': [
        for (final name in names.skip(from).take(entriesOfAPage))
          if (_insideAt(task, '$under$name') case final each?)
            <String, Object?>{
              'name': each.named ? name : name.replaceAll(RegExp('[\x00-\x1f]'), String.fromCharCode(0xfffd)),
              if (each.named) 'path': '$under$name',
              'folder': each.kind == 'FOLDER',
              'link': false,
              'readable': each.readable,
              if (each.whole case final whole?) 'bytes': whole.length,
            },
      ],
      if (from + entriesOfAPage < names.length) 'next': from + entriesOfAPage,
    });
  }

  /// One part of a file of a task, running or stopped. The first is given after the person's yes alone and makes the
  /// copy every other part is of; one asked for at the end lets it go.
  TakeOutAnswer _takeOut(TakeOutRequest asked) {
    final task = _named(asked.task) ?? (throw MockRefusal('NoSuchTask', <String, dynamic>{'task': asked.task}));
    final path = _absolute(asked.path);
    if (asked.accepted != true) throw MockRefusal('ReminderNotAccepted', <String, dynamic>{'path': path});
    final copy = asked.copy ?? _copyOf(task, path);
    final kept = copies[copy];
    // A copy is of one task, that very run of it, and one path.
    if (kept == null || !identical(kept.of, task) || kept.path != path) {
      throw MockRefusal('CopyGone', <String, dynamic>{'copy': copy});
    }
    final offset = asked.offset;
    final whole = kept.whole;
    if (offset < 0 || offset > whole.length) {
      throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'offset'});
    }
    if (asked.copy != null && offset == whole.length) copies.remove(copy);
    final end = offset + takeOutPart;
    return TakeOutAnswer(
      copy: copy,
      name: path.split('/').last,
      bytes: whole.length,
      sha256: crypto.sha256.convert(whole).toString(),
      offset: offset,
      part: base64.encode(Uint8List.sublistView(whole, offset, end > whole.length ? whole.length : end)),
    );
  }

  String _copyOf(MockTask task, String path) {
    final there =
        _insideAt(task, path) ?? (throw MockRefusal('NoSuchPath', <String, dynamic>{'task': task.name, 'path': path}));
    final whole = there.whole;
    if (whole == null) throw MockRefusal('NotAPlainFile', <String, dynamic>{'path': path, 'kind': there.kind});
    if (whole.length > takeOutLimit) {
      throw MockRefusal('FileTooLarge', <String, dynamic>{'bytes': whole.length, 'limit': takeOutLimit});
    }
    final copy = 'copy-${++_copiesMade}';
    copies[copy] = (of: task, path: path, whole: Uint8List.fromList(whole));
    return copy;
  }

  /// Takes a handed-in file out of a running task again.
  TakeBackAnswer _takeBack(TakeBackRequest asked) {
    final TakeBackRequest(task: name, name: file) = asked;
    final task = _runningOrRefused(name);
    final taken = task.files.where((each) => each.name == file).firstOrNull;
    if (taken == null) {
      throw MockRefusal('NoSuchFile', <String, dynamic>{'task': name, 'name': file});
    }
    task.files = task.files.where((each) => each.name != file).toList();
    _changes.add(_snapshot);
    (_handInRecord[name] ??= []).add(HandIn(event: 'taken back', file: taken));
    return TakeBackAnswer(file: taken);
  }

  /// The record under a task's name, also after the task is gone.
  HandInsAnswer _handIns(HandInsRequest asked) => HandInsAnswer(record: _handInRecord[asked.task] ?? const []);

  /// Brings a task up to its source, as Porelo does: an offline task has no gate to bring up, and
  /// the stand-in's gate never moves, so any other task, an online one included, is up to date.
  RefreshTaskAnswer _refreshTask(RefreshTaskRequest asked) {
    final task = _named(asked.task);
    if (task == null) {
      throw MockRefusal('NoSuchTask', <String, dynamic>{'task': asked.task});
    }
    return RefreshTaskAnswer(
      outcome: task.securityClass == 'offline' ? 'NOT_GATED' : 'UNCHANGED',
      moved: const {},
      detail: '',
      told: false,
    );
  }

  MockTask _runningOrRefused(String name) {
    final task = _named(name);
    if (task == null) {
      throw MockRefusal('NoSuchTask', <String, dynamic>{'task': name});
    }
    if (!task.running) {
      throw MockRefusal('NotRunning', <String, dynamic>{'task': name});
    }
    return task;
  }

  /// Stops a task and keeps it: its container is its workspace.
  StopAnswer _stop(StopRequest asked) {
    final task = _named(asked.task);
    final running = task != null && task.running;
    if (running) {
      task.stop();
      _changes.add(_snapshot);
    }
    return StopAnswer(
      outcome: situation == 'newer-outcome'
          ? 'QUARANTINED'
          : running
          ? 'STOPPED'
          : 'NOTHING_TO_STOP',
      helpers: running ? 2 : 0,
      surviving: const [],
      detail: '',
    );
  }

  /// Removes a task, or refuses rather than destroys.
  RemoveAnswer _remove(RemoveRequest asked) {
    final name = asked.task;
    final rescue = asked.rescue == true;
    final running = _named(name)?.running ?? false;
    final held = switch (situation) {
      'holds-work' => 'HOLDS_WORK',
      'nothing-knows' => 'NOTHING_KNOWS',
      _ => null,
    };
    // The daemon's order: held work first, while the container is up to rescue from; rescue needs
    // it up; and "still running" only for a task that holds nothing.
    final refusal = asked.force == true
        ? null
        : rescue
        ? (running ? null : 'RESCUE_NEEDS_IT_RUNNING')
        : held ?? (running ? 'STILL_RUNNING' : null);
    if (refusal != null) {
      return RemoveAnswer(
        outcome: refusal,
        work: refusal == 'HOLDS_WORK' ? '2 commits on refs/heads/fix-rounding' : '',
        rescuedRef: '',
        removed: false,
        detail: '',
        discarded: 0,
      );
    }
    tasks = tasks.where((task) => task.name != name).toList();
    // Its reports go with it: a later task under its name starts at none.
    _reported.remove(name);
    _changes.add(_snapshot);
    return RemoveAnswer(
      outcome: situation == 'newer-outcome' ? 'QUARANTINED' : 'REMOVED',
      work: '',
      rescuedRef: rescue ? 'refs/porelo/rescued/$name' : '',
      removed: true,
      detail: '',
      // Counted only when it was removed, and nothing else ever records that any of it existed.
      discarded: 3 * 1024 * 1024,
    );
  }

  /// Starts a listed task again: refused while it runs or while the vault is locked.
  StartAnswer _startAgain(MockTask task) {
    if (task.running) return const StartAnswer(action: 'RUNNING');
    if (situation == 'vault-locked') return const StartAnswer(action: 'NEEDS_VAULT');
    task
      ..running = true
      ..state = 'Up 1 second'
      ..activity = 'WORKING'
      ..helpers = 1;
    _changes.add(_snapshot);
    return StartAnswer(
      action: 'RESUME',
      container: task.name,
      exitCode: 0,
      helpersStarted: 1,
      // Fewer started than recorded on purpose: a partial start is worth seeing said out loud.
      helpersRecorded: 2,
      problems: const ['gate helper did not come back'],
      imageDrift: 'the image was rebuilt 20 minutes ago',
    );
  }

  /// Builds a project's image without starting anything.
  ///
  /// **Streamed, because a build takes minutes** and showing nothing for that long is
  /// indistinguishable from having hung. The depth decides how much of it runs — which is the
  /// whole reason three depths exist rather than one button.
  Stream<PrepareAnswer> _prepare(PrepareRequest asked) async* {
    final depth = asked.rebuild ?? 'CACHED';
    final steps = <String>[
      'STEP 1/6: FROM ubuntu:24.04',
      if (depth == 'EVERYTHING') '  --> downloading the base layers again',
      'STEP 2/6: RUN apt-get update',
      if (depth == 'EVERYTHING') '  --> installing packages' else '  --> using cache',
      'STEP 4/6: ARG PORELO_AGENT_LAYER',
      if (depth == 'CACHED') '  --> using cache' else '  --> the agent layer is invalidated from here down',
      'STEP 5/6: RUN install-agent',
      'STEP 6/6: COPY project snippet',
    ];
    for (final line in steps) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      yield PrepareAnswer(line: line);
    }
    await Future<void>.delayed(const Duration(milliseconds: 350));
    yield PrepareAnswer(
      outcome: 'PREPARED',
      image: 'porelo/${asked.project}:latest',
      // Read back rather than echoed blindly: a depth this daemon did not recognize has to be
      // visible instead of silently defaulted.
      rebuild: depth,
      output: const [],
      detail: '',
    );
  }

  /// Brings a container up, and — when a prompt is given — runs the agent in it.
  ///
  /// The two are different lengths of call, which is the whole point of the change that added
  /// `prompt`: without one this ends when the container is up, with one it lasts as long as the
  /// run and the agent's own output arrives as it is produced.
  /// The task that reviews each pull request, by its address, with the class it keeps: guarded, online or, where it
  /// cannot be read, empty.
  final Map<String, ({String task, String securityClass})> reviewers = {};

  /// Whether a key here certifies an online task.
  bool certifies = true;

  static const _addKey = ['ssh-add', '/home/person/.ssh/id_ed25519'];
  static final _noKey = 'your SSH agent holds no Ed25519 key; run ${_addKey.join(' ')} and start again';

  /// Refused before anything is made, as the daemon does: first for the class a task keeps, then for a missing key.
  Stream<StartReviewAnswer> _startReview(StartReviewRequest asked) async* {
    final securityClass = asked.online == true ? 'online' : 'guarded';
    final there = reviewers[asked.url];
    if (there != null && there.securityClass != securityClass) {
      throw MockRefusal('ReviewKeepsClass', <String, dynamic>{
        'task': there.task,
        'securityClass': there.securityClass,
        'detail': '${there.task} reviews it, and a task keeps its class',
      });
    }
    final task = there?.task ?? 'review-${asked.url.split('/').last}';
    if (asked.online == true && !certifies) {
      yield StartReviewAnswer(
        task: task,
        start: StartAnswer(
          container: '',
          exitCode: 65,
          reason: 'certification_refused',
          action: 'CREATE',
          output: [_noKey],
        ),
      );
      return;
    }
    reviewers[asked.url] = (task: task, securityClass: securityClass);
    yield StartReviewAnswer(
      task: task,
      start: const StartAnswer(line: 'Fetching the pull request'),
    );
    yield StartReviewAnswer(
      task: task,
      start: StartAnswer(container: 'porelo-default-$task', exitCode: 0),
    );
  }

  // As Porelo does: a start that goes ahead records the notice the person read, by its id alone.
  void _noticeRead(StartRequest asked) {
    if (asked.runtimeNoticeShown == runtimeNotice?.id) runtimeNotice = null;
  }

  Stream<StartAnswer> _launch(StartRequest asked) async* {
    final saysSteps = asked.steps == true;
    if (situation == 'start-waits') {
      final waiting = Completer<void>();
      _waitingStart = waiting;
      if (saysSteps) {
        for (final (name, text) in <(String, String)>[
          ('SOURCE', 'Reading the source'),
          ('CHECKS', 'Checking the repository'),
          ('CREDENTIALS', 'Reading credentials'),
        ]) {
          yield _startStep(name, 'DONE', text);
        }
        yield _startStep('CONVERSATION', 'WAITING', 'Preparing the conversation', waitingOn: "the room's homeserver");
      } else {
        yield const StartAnswer(line: 'Preparing the conversation');
      }
      await waiting.future;
      const cause = 'Error: I/O error: Resource temporarily unavailable (os error 11)';
      if (saysSteps) {
        yield _startStep('CONVERSATION', 'FAILED', 'Preparing the conversation', cause: cause);
      } else {
        yield const StartAnswer(line: cause);
      }
      if (identical(_waitingStart, waiting)) _waitingStart = null;
      yield const StartAnswer(exitCode: 69);
      return;
    }
    // A listed task is started again rather than built beside itself: same project, same name.
    final existing = tasks.where((task) => task.task == asked.task && task.project == asked.project).firstOrNull;
    if (existing != null) {
      // As Porelo does: a task keeps the folder it was made with, and none is named for it again.
      if (asked.hostDirectory != null) {
        throw const MockRefusal('InvalidParameter', <String, dynamic>{'parameter': 'hostDirectory'});
      }
      if (existing.hostDirectory?.path case final given? when given.isNotEmpty) _canGive(given);
      _noticeRead(asked);
      yield _startAgain(existing);
      return;
    }
    if (asked.hostDirectory case final given?) {
      if (asked.hostDirectoryAccepted != true) throw _notGiven(given, 'NOT_ACCEPTED');
      _canGive(given);
    }
    // As Porelo does: an upstream it cannot read, with no mirror to start from, refuses before anything.
    if (situation == 'upstream-unreadable') {
      throw MockRefusal('UpstreamUnreadable', <String, dynamic>{
        'cause': 'KEY_REFUSED',
        'detail': _refusedKey,
        'fix': _keyFix,
      });
    }
    // As Porelo does: a task whose earlier work still waits at the gate is not started beside it.
    final waits = _waiting[asked.task];
    if (waits != null) {
      throw MockRefusal('EarlierWorkWaits', <String, dynamic>{
        'task': asked.task,
        'commit': waits.commit,
        'subject': waits.subject,
      });
    }
    const steps = <String>[
      'Resolving project.yml',
      'Reading the agent manifest',
      'Building the image (this is the slow bit)',
      '  layer 1/3',
      '  layer 2/3',
      '  layer 3/3',
      'Preparing the workspace',
      'Starting the gate',
    ];
    _noticeRead(asked);
    final failing = situation == 'failing-start';
    final prompt = asked.prompt ?? '';
    // The backend's own rule, not this one's: a prompt means UNATTENDED unless something else was
    // asked for, and nothing without a prompt is unattended.
    final mode = asked.mode ?? (prompt.isEmpty ? 'SHELL' : 'UNATTENDED');

    for (final step in steps) {
      if (pace > Duration.zero) await Future<void>.delayed(pace);
      yield StartAnswer(line: step);
    }
    if (saysSteps) {
      yield _startStep(
        'IMAGE',
        failing ? 'FAILED' : 'DONE',
        'Building the image',
        cause: failing ? 'could not reach the registry' : '',
      );
    }
    if (failing) {
      yield const StartAnswer(line: 'could not reach the registry');
    }
    if (failing || prompt.isEmpty) {
      yield StartAnswer(container: 'porelo-checkout-shell', exitCode: failing ? 1 : 0);
      return;
    }

    // No agent installed is a refusal, not a failed run: nothing ran and there is no log.
    if (situation == 'no-agent') {
      if (saysSteps) {
        yield _startStep('AGENT', 'FAILED', 'Starting the agent', cause: 'No agent is installed.');
      }
      yield const StartAnswer(container: '', exitCode: 69);
      return;
    }

    // Raw log, the same text `Tail` serves for `task.log`. The agent's own formatting is made in
    // the CLI process and never reaches a socket.
    for (final line in <String>[
      'agent: $prompt',
      'agent: reading lib/money.dart',
      'agent: editing lib/money.dart',
      'agent: running the tests',
    ]) {
      if (pace > Duration.zero) await Future<void>.delayed(pace);
      yield StartAnswer(line: line);
    }

    final project = (asked.project ?? '').contains('billing') ? 'billing' : 'checkout';
    // A name given to Start in a shape porelod gives this project's containers, new or from before, is that container's,
    // as porelod takes it; any other is a task's own name, even one that begins `porelo-`, and gets the container name
    // porelod gives a new task.
    final given = asked.task ?? 'run';
    final container = MockTask._taskIn(given, project) != given ? given : MockTask._newPrefix(project) + given;
    if (situation == 'out-of-time') {
      // Killed by its own limit. The log is kept, which is why the lines above still stand.
      yield StartAnswer(container: container, exitCode: 124);
      return;
    }

    // The run is listed afterwards, carrying what it was asked to do — which is what continuing
    // it with a new prompt reads back.
    final task = MockTask(
      container,
      project,
      running: false,
      helpers: 0,
      activity: 'DEAD',
      mode: mode,
      agent: asked.agent ?? 'an-agent',
      prompt: prompt,
    );
    _recordParts(asked, given, task);
    tasks.add(task);
    _changes.add(_snapshot);
    yield StartAnswer(container: container, exitCode: 0);
  }

  /// The parts of a start as Porelo records them on the task's row, each written out: the kind of workspace, and
  /// the defaults of what the start left out.
  static void _recordParts(StartRequest asked, String name, MockTask task) {
    final place = asked.place;
    final push = place?.gatePush;
    final foreign = (push != null && push.name != name) || place?.pullRequest != null;
    final workspace = asked.noGate == true
        ? 'none'
        : asked.allRepositories == true
        ? 'allRepositories'
        : asked.readOnly == true
        ? 'readOnly'
        : foreign
        ? 'foreign'
        : 'own';
    final gated = workspace == 'own' || workspace == 'foreign';
    task
      ..hostDirectory = MountedDirectory(path: asked.hostDirectory ?? '')
      ..workspace = workspace
      // As Porelo does: only own work has a default set; any other kind without rights named holds none.
      ..rights = asked.rights ?? (workspace == 'own' ? const ['push', 'reply'] : const [])
      ..readLanded = asked.readLanded ?? const []
      ..projectServices = asked.projectServices ?? workspace != 'foreign'
      ..place = gated && place != null
          ? place
          : workspace == 'own'
          ? Place(gatePush: GatePush(name: name))
          : null;
  }

  static StartAnswer _startStep(String step, String state, String text, {String waitingOn = '', String cause = ''}) =>
      StartAnswer(
        step: StartStep(step: step, state: state, text: text, waitingOn: waitingOn, cause: cause),
      );

  static const _changeDiff = '''
diff --git a/lib/money.dart b/lib/money.dart
index 1a2b3c4..5d6e7f8 100644
--- a/lib/money.dart
+++ b/lib/money.dart
@@ -12,7 +12,7 @@ class Money {
   final double value;
 
   int get pennies {
-    return (value * 100).ceil();
+    return (value * 100).round();
   }
 }
diff --git a/test/money_test.dart b/test/money_test.dart
--- a/test/money_test.dart
+++ b/test/money_test.dart
@@ -4,3 +4,7 @@ void main() {
     expect(Money(1.005).pennies, 101);
   });
+
+  test('rounds down below the half', () {
+    expect(Money(1.004).pennies, 100);
+  });
 }
''';

  static const _deletionDiff = '''
diff --git a/lib/retry.dart b/lib/retry.dart
deleted file mode 100644
--- a/lib/retry.dart
+++ /dev/null
@@ -1,5 +0,0 @@
-Future<void> retry(Future<void> Function() what) async {
-  for (var attempt = 0; attempt < 3; attempt++) {
-    try { await what(); return; } on Exception { /* again */ }
-  }
-}
''';

  /// The chat of the plan one piece of its work belongs to.
  static const _planChat = 'plan-0b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d';

  static List<MockTask> _aMachineWithWorkOnIt() => [
    // One of each: telling the states apart is the point, and a machine with only
    // working tasks on it proves nothing.
    MockTask(
      'porelo-checkout-shell',
      'checkout',
      activity: 'WAITING',
      waitingFor: 'api.example.test:443',
      minutesAgo: 6,
    ),
    // Its own ref is waiting at the gate, which is what `waiting` says and what nothing
    // could be joined to work out.
    MockTask('porelo-checkout-migrate', 'checkout', running: false, helpers: 0, waiting: 1),
    MockTask(
      'porelo-billing-shell',
      'billing',
      securityClass: 'offline',
      helpers: 1,
      activity: 'IDLE',
      mode: 'SHELL',
      minutesAgo: 47,
    ),
    // A container up with no helpers has lost its gate or its clearance watcher, which the
    // detail calls out. Worth having on screen while the frame is being looked at.
    // A terminal is attached to this one, so nothing on this side can see what it is doing.
    // Started with enforcement off: nothing will ever be asked about what it reaches, which
    // is a choice somebody made and the interface has to show.
    MockTask('porelo-billing-audit', 'billing', helpers: 0, activity: 'UNKNOWN', mode: 'AGENT', clearance: 'off'),
    // Attached agents that declare their rest: the machine reads it from their screens, so neither is a guess.
    MockTask('porelo-billing-pairing', 'billing', activity: 'AT_REST', mode: 'AGENT', minutesAgo: 12),
    MockTask('porelo-checkout-pairing', 'checkout', activity: 'WORKING', mode: 'AGENT', minutesAgo: 3)
      ..conversation = _planChat,
    // A failed run is no longer swept away: a non-zero exit stops the container and leaves it
    // in place, workspace and logs intact, because the run worth looking at is the one that
    // went wrong. So a list has more exited tasks on it than it used to.
    MockTask('porelo-checkout-tests', 'checkout', running: false, helpers: 0),
    // Running, in a project whose file nothing can find any more. Widening its run works and
    // writing to its project does not, which is the one outcome most likely to be read as a
    // failure when it is not.
    MockTask('porelo-moved-work', 'moved-away'),
  ];
}

/// One thing in a task's container.
class MockInside {
  /// A plain file with these bytes; one not [named] has a name that is no valid text.
  const MockInside.file(List<int> this.whole, {this.named = true}) : kind = 'FILE', readable = true;

  /// A folder, listed where it is [readable].
  const MockInside.folder({this.readable = true}) : kind = 'FOLDER', whole = null, named = true;

  /// A pipe, a device or a link that leads nowhere, by its [kind].
  const MockInside.special(this.kind) : whole = null, readable = false, named = true;

  /// What it is.
  final String kind;

  /// The bytes of a file; null for anything else.
  final List<int>? whole;

  /// Whether it can be read.
  final bool readable;

  /// Whether its name is valid text, so that it is said with its path.
  final bool named;
}

/// One task of a [MockMachine], as the machine keeps it between answers.
class MockTask {
  /// Constructor taking its container's name and its project, and whatever is not a guarded run at work.
  MockTask(
    this.name,
    this.project, {
    this.running = true,
    this.helpers = 2,
    this.securityClass = 'guarded',
    String activity = 'WORKING',
    this.waitingFor = '',
    this.mode = 'UNATTENDED',
    this.agent = 'an-agent',
    int minutesAgo = 4,
    this.clearance = 'prompt',
    String? prompt,
    this.waiting = 0,
  }) : activity = running ? activity : 'DEAD',
       state = running ? 'Up $minutesAgo minutes' : 'Exited (1) 12 minutes ago',
       since = DateTime.now().toUtc().subtract(Duration(minutes: minutesAgo)).toIso8601String(),
       prompt = prompt ?? (mode == 'UNATTENDED' ? 'Fix the rounding in Money.pennies and add a test for it' : '');

  /// Its container's name.
  final String name;

  /// The project it belongs to.
  final String project;

  /// Its project's security class.
  final String securityClass;

  /// How its agent runs.
  final String mode;

  /// Its agent.
  final String agent;

  /// What it was asked to do.
  final String prompt;

  /// When it was started.
  final String since;

  /// The connection it waits on, or empty.
  final String waitingFor;

  /// How many of its pushes wait at the gate.
  final int waiting;

  /// Whether its container is up.
  bool running;

  /// How many helpers are up beside it.
  int helpers;

  /// Its container's state, in the runtime's words.
  String state;

  /// What it does now.
  String activity;

  /// What happens to a connection its ruleset blocks.
  String clearance;

  /// The runtime its container runs under; null where none was recorded.
  String? runtime = 'standard';

  /// The protections it lacks.
  List<String>? lacks = const [];

  /// Whether it counts as weaker: every runtime but Porelo's own two, and one that was never recorded. porelod's rule,
  /// played here; a client never derives this.
  bool get weaker => !const {'standard', 'gvisor'}.contains(runtime);

  /// What a person calls it, or empty.
  String label = '';

  /// How many reports it made.
  int reports = 0;

  /// The conversation it belongs to, where it belongs to one.
  String? conversation;

  /// What became of it at a restart, where one interrupted it.
  String? afterRestart;

  /// Why it was not started again after a restart.
  String? afterRestartWhy;

  /// The files handed to it.
  List<HandedFile> files = const [];

  /// What lies in its container, by its path.
  final Map<String, MockInside> inside = {};

  /// The folder of the machine it was given: an empty path for none, null where its record cannot be read.
  MountedDirectory? hostDirectory = const MountedDirectory(path: '');

  /// The kind of workspace it has.
  String workspace = 'own';

  /// What it may do beyond its workspace.
  List<String> rights = const ['push', 'reply'];

  /// The tasks whose landed work it may read.
  List<String> readLanded = const [];

  /// Whether it has its project's services.
  bool projectServices = true;

  /// Where its work goes, where its start recorded it.
  Place? place;

  /// Its name without its container's prefix. porelod's naming rule, played here; a client never derives this.
  String get task => _taskIn(name, project);

  /// Takes its container down: stopped, not removed. The state directory, the workspace and the logs are all
  /// still there, which is what makes Start bring it back.
  void stop() {
    running = false;
    state = 'Exited (143) 0 seconds ago';
    activity = 'DEAD';
    helpers = 0;
  }

  /// Its row as the machine lists it. What this machine never records is empty.
  Task listed({required String startAction, required int handInLimit, required int takeOutLimit}) => Task(
    name: name,
    project: project,
    repository: '',
    commit: '',
    securityClass: securityClass,
    runtime: runtime,
    lacks: runtime == null ? null : lacks,
    weaker: weaker,
    state: state,
    running: running,
    helpers: helpers,
    agent: agent,
    provider: '',
    model: '',
    modelLabel: '',
    modelFrom: '',
    conversation: conversation,
    mode: mode,
    noAgent: false,
    prompt: prompt,
    // The ref carries the *task* name, not the container's.
    branch: 'refs/porelo/incoming/$task',
    forgeBranch: 'porelo/$task',
    minutes: 0,
    landed: const [],
    certified: false,
    certifiedUntil: '',
    certificateMeantToEnd: false,
    since: since,
    activity: activity,
    lastWrote: '',
    inboxWaiting: 0,
    reports: reports,
    workspace: workspace,
    waitingFor: waitingFor,
    clearance: clearance,
    label: label,
    callerKey: '',
    afterRestart: afterRestart,
    afterRestartWhy: afterRestartWhy,
    waiting: waiting,
    task: task,
    short: '',
    named: '',
    display: '',
    startAction: startAction,
    startDetail: '',
    phase: '',
    screen: '',
    screenWaitingFor: '',
    screenUnproven: false,
    lastMessage: '',
    asked: '',
    askedFrom: '',
    session: '',
    sessionContinued: false,
    credentials: const {},
    grants: const {},
    parameters: const {},
    run: '$name-run-1',
    handInLimit: handInLimit,
    takeOutLimit: takeOutLimit,
    hostDirectory: hostDirectory,
    files: files,
    // No forge follows this machine's work, which is a state, not an older machine.
    builds: const [],
    buildReader: '',
    buildProblem: '',
    rights: rights,
    toolGrants: const [],
    readLanded: readLanded,
    projectServices: projectServices,
    place: place,
    sources: const [],
  );

  /// The prefix porelod gives a new task's container in [project]: `porelo_` in project `porelo`, `porelo-<project>_` in
  /// any other.
  static String _newPrefix(String project) => project == 'porelo' ? 'porelo_' : 'porelo-${project}_';

  /// The task in [name], a container of [project], as porelod reads it: what follows the prefix it gives a new task,
  /// else the one it gave before, `porelo-` in project `porelo` and `porelo-<project>-` in any other.
  static String _taskIn(String name, String project) {
    for (final prefix in <String>[_newPrefix(project), project == 'porelo' ? 'porelo-' : 'porelo-$project-']) {
      if (name.startsWith(prefix) && name.length > prefix.length) return name.substring(prefix.length);
    }
    return name;
  }
}

/// One stored log or recording, whose byte positions are never reused under another name.
class _MockOutput {
  _MockOutput(this.of, List<String> lines) : lines = List<String>.of(lines) {
    for (final line in lines) {
      starts.add(end);
      end += utf8.encode(line).length + 1;
    }
  }

  final String of;
  final List<String> lines;
  final List<int> starts = <int>[];
  int end = 0;
}
