import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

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
    tasks = const {'empty', 'host'}.contains(situation) ? <Map<String, dynamic>>[] : _aMachineWithWorkOnIt();
    if (situation == 'host') _waiting.clear();
    if (situation == 'pull-request') {
      // Its agent said its work is done, and it rests with its container up.
      tasks.add(<String, dynamic>{
        ..._task('porelo-checkout-done', 'checkout', activity: 'DONE', mode: 'SHELL', minutesAgo: 30),
        'state': 'done',
      });
    }
    daemon.version = '0.1.0+mock';
    daemon.description =
        '''
interface ${daemon.interfaceName}
type StartStep (step: string, state: string, text: string, waitingOn: string, cause: string)
type Right (push, reply, openThreads, resolveThreads, start, stop, done, report, reject)
type GatePush (repository: ?string, name: string)
type Place (gatePush: ?GatePush, pullRequest: ?string, ownPullRequest: ?bool)
method Start(
  task: ?string, project: ?string, agent: ?string, steps: ?bool, place: ?Place, rights: ?[]Right,
  readLanded: ?[]string, projectServices: ?bool
) -> (
  line: ?string, step: ?StartStep, steps: ?[]StartStep, container: ?string, exitCode: ?int
)
''';
    daemon.method('List', (_) => _snapshot);
    daemon.method('LiftStartsHold', _liftStartsHold);
    daemon.method(
      'Agents',
      (_) => <String, dynamic>{
        'agents': situation == 'no-agent'
            ? <Map<String, dynamic>>[]
            : <Map<String, dynamic>>[
                <String, dynamic>{
                  'name': 'an-agent',
                  'label': 'An Agent',
                  'binary': '/usr/bin/an-agent',
                  'version': '2.4.0',
                  'from': '/usr/share/porelo/agents/an-agent.yml',
                  'found': 'SIGNED_IN',
                  'foundProvider': 'a-provider',
                  'foundPaths': <String>['/home/person/.an-agent/credentials'],
                  'allowedDomains': <String>['api.anthropic.com'],
                  'refusedDomains': <String>['telemetry.example.test'],
                  // What its commits are attributed to, which is what tells somebody looking at
                  // one whether an agent or a person wrote it.
                  'commitsAs': <String, dynamic>{'name': 'An Agent', 'email': 'an-agent@porelo.invalid'},
                  'artifacts': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'url': 'https://example.test/an-agent-2.4.0.tar.gz',
                      'sha256': '3b1f8e2a9c4d5067a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718',
                      'target': '/opt/an-agent',
                      'unverified': false,
                      'reason': '',
                    },
                  ],
                },
                <String, dynamic>{
                  'name': 'other-agent',
                  'label': 'Another Agent',
                  'binary': '/usr/bin/other-agent',
                  'version': '',
                  'from': '/etc/porelo/agents/other-agent.yml',
                  'allowedDomains': <String>['api.example.test'],
                  'refusedDomains': <String>[],
                  // Installed by a Porelo older than the field: absent, which is a state to
                  // render rather than a blank to fill in.
                  // Knowingly unverified, with the reason that makes it a decision rather than
                  // an oversight. The daemon refuses to build one with neither.
                  'artifacts': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'url': 'https://example.test/other-agent-latest.tar.gz',
                      'sha256': '',
                      'target': '/opt/other-agent',
                      'unverified': true,
                      'reason': 'upstream publishes no digest for the rolling build',
                    },
                  ],
                },
              ],
        // One that could not be read. Shown rather than dropped: missing from a list looks
        // exactly like never installed, and only one of those is worth fixing.
        'failures': <String, dynamic>{'broken-agent': 'its manifest could not be parsed'},
        // Installed and never started, because a copy in a more specific directory wins. Nothing
        // else in the product surfaces this, and a packaged agent hidden by a hand-placed copy
        // was found on a real machine the day the field landed.
        'shadowed': <Map<String, dynamic>>[
          <String, dynamic>{
            'path': '/usr/libexec/porelo/agents/an-agent',
            'usedInstead': '/home/somebody/.local/share/porelo/agents/an-agent',
          },
        ],
      },
    );
    // pushes, not stream: Watch never ends, and a held-back stream would deliver every change one
    // change late.
    daemon.pushes('Watch', (_) async* {
      yield _snapshot;
      yield* _changes.stream;
    });
    daemon.stream('Start', _launch, isFinal: (reply) => reply.containsKey('exitCode') || reply.containsKey('action'));
    daemon.method('Stop', _stop);
    // The demo's finite output ends on its last chunk, without repeating that chunk as a final reply.
    daemon.stream('Tail', _tail);
    daemon.method('Logs', _logs);
    daemon.method('LogBefore', _logBefore);
    daemon.method('Screen', _screen);
    daemon.method('ScreenBefore', _screenBefore);
    daemon.method('Projects', _projects);
    daemon.method('Sets', _sets);
    daemon.method('Egress', _egress);
    daemon.method('SetEgress', _setEgress);
    daemon.method('WidenTask', _widenTask);
    daemon.method('Pending', _pending);
    daemon.method('Review', _review);
    daemon.method('ReviewPage', _reviewPage);
    daemon.method('ReviewSummary', _reviewSummary);
    daemon.method('Approve', _approve);
    daemon.method('Reject', _reject);
    daemon.method('Landed', _landed);
    daemon.method('ReviewOpen', _reviewOpen);
    // Prompts streams and only streams: answering it once would look like it worked and then
    // deliver nothing ever again.
    daemon.pushes('Prompts', (_) async* {
      // Anything raised before anybody was watching is handed over first. A real daemon has the
      // task blocked and waiting either way; without this a test would have to win a race that
      // says nothing about the interface.
      for (final asked in _raisedBeforeAnybodyWatched) {
        yield asked;
      }
      _raisedBeforeAnybodyWatched.clear();
      _watched = true;
      yield* _asking.stream;
    });
    daemon.method('Decide', _decide);
    daemon.method('PullRequests', _pullRequests);
    // pushes, not stream: a watch of a forge does not end, and a held-back stream would say a merge one change late.
    daemon.pushes('WatchPullRequests', (parameters) async* {
      yield _pullRequests(parameters);
      yield* _pullRequestChanges.stream
          .where((change) => change.$1 == parameters['project'])
          .map((change) => change.$2);
    });
    daemon.method('Remove', _remove);
    daemon.method('Reports', _reports);
    // pushes, not stream: Shown follows a task's drafts until its reader leaves, also after the task is removed.
    daemon.pushes('Shown', _shownWatch);
    daemon.method('ShownContent', _shownContent);
    daemon.method('Panic', _panic);
    daemon.method('RemoveProject', _deleteProject);
    daemon.method('RefreshTask', _refreshTask);
    daemon.method('Doctor', _doctor);
    daemon.method('Providers', _providers);
    daemon.method('ImportCredential', _importCredential);
    daemon.method(
      'CredentialReceiver',
      (_) => <String, dynamic>{'outcome': 'READY', 'key': 'bW9jay1rZXk=', 'until': '2099-01-01T00:00:00Z'},
    );
    daemon.method('SealCredential', _sealCredential);
    daemon.method(
      'ImportableCredentials',
      (_) => <String, dynamic>{
        'rows': <Map<String, dynamic>>[
          <String, dynamic>{'agent': 'an-agent', 'provider': 'a-provider', 'kind': 'api-key'},
        ],
      },
    );
    // A stand-in has nothing to open: what arrives is taken as stored.
    daemon.method('ReceiveCredential', (_) => <String, dynamic>{'outcome': 'STORED', 'detail': ''});
    // Which node this is. Random per mock instance, so two mocks are two nodes and one mock
    // reached twice is one — which is the thing a client has to be able to tell.
    daemon.method('Node', (_) => <String, dynamic>{'id': _nodeId, 'matrixPort': 8008});
    daemon.rooms['checkout/$_planChat'] = MockRoom('#porelo-checkout-$_planChat:localhost');
    daemon.method('Backups', _backups);
    daemon.method('WorkHeld', _workHeld);
    daemon.method('ImageSettings', _imageSettings);
    daemon.method('Folder', _folder);
    daemon.method('Checkout', _checkout);
    daemon.method('FirstStart', _firstStart);
    daemon.method('ConfirmFirstStart', _confirmFirstStart);
    daemon.method('DeleteBackup', _deleteBackup);
    daemon.method('RestoreBackup', _restoreBackup);
    daemon.method('SyncUpstream', _syncUpstream);
    daemon.method('NarrowTask', _narrowTask);
    daemon.method('SetClearance', _setClearance);
    daemon.stream('Prepare', _prepare);
    daemon.stream('PushToCentral', _pushToCentral, isFinal: (reply) => reply.containsKey('pushed'));
    daemon.method('Label', _label);
    daemon.method('HandIn', _handIn);
    daemon.method('TakeBack', _takeBack);
    daemon.method('HandIns', _handIns);
    daemon.method('CanStart', _canStart);
    daemon.method('Credentials', _credentials);
    daemon.method('CredentialDeclare', _credentialDeclare);
    daemon.method('CredentialForget', _credentialForget);
    daemon.method('CredentialCheck', _credentialCheck);
    daemon.method('SshKeys', (_) => <String, dynamic>{'keys': _sshKeys});
    daemon.method('Lock', _lock);
    daemon.method('EnrollDevice', _enrollDevice);
    daemon.method('Keyslots', (_) => <String, dynamic>{'slots': _slotListing});
    daemon.method('RevokeKeyslot', _revokeKeyslot);
    daemon.method('UnlockWithShare', _unlockWithShare);

    switch (situation) {
      case 'no-watch':
        daemon.remove('Watch');
      case 'newer-interface':
        daemon.interfaces = const <String>['org.varlink.service', 'org.fuin.porelo.Tasks1', 'org.fuin.porelo.Tasks2'];
    }
  }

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
    'newer-interface': 'a backend serving Tasks2 beside the Tasks1 this build understands',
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

  /// What is on the machine, as it goes over the wire.
  late List<Map<String, dynamic>> tasks;

  /// The holds on this machine's unattended starts as List and Watch answer them; null answers none, as a machine
  /// that does not know the field does, an empty list answers that no hold stands.
  List<Map<String, dynamic>>? startsHeld;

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
  Map<String, dynamic> holdForEmergency({String by = 'person:socket', String since = '2026-12-10T18:00:00Z'}) {
    final standing = startsHeld?.where((each) => each['kind'] == 'emergency').firstOrNull;
    if (standing != null) return standing;
    final hold = <String, dynamic>{'kind': 'emergency', 'id': 'e-${++_emergencies}', 'since': since, 'by': by};
    startsHeld = <Map<String, dynamic>>[...?startsHeld, hold];
    _changes.add(_snapshot);
    return hold;
  }

  /// Restarts this machine as of [at]: a hold of kind `restart` named [id] stands until it is lifted, and an
  /// unattended running task named in [interrupted] is held, as the machine marks it.
  void restart({required String id, required DateTime at, List<String> interrupted = const []}) {
    restartedAt = at.toUtc().toIso8601String();
    startsHeld = <Map<String, dynamic>>[
      ...?startsHeld?.where((each) => each['kind'] != 'restart'),
      <String, dynamic>{'kind': 'restart', 'id': id, 'since': restartedAt},
    ];
    comeBack = interrupted;
    for (final name in interrupted) {
      markAfterRestart(name, 'HELD', push: false);
    }
    _changes.add(_snapshot);
  }

  /// Sets a hold of any kind, as a newer machine might.
  void hold(String kind, String id, {String since = '2026-01-01T00:00:00Z', String? by}) {
    startsHeld = <Map<String, dynamic>>[
      ...?startsHeld,
      <String, dynamic>{'kind': kind, 'id': id, 'since': since, 'by': ?by},
    ];
    _changes.add(_snapshot);
  }

  /// Marks task [name] as the machine marks one a restart took: [state] is HELD, WAITING, BACK, NOT_BACK or PERSON.
  void markAfterRestart(String name, String state, {String? why, bool push = true}) {
    tasks = <Map<String, dynamic>>[
      for (final task in tasks)
        task['name'] != name ? task : <String, dynamic>{...task, 'afterRestart': state, 'afterRestartWhy': ?why},
    ];
    if (push) _changes.add(_snapshot);
  }

  /// What List and Watch answer beside the tasks.
  Map<String, dynamic> get _snapshot => <String, dynamic>{
    'tasks': _listing,
    'startsHeld': ?startsHeld,
    'restartedAt': ?restartedAt,
  };

  Map<String, dynamic> _liftStartsHold(Map<String, dynamic> parameters) {
    final kind = '${parameters['kind']}';
    final id = '${parameters['id']}';
    lifts.add((kind, id));
    final standing = startsHeld?.where((each) => each['kind'] == kind && each['id'] == id).isNotEmpty ?? false;
    if (!standing) {
      throw MockRefusal('org.fuin.porelo.Tasks1.NotHeld', <String, dynamic>{'kind': kind, 'id': id});
    }
    if (kind != 'restart' && kind != 'emergency') {
      throw MockRefusal('org.fuin.porelo.Tasks1.NotLiftable', <String, dynamic>{'kind': kind});
    }
    startsHeld = <Map<String, dynamic>>[
      for (final each in startsHeld!)
        if (each['kind'] != kind || each['id'] != id) each,
    ];
    // An emergency stop's lift starts nothing the stop stopped.
    final listed = kind == 'restart' ? comeBack : const <String>[];
    if (kind == 'restart') comeBack = const [];
    _changes.add(_snapshot);
    return <String, dynamic>{'listed': listed};
  }

  final _changes = StreamController<Map<String, dynamic>>.broadcast();
  Completer<void>? _waitingStart;

  /// Fails the dependency of the waiting start, driven by a test or the mock keyboard.
  void failWaitingStart() {
    final waiting = _waitingStart;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  /// Whether the pull request of the situation that has one is still open.
  late bool _pullRequestOpen = situation == 'pull-request';

  final _pullRequestChanges = StreamController<(String, Map<String, dynamic>)>.broadcast();

  /// The one pull request on the host's forge, as `PullRequests` names it: a repository the host carries.
  Map<String, dynamic> _pullRequest(String state) => <String, dynamic>{
    'repository': 'checkout',
    'number': 1,
    'title': 'Round pennies the way the ledger does',
    'head': '3f2a9c1e5b7d40a8c6e1f2b3a4d5c6e7f8091a2b',
    'author': 'Agent Pi <agent-pi@example.org>',
    'committer': 'Agent Pi <agent-pi@example.org>',
    'trailers': <String>['Assisted-by: an-agent, a-model'],
    'state': state,
  };

  /// What this machine's host forge has open for [parameters]' project: the one pull request, in its situation.
  Map<String, dynamic> _pullRequests(Map<String, dynamic> parameters) => <String, dynamic>{
    'pullRequests': <Map<String, dynamic>>[
      if (_pullRequestOpen && parameters['project'] == 'checkout') _pullRequest('open'),
    ],
    'ended': const <Map<String, dynamic>>[],
  };

  /// Merges the open pull request, and tells every open `WatchPullRequests` it ended.
  void mergePullRequest() {
    if (!_pullRequestOpen) return;
    _pullRequestOpen = false;
    _pullRequestChanges.add((
      'checkout',
      <String, dynamic>{
        'pullRequests': const <Map<String, dynamic>>[],
        'ended': <Map<String, dynamic>>[_pullRequest('merged')],
      },
    ));
  }

  /// How many commits the host's main of payments-api is ahead of central, in the situation that has one.
  int _centralAhead = 2;
  DateTime _centralMeasured = DateTime.now().subtract(const Duration(minutes: 5));

  /// Whether the central forge refuses the token of the next push to it.
  bool centralRefusesToken = false;

  /// Brings the host's main to central, stage by stage, as `PushToCentral` streams it; refuses the token where
  /// [centralRefusesToken] says so, before anything is pushed.
  Stream<Map<String, dynamic>> _pushToCentral(Map<String, dynamic> parameters) async* {
    final named = switch (parameters['repositories']) {
      final List<dynamic> names when names.isNotEmpty => names.whereType<String>().toList(),
      _ => <String>['payments-api'],
    };
    if (parameters['project'] != 'checkout' || named.any((name) => name != 'payments-api')) {
      throw MockRefusal('org.fuin.porelo.Tasks1.HostPushRefused', <String, dynamic>{
        'reason': 'selection',
        'code': 64,
        'repository': '',
        'pushed': <String>[],
        'upToDate': <String>[],
      });
    }
    if (centralRefusesToken) {
      throw MockRefusal('org.fuin.porelo.Tasks1.CentralTokenRefused', <String, dynamic>{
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
      throw MockRefusal('org.fuin.porelo.Tasks1.NothingToPush', <String, dynamic>{
        'pushed': <String>[],
        'upToDate': <String>['payments-api'],
      });
    }
    for (final stage in const ['reading', 'pushing', 'pushed']) {
      await Future<void>.delayed(pace);
      yield <String, dynamic>{'repository': 'payments-api', 'stage': stage};
    }
    _centralAhead = 0;
    _centralMeasured = DateTime.now();
    yield <String, dynamic>{
      'pushed': <String>['payments-api'],
      'upToDate': <String>[],
    };
  }

  /// Adds a task and tells every open `Watch` about it.
  void addTask(String name, String project) {
    tasks = <Map<String, dynamic>>[...tasks, _task(name, project)];
    _changes.add(_snapshot);
  }

  /// The task in [container] reports [text] of [kind] back to its starter, as its agent does over its own socket, and
  /// every open `Watch` is told by the row's new last number. Driven by a test alone: no situation reports anything.
  void report(String container, String kind, String text) {
    final kept = _reported.putIfAbsent(container, () => <Map<String, dynamic>>[]);
    kept.add(<String, dynamic>{
      'seq': kept.length + 1,
      'kind': kind,
      'text': text,
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    tasks = <Map<String, dynamic>>[
      for (final task in tasks)
        if (task['name'] == container) <String, dynamic>{...task, 'reports': kept.length} else task,
    ];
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
    final kept = _shown.putIfAbsent(container, () => <Map<String, dynamic>>[]);
    final number = (_drafted[container] ?? 0) + 1;
    _drafted[container] = number;
    _draftBytes['$container/$number'] = Uint8List.fromList(bytes);
    final draft = <String, dynamic>{
      'number': number,
      'at': DateTime.now().toUtc().toIso8601String(),
      'kind': kind,
      'size': size ?? bytes.length,
      'sha256': sha256 ?? crypto.sha256.convert(bytes).toString(),
      'width': ?width,
      'height': ?height,
      'name': name,
    };
    kept.add(draft);
    _shownChanges.add((
      container,
      <String, dynamic>{
        'drafts': <Map<String, dynamic>>[draft],
      },
    ));
    return number;
  }

  /// Pushes draft [number] of [container] out, as the bound does, and every open `Shown` of it is told.
  void dropDraft(String container, int number) {
    final kept = _shown[container];
    final draft = kept?.where((draft) => draft['number'] == number).firstOrNull;
    if (kept == null || draft == null) return;
    kept.remove(draft);
    _draftBytes.remove('$container/$number');
    _shownChanges.add((
      container,
      <String, dynamic>{
        'drafts': <Map<String, dynamic>>[
          <String, dynamic>{...draft, 'dropped': true},
        ],
      },
    ));
  }

  /// Refuses a task name that is no task's, as the machine does; one never seen simply has no drafts, and a removed
  /// task's drafts stay.
  String _draftsTask(Object? name) => name is String && name.isNotEmpty
      ? name
      : throw const MockRefusal('org.varlink.service.InvalidParameter', <String, dynamic>{'parameter': 'task'});

  /// The drafts each task keeps, by its name, oldest first.
  final _shown = <String, List<Map<String, dynamic>>>{};

  /// The last number each task's drafts reached, so a dropped one's number is never given again.
  final _drafted = <String, int>{};

  /// Each kept draft's bytes, by `<task>/<number>`.
  final _draftBytes = <String, Uint8List>{};

  /// Each `Shown` change, by its task.
  final _shownChanges = StreamController<(String, Map<String, dynamic>)>.broadcast();

  /// How many bytes one `ShownContent` answer holds; a real daemon gives at most 256 KiB.
  int shownPiece = 256 * 1024;

  /// The `ShownContent` calls answered, as `<task>/<number>@<offset>`, so a test sees what was read.
  final shownContentRead = <String>[];

  Stream<Map<String, dynamic>> _shownWatch(Map<String, dynamic> parameters) async* {
    final name = _draftsTask(parameters['task']);
    // Listened to before the kept ones are sent, so nothing shown meanwhile is lost.
    final changes = StreamIterator(_shownChanges.stream.where((change) => change.$1 == name));
    try {
      yield <String, dynamic>{'drafts': List<Map<String, dynamic>>.of(_shown[name] ?? const <Map<String, dynamic>>[])};
      while (await changes.moveNext()) {
        yield changes.current.$2;
      }
    } finally {
      await changes.cancel();
    }
  }

  Map<String, dynamic> _shownContent(Map<String, dynamic> parameters) {
    final name = _draftsTask(parameters['task']);
    final number = parameters['number'];
    final offset = parameters['offset'];
    final bytes = _draftBytes['$name/$number'];
    if (bytes == null) {
      throw MockRefusal('org.fuin.porelo.Tasks1.NoSuchDraft', <String, dynamic>{'task': name, 'number': number});
    }
    final from = offset is int && offset >= 0 ? offset : 0;
    shownContentRead.add('$name/$number@$from');
    final to = from + shownPiece < bytes.length ? from + shownPiece : bytes.length;
    return <String, dynamic>{
      'data': base64.encode(from < bytes.length ? bytes.sublist(from, to) : const <int>[]),
      'more': to < bytes.length,
    };
  }

  /// The reports each task made, by its name, oldest first.
  final _reported = <String, List<Map<String, dynamic>>>{};

  /// How many reports one `Reports` answer holds, as Porelo's bound of an answer's bytes would leave out the rest.
  int reportsPerAnswer = 100;

  /// What `Reports` answers in place of the reports, where a test sets it: a refusal by its error's name.
  String? reportsRefused;

  Map<String, dynamic> _reports(Map<String, dynamic> parameters) {
    final name = parameters['task'];
    final after = parameters['after'];
    if (reportsRefused case final refused?) throw MockRefusal(refused, const <String, dynamic>{});
    if (name is! String || !tasks.any((task) => task['name'] == name)) {
      throw const MockRefusal('org.fuin.porelo.Tasks1.NoSuchTask', <String, dynamic>{});
    }
    final kept = _reported[name] ?? const <Map<String, dynamic>>[];
    final from = after is int ? after : 0;
    final later = kept.where((report) => (report['seq'] as int) > from).toList();
    return <String, dynamic>{
      'reports': later.take(reportsPerAnswer).toList(),
      'last': kept.length,
      'more': later.length > reportsPerAnswer,
    };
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

  final _asking = StreamController<Map<String, dynamic>>.broadcast();
  final _raisedBeforeAnybodyWatched = <Map<String, dynamic>>[];
  bool _watched = false;

  void _raise(Map<String, dynamic> event) {
    if (_watched) {
      _asking.add(event);
    } else {
      _raisedBeforeAnybodyWatched.add(event);
    }
  }

  /// Raises a blocked connection, and gives back the question so it can be answered or expired.
  ///
  /// Driven by whoever is testing, never by a clock — the same rule the automated tests follow.
  Map<String, dynamic> blocks(String destination, {String task = 'porelo-checkout-shell'}) {
    final parts = destination.split(':');
    final asked = <String, dynamic>{
      'task': task,
      'key': 'tcp/$destination',
      'destination': parts.first,
      'protocol': 'tcp',
      'port': int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
      'at': DateTime.now().toUtc().toIso8601String(),
      'prefix': 'egress/deny',
      'deadline': DateTime.now().add(const Duration(minutes: 3)).toUtc().toIso8601String(),
    };
    _raise(asked);
    return asked;
  }

  /// Lets a question run out, which is the one case nothing asks about again.
  void expires(Map<String, dynamic> asked) => _raise(<String, dynamic>{
    ...asked,
    'at': DateTime.now().toUtc().toIso8601String(),
    'prefix': '',
    'deadline': '',
    'verdict': 'timeout',
  });

  Map<String, dynamic> _decide(Map<String, dynamic> parameters) {
    // The answer comes back on the same stream, which is also how a client sees the echo of its
    // own decision. It must not be applied twice.
    _raise(<String, dynamic>{
      'task': parameters['task'],
      'key': parameters['key'],
      'destination': parameters['address'],
      'protocol': 'tcp',
      'port': 0,
      'at': DateTime.now().toUtc().toIso8601String(),
      'prefix': '',
      'deadline': '',
      'verdict': parameters['allow'] == true ? 'allow' : 'deny',
    });
    return <String, dynamic>{'ok': true};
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
  final Map<String, Map<String, dynamic>> _waiting = <String, Map<String, dynamic>>{
    'migrate': <String, dynamic>{
      'name': 'migrate',
      'commit': '9a3c1f2',
      'subject': 'Round to the nearest penny, not away from zero',
      'waiting': '4 minutes',
      'at': '2026-09-07T14:12:00Z',
      'fetch':
          'git fetch ssh://porelo@build-01/srv/checkout/.porelo/mirror '
          'refs/porelo/incoming/migrate:refs/remotes/porelo/migrate',
    },
    'drop-dead-code': <String, dynamic>{
      'name': 'drop-dead-code',
      'commit': '7f21b0e',
      'subject': 'Delete the retry loop nothing calls any more',
      'waiting': '26 minutes',
      'at': '2026-09-07T13:50:00Z',
    },
  };

  /// What was forwarded, and onto which branch, so a manual run can see it happened.
  final List<String> forwarded = <String>[];

  /// Which push each branch was forwarded from, and the commit it holds since.
  final Map<String, ({String name, String commit})> _branchHolds = <String, ({String name, String commit})>{};

  Map<String, dynamic> _pending(Map<String, dynamic> parameters) => <String, dynamic>{
    'mirror': '/srv/checkout/.porelo/mirror',
    'mode': 'gatekeeping',
    'seededFrom': '',
    'pending': _waiting.values.toList(),
  };

  /// How many files or commits one page of a review holds, and at most how many bytes of its log or
  /// diff, cut at a line end; null answers every review whole.
  int? reviewPageSize;

  /// One waiting push's whole review, every part of it, as `Review` and `ReviewPage` serve it.
  ({String diff, String log, List<Map<String, dynamic>> files, List<Map<String, dynamic>> commits}) _wholeReview(
    String name,
  ) {
    final oneFile = name == 'drop-dead-code';
    final diff = oneFile ? _deletionDiff : _changeDiff;
    final subject = '${_waiting[name]?['subject'] ?? ''}';
    final commit = '${_waiting[name]?['commit'] ?? ''}';
    return (
      diff: diff,
      log:
          'commit ${oneFile ? '7f21b0e' : '9a3c1f2'}\n'
          'Author: an agent <agent@porelo>\n\n'
          '    $subject',
      files: <Map<String, dynamic>>[
        for (final patch in diff.split(RegExp(r'^(?=diff --git )', multiLine: true)))
          if (patch.startsWith('diff --git '))
            <String, dynamic>{
              'path': RegExp(r' b/(\S+)').firstMatch(patch)?.group(1) ?? '',
              'status': patch.contains('\ndeleted file mode') ? 'D' : 'M',
              'added': RegExp(r'^\+(?!\+\+ )', multiLine: true).allMatches(patch).length,
              'removed': RegExp(r'^-(?!-- )', multiLine: true).allMatches(patch).length,
              'rank': 'ORDINARY',
              'reason': '',
            },
      ],
      commits: <Map<String, dynamic>>[
        <String, dynamic>{
          'commit': commit,
          'subject': subject,
          'author': 'an agent <agent@porelo>',
          'committer': 'an agent <agent@porelo>',
          'trailers': const <String>[],
          'message': subject,
        },
      ],
    );
  }

  Map<String, dynamic> _review(Map<String, dynamic> parameters) {
    final name = '${parameters['name']}';
    final whole = _wholeReview(name);
    final size = reviewPageSize;
    if (size == null) {
      return <String, dynamic>{
        'commit': '${_waiting[name]?['commit'] ?? ''}',
        'diff': whole.diff,
        'log': whole.log,
        'files': whole.files,
        'commits': whole.commits,
      };
    }
    final files = _entriesPage(whole.files, 0, size);
    final commits = _entriesPage(whole.commits, 0, size);
    final log = _textPage(whole.log, 0, size);
    final diff = _textPage(whole.diff, 0, size);
    return <String, dynamic>{
      'commit': '${_waiting[name]?['commit'] ?? ''}',
      'diff': diff.text,
      'log': log.text,
      'files': files.entries,
      'commits': commits.entries,
      if (files.next != null || commits.next != null || log.next != null || diff.next != null)
        'paged': <String, dynamic>{
          'files': whole.files.length,
          'commits': whole.commits.length,
          'logBytes': utf8.encode(whole.log).length,
          'diffBytes': utf8.encode(whole.diff).length,
          'filesNext': ?files.next,
          'commitsNext': ?commits.next,
          'logNext': ?log.next,
          'diffNext': ?diff.next,
          'base': '',
        },
    };
  }

  /// Each waiting push's review summary, by its name: `migrate` with the owner's review still partial and nothing found
  /// so far, `drop-dead-code` complete with a finding and a thread open. A push named nowhere here answers no run.
  final Map<String, Map<String, dynamic>> summaries = <String, Map<String, dynamic>>{
    'migrate': <String, dynamic>{
      'openFindings': 0,
      'openThreads': 0,
      'runs': <Map<String, dynamic>>[
        <String, dynamic>{'name': 'owner review', 'completeness': 'partial', 'findings': 0},
      ],
    },
    'drop-dead-code': <String, dynamic>{
      'openFindings': 1,
      'openThreads': 1,
      'runs': <Map<String, dynamic>>[
        <String, dynamic>{'name': 'owner review', 'completeness': 'complete', 'findings': 1},
      ],
    },
  };

  /// A waiting push's review summary at the commit asked, refused as the daemon refuses it.
  Map<String, dynamic> _reviewSummary(Map<String, dynamic> parameters) {
    // Required, as the daemon reads it: no default repository stands in for one left out or empty.
    final repository = parameters['repository'];
    if (repository is! String || repository.isEmpty) {
      throw const MockRefusal('org.varlink.service.InvalidParameter', <String, dynamic>{'parameter': 'repository'});
    }
    final name = '${parameters['name']}';
    final waiting = _waiting[name];
    if (waiting == null) throw MockRefusal('org.fuin.porelo.Tasks1.NoSuchPush', <String, dynamic>{'name': name});
    if (parameters['commit'] != waiting['commit']) {
      throw MockRefusal('org.fuin.porelo.Tasks1.MovedSinceReview', <String, dynamic>{
        'name': name,
        'reviewed': parameters['commit'],
        'now': waiting['commit'],
      });
    }
    return summaries[name] ?? const <String, dynamic>{'openFindings': 0, 'openThreads': 0, 'runs': <Object>[]};
  }

  /// The rest of a review, page by page, for the commit `Review` named; refused as the daemon refuses it.
  Map<String, dynamic> _reviewPage(Map<String, dynamic> parameters) {
    final name = '${parameters['name']}';
    final waiting = _waiting[name];
    if (waiting == null) {
      throw MockRefusal('org.fuin.porelo.Tasks1.Failed', <String, dynamic>{'message': 'nothing waits as $name'});
    }
    if (parameters['commit'] != waiting['commit']) {
      throw MockRefusal('org.fuin.porelo.Tasks1.MovedSinceReview', <String, dynamic>{
        'name': name,
        'reviewed': parameters['commit'],
        'now': waiting['commit'],
      });
    }
    final against = parameters['against'];
    if (against is! String || (against.isNotEmpty && !RegExp(r'^([0-9a-f]{40}|[0-9a-f]{64})$').hasMatch(against))) {
      throw const MockRefusal('org.varlink.service.InvalidParameter', <String, dynamic>{'parameter': 'against'});
    }
    final from = parameters['from'];
    final whole = _wholeReview(name);
    final size = reviewPageSize ?? 1 << 30;
    Never refuseFrom() =>
        throw const MockRefusal('org.varlink.service.InvalidParameter', <String, dynamic>{'parameter': 'from'});
    if (from is! int) refuseFrom();
    switch (parameters['part']) {
      case 'files' || 'commits':
        final entries = parameters['part'] == 'files' ? whole.files : whole.commits;
        if (from < 0 || from >= entries.length) refuseFrom();
        final page = _entriesPage(entries, from, size);
        return <String, dynamic>{'${parameters['part']}': page.entries, 'next': ?page.next};
      case 'log' || 'diff':
        final text = parameters['part'] == 'log' ? whole.log : whole.diff;
        final bytes = utf8.encode(text);
        if (from < 0 || from >= bytes.length || (from > 0 && bytes[from - 1] != 0x0a)) refuseFrom();
        final page = _textPage(text, from, size);
        return <String, dynamic>{'text': page.text, 'next': ?page.next};
      default:
        throw const MockRefusal('org.varlink.service.InvalidParameter', <String, dynamic>{'parameter': 'part'});
    }
  }

  static ({List<Map<String, dynamic>> entries, int? next}) _entriesPage(
    List<Map<String, dynamic>> all,
    int from,
    int size,
  ) {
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

  Map<String, dynamic> _approve(Map<String, dynamic> parameters) {
    final name = '${parameters['name']}';
    final branch = '${parameters['branch']}';
    if (branch.isEmpty) {
      throw const MockRefusal('org.fuin.porelo.Tasks1.BranchRequired');
    }
    // As Porelo does: a branch already holding other work is never overwritten, and nothing is pushed.
    final holder = _branchHolds[branch];
    if (holder != null && holder.name != name) {
      throw MockRefusal('org.fuin.porelo.Tasks1.BranchExists', <String, dynamic>{
        'branch': branch,
        'at': holder.commit,
      });
    }
    _branchHolds[branch] = (name: name, commit: '${_waiting[name]?['commit'] ?? ''}');
    _waiting.remove(name);
    forwarded.add('$name -> $branch');
    return <String, dynamic>{'forwarded': name, 'branch': '${parameters['branch']}', 'endUnkept': ?endUnkept};
  }

  /// The sentence Approve, Reject and Landed answer as `endUnkept`, as a test sets it: the push's end could not be
  /// kept in its task's record. Null answers none, as when it was kept.
  String? endUnkept;

  Map<String, dynamic> _reject(Map<String, dynamic> parameters) {
    final name = '${parameters['name']}';
    final reviewed = parameters['reviewed'];
    // The real machine also refuses a commit that is not a full id; the mock's pushes hold short ones.
    if (reviewed is! String || reviewed.isEmpty) {
      throw const MockRefusal('org.fuin.porelo.Tasks1.Failed', <String, dynamic>{
        'message': 'reviewed must name the commit the person reviewed',
      });
    }
    final waiting = _waiting[name];
    if (waiting == null || waiting['commit'] != reviewed) {
      throw MockRefusal('org.fuin.porelo.Tasks1.NewerPushWaits', <String, dynamic>{
        'name': name,
        'reviewed': reviewed,
        'now': ?waiting?['commit'],
      });
    }
    _waiting.remove(name);
    return <String, dynamic>{'rejected': name, 'told': true, 'endUnkept': ?endUnkept};
  }

  /// As Porelo does once the upstream holds the merge: the push waits no more.
  Map<String, dynamic> _landed(Map<String, dynamic> parameters) {
    final name = '${parameters['name']}';
    final commit = '${_waiting.remove(name)?['commit'] ?? ''}';
    return <String, dynamic>{'landed': true, 'commit': commit, 'detail': '', 'endUnkept': ?endUnkept};
  }

  /// What `ReviewOpen` answers for a push that no longer waits, by its name, as a test sets it.
  final Map<String, Map<String, dynamic>> pushEnds = <String, Map<String, dynamic>>{};

  /// The parameters of every `ReviewOpen` call, as they arrived.
  final List<Map<String, dynamic>> reviewOpenAsked = <Map<String, dynamic>>[];

  Map<String, dynamic> _reviewOpen(Map<String, dynamic> parameters) {
    reviewOpenAsked.add(Map<String, dynamic>.of(parameters));
    final place = parameters['place'];
    final push = place is Map ? place['gatePush'] : null;
    final name = push is Map ? '${push['name']}' : '';
    final set = pushEnds[name];
    if (set != null) return set;
    if (_waiting.containsKey(name)) return <String, dynamic>{'decision': 'OPEN'};
    throw const MockRefusal('org.fuin.porelo.Tasks1.PlaceUnreadable');
  }

  /// The sets a project is using, by project file.
  final Set<String> _using = <String>{'dart-packages'};

  /// The sets installed here, scanned rather than fixed.
  static const _installed = <Map<String, dynamic>>[
    <String, dynamic>{
      'name': 'dart-packages',
      'label': 'Dart packages',
      'domains': <String>['pub.dev', 'storage.googleapis.com'],
    },
    <String, dynamic>{
      'name': 'containers',
      'label': 'Container registries',
      'domains': <String>['registry.fedoraproject.org', 'quay.io', 'docker.io'],
    },
    <String, dynamic>{
      'name': 'forges',
      'label': 'Code forges',
      'domains': <String>['github.com', 'gitlab.com'],
    },
  ];

  Map<String, dynamic> _sets(Map<String, dynamic> parameters) => <String, dynamic>{
    'sets': _installed,
    'locations': <String>['/etc/porelo/egress.d', '/usr/share/porelo/egress.d'],
  };

  Map<String, dynamic> _egress(Map<String, dynamic> parameters) => <String, dynamic>{
    // In the order the sources granted them. The first grant wins, so this order is the
    // answer to "where did this host come from" and must not be sorted.
    'hosts': <Map<String, dynamic>>[
      <String, dynamic>{'host': 'api.anthropic.com', 'origin': 'agent an-agent'},
      <String, dynamic>{'host': 'github.com', 'origin': 'upstream'},
      for (final name in _using)
        for (final host in _domainsOf(name)) <String, dynamic>{'host': host, 'origin': 'set $name'},
    ],
    'refused': <String>['telemetry.example.test'],
  };

  Map<String, dynamic> _setEgress(Map<String, dynamic> parameters) {
    final adding = (parameters['addSets'] as List?)?.cast<String>() ?? <String>[];
    final removing = (parameters['removeSets'] as List?)?.cast<String>() ?? <String>[];
    final preview = parameters['dryRun'] == true;

    for (final name in <String>[...adding, ...removing]) {
      if (!_installed.any((set) => set['name'] == name)) {
        return <String, dynamic>{
          'outcome': 'NO_SUCH_SET',
          'opens': <Map<String, dynamic>>[],
          'closes': <Map<String, dynamic>>[],
          'cost': '',
          'detail': '$name is not installed on this machine',
        };
      }
    }

    final opens = <Map<String, dynamic>>[
      for (final name in adding)
        for (final host in _domainsOf(name)) <String, dynamic>{'host': host, 'origin': 'set $name'},
    ];
    final closes = <Map<String, dynamic>>[
      for (final name in removing)
        for (final host in _domainsOf(name)) <String, dynamic>{'host': host, 'origin': 'set $name'},
    ];
    if (!preview) {
      _using
        ..addAll(adding)
        ..removeAll(removing);
    }
    return <String, dynamic>{
      'outcome': preview ? 'PREVIEWED' : 'CHANGED',
      'opens': opens,
      'closes': closes,
      // Filled only when *this* change makes a forge reachable for a guarded project, and never
      // repeated on a later edit.
      'cost': adding.contains('forges')
          ? 'the gate now rests on the container holding no credential rather than on the '
                'host being unreachable'
          : '',
      'detail': '',
    };
  }

  /// Sets or clears the caption a task reads by.
  ///
  /// It acts: the caption really lands on the task, and **nothing about the identity moves** — the
  /// container name, and with it the gate ref and the log files, read exactly as before. A
  /// stand-in that answered `LABELLED` and went on showing the old caption would make a working
  /// interface look like one where nothing happens.
  Map<String, dynamic> _label(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final caption = (parameters['label'] as String? ?? '').trim();
    final task = tasks.firstWhere((each) => each['name'] == name, orElse: () => const <String, dynamic>{});
    if (task.isEmpty) {
      return <String, dynamic>{'outcome': 'NOT_A_TASK', 'label': ''};
    }
    tasks = <Map<String, dynamic>>[
      for (final each in tasks)
        if (each['name'] == name) <String, dynamic>{...each, 'label': caption} else each,
    ];
    _changes.add(_snapshot);
    return <String, dynamic>{'outcome': caption.isEmpty ? 'CLEARED' : 'LABELLED', 'label': caption};
  }

  /// Whether the store is open. Shutting it really does shut it, and the listing goes with it —
  /// a stand-in that answered *shut* and went on listing names would hide the one distinction
  /// this screen exists to draw.
  bool _open = true;

  Map<String, dynamic> _credentials(Map<String, dynamic> parameters) => <String, dynamic>{
    'vault': '/home/somebody/.local/share/porelo/vault.bin',
    'exists': true,
    // Names, kinds and lengths. **Never a value.**
    'credentials': _open || situation == 'vault-locked'
        ? <Map<String, dynamic>>[
            <String, dynamic>{'name': 'a-provider', 'type': 'api-key', 'characters': 108},
          ]
        : <Map<String, dynamic>>[],
    // An unlocked store holding nothing answers true; only a shut one answers false.
    'readable': _open && situation != 'vault-locked',
    // Read with the store shut too: the list holds no secret.
    'records': _records.values.toList(),
  };

  /// The adapters this stand-in has: Porelo's own `git`, and a GitHub adapter whose instance a project names.
  static const List<Map<String, dynamic>> _adapters = <Map<String, dynamic>>[
    <String, dynamic>{
      'adapter': 'git',
      'builtIn': true,
      'services': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'git',
          'contract': 'Git',
          'version': 1,
          'functions': <String>['fetch', 'push'],
          'credentialKinds': <String>['token', 'ssh-key', 'basic'],
        },
      ],
      'gitAddresses': <String>[],
      'instances': <Map<String, dynamic>>[],
    },
    <String, dynamic>{
      'adapter': 'github',
      'builtIn': false,
      'services': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'review',
          'contract': 'Review',
          'version': 2,
          'functions': <String>['read', 'open', 'comment', 'thread-open', 'thread-resolve', 'account', 'sign-in'],
          'credentialKinds': <String>['token'],
        },
        <String, dynamic>{
          'name': 'build',
          'contract': 'Build',
          'version': 3,
          'functions': <String>['read-status', 'read-log'],
          'credentialKinds': <String>['token'],
        },
      ],
      'gitAddresses': <String>['https://github.com/', 'ssh://git@github.com/'],
      'instances': <Map<String, dynamic>>[
        <String, dynamic>{
          'service': 'review',
          'address': 'https://github.com/',
          'projects': <String>['a-project'],
          'signIn': 'READY',
        },
      ],
    },
  ];

  /// The credentials this machine holds, by id.
  final Map<String, Map<String, dynamic>> _records = <String, Map<String, dynamic>>{
    'key-github-com': <String, dynamic>{
      'id': 'key-github-com',
      'instance': <String, dynamic>{'adapter': 'github', 'address': 'https://github.com/'},
      'holder': <String, dynamic>{'kind': 'PERSON'},
      'account': <String, dynamic>{'id': '1', 'login': 'somebody'},
      'kind': 'ssh-key',
      'parameters': <String, String>{},
      'carried': <String>[],
      'source': 'VAULT',
      'protected': true,
      'present': true,
      'confirmed': true,
    },
  };

  /// Records a value still to be stored would make once its store command ran, by id.
  final Map<String, Map<String, dynamic>> _toStore = <String, Map<String, dynamic>>{};

  /// What a store command the machine named did once it ran: the waiting record [id] is written with its value, as
  /// the daemon writes record and secret together. Answers whether one was waiting.
  bool storeCommandRan(String id) {
    final record = _toStore.remove(id);
    if (record == null) return false;
    _records[id] = <String, dynamic>{...record, 'present': true};
    return true;
  }

  /// The instance [address] belongs to, by the adapters' git addresses and their instances; null where none does.
  static Map<String, dynamic>? _instanceOf(String address) {
    final scp = RegExp(r'^([^@/]+)@([^:/]+):(.*)$').firstMatch(address);
    final normal = scp == null ? address : 'ssh://${scp.group(1)}@${scp.group(2)}/${scp.group(3)}';
    for (final adapter in _adapters) {
      final covers = <String>[
        ...(adapter['gitAddresses'] as List<String>),
        for (final instance in adapter['instances'] as List<Map<String, dynamic>>) instance['address'] as String,
      ];
      if (covers.any(normal.startsWith)) {
        final host = Uri.tryParse(normal)?.host ?? '';
        return <String, dynamic>{'adapter': adapter['adapter'], 'address': 'https://$host/'};
      }
    }
    return null;
  }

  static const _wireMembers = <String>{
    'id',
    'instance',
    'exception',
    'holder',
    'account',
    'kind',
    'parameters',
    'source',
    'location',
    'fromFile',
    'dryRun',
  };

  /// Records a credential whose value is already somewhere; for one still to be stored it records nothing and names
  /// the command that stores record and value together. No value arrives here. A member the daemon does not know is
  /// refused, as the daemon refuses it.
  Map<String, dynamic> _credentialDeclare(Map<String, dynamic> parameters) {
    final unknown = parameters.keys.where((each) => !_wireMembers.contains(each)).firstOrNull;
    if (unknown != null) {
      throw MockRefusal('org.varlink.service.InvalidParameter', <String, dynamic>{'parameter': unknown});
    }
    final id = parameters['id'] as String? ?? '';
    final instance = (parameters['instance'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    final kind = parameters['kind'] as String? ?? '';
    final source = parameters['source'] as String? ?? 'VAULT';
    final dryRun = parameters['dryRun'] == true;
    final record = <String, dynamic>{
      'id': id,
      'instance': instance,
      'exception': ?parameters['exception'],
      'holder': parameters['holder'] ?? <String, dynamic>{'kind': 'PERSON'},
      if (parameters['account'] case final String login) 'account': <String, dynamic>{'login': login},
      'kind': kind,
      'parameters': parameters['parameters'] ?? <String, String>{},
      'carried': <String>[],
      'source': source,
      'location': ?parameters['location'],
      'protected': source == 'VAULT',
      'present': source != 'VAULT',
      'confirmed': false,
    };
    Map<String, dynamic> refused(String outcome, String detail, {String collidesWith = ''}) => <String, dynamic>{
      'record': record,
      'recorded': false,
      'outcome': outcome,
      'collidesWith': collidesWith,
      'detail': detail,
    };
    if (!RegExp(r'^[a-z][a-z0-9-]{0,62}$').hasMatch(id)) {
      return refused('ID_INVALID', 'that id is not one Porelo takes');
    }
    final adapter = _adapters.where((each) => each['adapter'] == instance['adapter']).firstOrNull;
    if (adapter == null) return refused('ADAPTER_UNKNOWN', "this machine has no adapter '${instance['adapter']}'");
    final same = _records.values
        .where(
          (each) =>
              each['id'] != id &&
              (each['instance'] as Map)['address'] == instance['address'] &&
              (each['instance'] as Map)['path'] == instance['path'] &&
              each['kind'] == kind &&
              (each['holder'] as Map)['kind'] == (record['holder'] as Map)['kind'] &&
              '${each['exception']}' == '${record['exception']}',
        )
        .firstOrNull;
    if (same != null) {
      return refused(
        'COLLIDES',
        '${same['id']} already answers the same need as $id',
        collidesWith: same['id'] as String,
      );
    }
    final replaced = _records.containsKey(id);
    if (source == 'VAULT') {
      if (!dryRun) _toStore[id] = record;
      return <String, dynamic>{
        'record': record,
        'storeCommand': <String>[
          'porelo',
          'credentials',
          'declare',
          '--id=$id',
          '--instance=${instance['adapter']}@${instance['address']}${instance['path'] ?? ''}',
          '--holder=${(record['holder'] as Map)['kind']}',
          if (record['account'] case final Map<String, dynamic> account) '--account=${account['login']}',
          '--kind=$kind',
          if (parameters['fromFile'] case final String file) '--from-file=$file',
        ],
        'storeStdin': kind == 'ssh-key' && parameters['fromFile'] == null ? 'the private key file' : '',
        'replaced': replaced,
        'recorded': false,
        'outcome': 'MISSING_VALUE',
        'detail': '',
      };
    }
    if (!dryRun) _records[id] = record;
    return <String, dynamic>{
      'record': record,
      'storeCommand': <String>[],
      'storeStdin': '',
      'replaced': replaced,
      'recorded': !dryRun,
      'outcome': 'READY',
      'detail': '',
    };
  }

  /// Forgets a record by id; its value stays where it is, and the answer says where.
  Map<String, dynamic> _credentialForget(Map<String, dynamic> parameters) {
    final id = parameters['id'] as String? ?? '';
    final gone = _records.remove(id);
    return <String, dynamic>{
      'forgotten': gone != null,
      'leftBehind': gone == null || gone['source'] == 'AGENT'
          ? ''
          : gone['source'] == 'VAULT'
          ? 'the vault entry credential/$id'
          : "the ${(gone['source'] as String).toLowerCase()} ${gone['location'] ?? ''}".trim(),
    };
  }

  /// The account's ssh keys, in the four shapes Porelo's own listing showed: one it signs
  /// with, one only ssh itself can use, one behind a passphrase, and a public half with no private.
  static const List<Map<String, dynamic>> _sshKeys = <Map<String, dynamic>>[
    <String, dynamic>{
      'path': '/home/somebody/.ssh/id_ed25519',
      'type': 'ssh-ed25519',
      'fingerprint': 'SHA256:q3Xh0mZ7cK2bY9pWfL1eR4tU8vN6sA5dG0jH3iK7oP2',
      'comment': 'somebody@laptop',
      'encrypted': false,
      'privateHalf': true,
      'usable': true,
      'found': 'DIRECTORY',
      'obstacle': '',
    },
    <String, dynamic>{
      'path': '/home/somebody/.ssh/id_rsa',
      'type': 'ssh-rsa',
      'fingerprint': 'SHA256:6y8MQv2Lk9Tn4Rb7Wc1Xd5Ze3Af0Bg8Ch6Di2Ej9Fk4',
      'comment': 'old@thing',
      'encrypted': false,
      'privateHalf': true,
      'usable': false,
      'found': 'DIRECTORY',
      'obstacle':
          'this machine signs with Ed25519 and this is ssh-rsa; it can still be used where '
          'it lies, by ssh itself',
    },
    <String, dynamic>{
      'path': '/srv/keys/id_work',
      'type': 'ssh-ed25519',
      'fingerprint': 'SHA256:5dtfO1pQ8rS3tU6vW9xY2zA5bC8dE1fG4hI7jK0lM3n',
      'comment': 'locked@company',
      'encrypted': true,
      'privateHalf': true,
      'usable': false,
      'found': 'CONFIGURED',
      'obstacle':
          "a passphrase protects it, and nothing here can ask for one. Use it where it lies, "
          "or store a copy without a passphrase: 'ssh-keygen -p -f /srv/keys/id_work'",
    },
    <String, dynamic>{
      'path': '/home/somebody/.ssh/company_key',
      'type': 'ssh-ed25519',
      'fingerprint': 'SHA256:MNa4pQ7rS0tU3vW6xY9zA2bC5dE8fG1hI4jK7lM0nO3',
      'comment': 'company@forge',
      'encrypted': false,
      'privateHalf': false,
      'usable': false,
      'found': 'DIRECTORY',
      'obstacle': 'only the public half is here; the private key is what a machine signs with',
    },
  ];

  /// Which record a need would use, and whether it would work: the credentials of the need's instance with its
  /// holder, of the kind asked where one is, serving its service; two are a collision, as the daemon refuses them.
  Map<String, dynamic> _credentialCheck(Map<String, dynamic> parameters) {
    final need = (parameters['need'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    final address = need['address'] as String? ?? '';
    if (address.startsWith('/') || address.startsWith('file://')) {
      return <String, dynamic>{'outcome': 'NOT_NEEDED', 'detail': 'a local path needs nothing'};
    }
    final instance = (need['instance'] as Map?)?.cast<String, dynamic>() ?? _instanceOf(address);
    if (instance == null) {
      return <String, dynamic>{'outcome': 'INSTANCE_UNKNOWN', 'detail': 'no adapter here covers $address'};
    }
    final service = need['service'] as String? ?? '';
    final holder = ((need['holder'] as Map?) ?? const <String, dynamic>{})['kind'] ?? 'PERSON';
    final kind = need['kind'] as String?;
    final candidates = _records.values.where((each) {
      final exception = each['exception'] as Map?;
      return (each['instance'] as Map)['address'] == instance['address'] &&
          (each['holder'] as Map)['kind'] == holder &&
          (kind == null || each['kind'] == kind) &&
          (exception == null || exception['service'] == service);
    }).toList();
    if (candidates.isEmpty) {
      return <String, dynamic>{
        'outcome': 'NO_CREDENTIAL',
        'instance': instance,
        'detail': 'no credential here answers $service at ${instance['address']}',
      };
    }
    if (candidates.length > 1) {
      return <String, dynamic>{
        'outcome': 'COLLIDES',
        'instance': instance,
        'collidesWith': <String>[for (final each in candidates) each['id'] as String],
        'detail': '${candidates.map((each) => each['id']).join(' and ')} answer equally',
      };
    }
    final record = candidates.single;
    final vaultShut = record['source'] == 'VAULT' && !(_open && situation != 'vault-locked');
    return <String, dynamic>{
      'outcome': vaultShut
          ? 'VAULT_LOCKED'
          : record['present'] == true
          ? 'READY'
          : 'MISSING_VALUE',
      'record': record,
      'instance': instance,
      'storeCommand': <String>[],
      'storeStdin': '',
      'detail': vaultShut ? 'the vault is shut' : 'it would use ${record['id']}',
    };
  }

  Map<String, dynamic> _lock(Map<String, dynamic> parameters) {
    final wasOpen = _open;
    _open = false;
    return <String, dynamic>{
      'keyring': true,
      'wasCached': wasOpen,
      // A running task's proxy read the secret at start and holds it where locking cannot reach.
      'holding': tasks.where((task) => task['running'] == true).length,
    };
  }

  /// The vault's keyslots, as Porelo's proposal has them: the recovery passphrase, and every device
  /// enrolled here, each with the share that opens it. **The share is never in a reply.**
  final List<({Map<String, dynamic> slot, String share})> _slots = <({Map<String, dynamic> slot, String share})>[
    (
      slot: <String, dynamic>{
        'id': 'slot-0',
        'name': 'recovery passphrase',
        'storage': '',
        'enrolled': '2026-09-01T10:00:00Z',
        'lastUsed': '',
        'recovery': true,
      },
      share: '',
    ),
  ];

  /// Which slot opened the vault last, the only way the node learns which one is the caller's.
  String _openedBy = '';

  /// Shuts the store again when a bounded unlock runs out, the way the kernel discards the key.
  Timer? _bound;

  List<Map<String, dynamic>> get _slotListing => <Map<String, dynamic>>[
    for (final each in _slots) <String, dynamic>{...each.slot, 'self': each.slot['id'] == _openedBy},
  ];

  Map<String, dynamic> _slotOf(String id) => _slotListing.firstWhere((each) => each['id'] == id);

  Map<String, dynamic> _enrollDevice(Map<String, dynamic> parameters) {
    final name = parameters['name'] as String? ?? '';
    final share = parameters['share'] as String? ?? '';
    const storages = <String>{'USER_SCOPED', 'APPLICATION_SCOPED', 'FIDO2', 'TPM2'};
    Map<String, dynamic> refused(String outcome) => <String, dynamic>{'outcome': outcome, 'detail': ''};
    if (!storages.contains(parameters['storage'])) return refused('UNKNOWN_STORAGE');
    List<int> bytes;
    try {
      bytes = base64.decode(share);
    } on FormatException {
      bytes = const <int>[];
    }
    if (bytes.length != 32) return refused('BAD_SHARE');
    // Enrolling adds a keyslot to an open vault; a shut one has no key to add it with.
    if (!_open || situation == 'vault-locked') return refused('VAULT_LOCKED');
    final known = _slots.where((each) => each.share == share).firstOrNull;
    if (known != null) {
      return <String, dynamic>{
        'outcome': 'ALREADY_ENROLLED',
        'slot': _slotOf(known.slot['id'] as String),
        'detail': '',
      };
    }
    final id = 'slot-${_slots.length}';
    _slots.add((
      slot: <String, dynamic>{
        'id': id,
        'name': name,
        'storage': parameters['storage'],
        'enrolled': DateTime.now().toUtc().toIso8601String(),
        'lastUsed': '',
        'recovery': false,
      },
      share: share,
    ));
    return <String, dynamic>{'outcome': 'ENROLLED', 'slot': _slotOf(id), 'detail': ''};
  }

  Map<String, dynamic> _revokeKeyslot(Map<String, dynamic> parameters) {
    final id = parameters['id'] as String? ?? '';
    String outcome;
    if (!_slots.any((each) => each.slot['id'] == id)) {
      outcome = 'NO_SUCH_SLOT';
    } else if (_slots.length == 1) {
      outcome = 'LAST_WAY_IN';
    } else {
      _slots.removeWhere((each) => each.slot['id'] == id);
      if (_openedBy == id) _openedBy = '';
      outcome = 'REVOKED';
    }
    return <String, dynamic>{'outcome': outcome, 'remaining': _slotListing, 'detail': ''};
  }

  Map<String, dynamic> _unlockWithShare(Map<String, dynamic> parameters) {
    final share = parameters['share'] as String? ?? '';
    final minutes = parameters['minutes'] as int?;
    final opens = _slots.where((each) => each.share.isNotEmpty && each.share == share).firstOrNull;
    if (opens == null) {
      return <String, dynamic>{'outcome': 'SHARE_REJECTED', 'until': '', 'detail': ''};
    }
    final id = opens.slot['id'] as String;
    _openedBy = id;
    opens.slot['lastUsed'] = DateTime.now().toUtc().toIso8601String();
    // A share for a vault that is already open is not refused: it reads the vault again and replaces
    // the bound, so asking for another hour is expressible (measured on the daemon).
    _open = true;
    _bound?.cancel();
    var until = '';
    if (minutes != null) {
      final end = DateTime.now().toUtc().add(Duration(minutes: minutes));
      until = end.toIso8601String();
      _bound = Timer(Duration(minutes: minutes), () => _open = false);
    }
    return <String, dynamic>{'outcome': 'UNLOCKED', 'until': until, 'slot': _slotOf(id), 'detail': ''};
  }

  /// Whether work can start, answered before anything is created.
  ///
  /// It acts on the situation rather than answering canned: the three outcomes that mean
  /// different actions are each reachable, and `credential` names the key that was looked for
  /// rather than the one that ought to apply.
  Map<String, dynamic> _canStart(Map<String, dynamic> parameters) {
    final agent = parameters['agent'] as String? ?? '';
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

  static Map<String, dynamic> _readiness(
    String outcome, {
    bool ready = false,
    String agent = '',
    String provider = '',
    String credential = '',
    String detail = '',
    String agentSource = '',
    String agentFoundIn = '',
  }) => <String, dynamic>{
    'ready': ready,
    'outcome': outcome,
    'agent': agent,
    'provider': provider,
    'credential': credential,
    'detail': detail,
    'agentSource': agentSource,
    'agentFoundIn': agentFoundIn,
  };

  /// Removes what Porelo built for a project, or says what it would remove.
  ///
  /// **It refuses rather than decides**, on the same two things the daemon does: a ref nobody has
  /// reviewed, and a task that is up. `keeps` names the operator's own file so a confirmation can
  /// say it survives without this end having to know which things are Porelo's.
  Map<String, dynamic> _deleteProject(Map<String, dynamic> parameters) {
    final name = parameters['name'] as String? ?? '';
    final preview = parameters['dryRun'] == true;
    final force = parameters['force'] == true;
    final its = tasks.where((task) => task['project'] == name).toList();

    final known = (_projects(const <String, dynamic>{})['projects']! as List).whereType<Map<String, dynamic>>().any(
      (project) => project['name'] == name,
    );
    if (!known) {
      return <String, dynamic>{
        'outcome': 'NO_SUCH_PROJECT',
        'removes': <Map<String, dynamic>>[],
        'keeps': <String>[],
        'unreviewed': <String>[],
        'running': <String>[],
        'detail': 'nothing here knows that project',
      };
    }

    // What a person recognizes, in the order somebody would think of them.
    final removes = <Map<String, dynamic>>[
      <String, dynamic>{'kind': 'MIRROR', 'what': '/srv/$name/.porelo/mirror'},
      <String, dynamic>{'kind': 'IMAGE', 'what': 'porelo/$name:latest'},
      <String, dynamic>{'kind': 'BUILD', 'what': '/srv/$name/.porelo/build'},
      <String, dynamic>{'kind': 'REGISTRY', 'what': name},
      for (final task in its) <String, dynamic>{'kind': 'TASK', 'what': task['name']},
    ];
    // The gate is the checkout project's, so only that one can hold unreviewed work here.
    final unreviewed = name == 'checkout' ? _waiting.keys.toList() : <String>[];
    final running = <String>[
      for (final task in its)
        if (task['running'] == true) task['name'] as String,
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
      tasks = <Map<String, dynamic>>[
        for (final task in tasks)
          if (task['project'] != name) task,
      ];
      // Gone from the listing as well as from the task list: a project still on screen after it
      // was removed is the one reading that would send somebody looking for what is left of it.
      _removedProjects.add(name);
      _changes.add(_snapshot);
    }

    return <String, dynamic>{
      'outcome': outcome,
      'removes': removes,
      // Named by the contract, because a client cannot know which things are Porelo's — and one
      // that guessed would sooner or later name the operator's own file among the casualties.
      'keeps': <String>['/srv/$name/project.yml'],
      'unreviewed': unreviewed,
      'running': running,
      'detail': outcome == 'HOLDS_WORK' || outcome == 'TASKS_RUNNING' ? 'nothing was removed' : '',
    };
  }

  /// Stops every running task at once, and never removes anything.
  ///
  /// It acts: the tasks really do stop being listed as running, and `Start` brings them back —
  /// a stand-in that answered *stopped* and went on listing them as up is how a working interface
  /// looks like one where nothing happens.
  Map<String, dynamic> _panic(Map<String, dynamic> parameters) {
    final preview = parameters['dryRun'] == true;
    final stopping = tasks.where((task) => task['running'] == true).toList();

    // The hold is written before any task is stopped, and one that cannot be written stops them all the same.
    final hold = preview || emergencyHoldFails != null
        ? startsHeld?.where((each) => each['kind'] == 'emergency').firstOrNull
        : holdForEmergency();
    if (!preview) {
      tasks = <Map<String, dynamic>>[
        for (final task in tasks)
          if (task['running'] != true)
            task
          else
            <String, dynamic>{
              ...task,
              'running': false,
              // Stopped, not removed: the state directory, the workspace and the logs are all
              // still there, which is what makes Start bring it back.
              'state': 'Exited (143) 0 seconds ago',
              'activity': 'DEAD',
              'helpers': 0,
            },
      ];
      _changes.add(_snapshot);
    }

    return <String, dynamic>{
      'tasks': <Map<String, dynamic>>[
        for (final task in stopping)
          <String, dynamic>{
            'name': task['name'],
            'helpers': task['helpers'],
            // A dry run attempts nothing, so nothing can have survived it — which is not the
            // same as nothing surviving, and must never be drawn as though it were.
            'surviving': situation == 'helper-survives' && !preview && task['name'] == 'porelo-checkout-shell'
                ? <String>['porelo-checkout-shell-gate (pid 4711)']
                : <String>[],
          },
      ],
      // A helper that outlived its stop. Named rather than counted, because somebody has to kill
      // it by hand — and a machine where this is empty proves nothing about one where it is not.
      'surviving': situation == 'helper-survives' && !preview
          ? <String>['porelo-checkout-shell-gate (pid 4711)']
          : <String>[],
      'previewed': preview,
      'hold': ?hold,
      'holdFailed': ?emergencyHoldFails,
    };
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
  /// **It stops new connections and not the ones already running** — the ruleset accepts
  /// established traffic without consulting the set again. Nothing here models that, because
  /// nothing here has traffic; the interface says it, and this is where the wording is checked
  /// against a real reply.
  Map<String, dynamic> _narrowTask(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final asked = (parameters['domains'] as List?)?.cast<String>() ?? <String>[];
    final scope = _scope(parameters);
    final preview = parameters['dryRun'] == true;

    final task = tasks.firstWhere((each) => each['name'] == name, orElse: () => const <String, dynamic>{});
    if (task.isEmpty || task['running'] != true) {
      return _narrowed('NOT_RUNNING', detail: 'there is no running container called $name');
    }

    // Anything not granted to this run is ignored rather than an error.
    final already = _granted[name] ?? const <String>{};
    final closes = <String>[
      for (final host in asked)
        if (already.contains(host)) host,
    ];
    if (closes.isEmpty) {
      return _narrowed('NO_CHANGE', detail: 'none of those is granted to this run');
    }
    if (preview) {
      return _narrowed('PREVIEWED', closes: closes, addresses: closes.length * 2);
    }

    _granted[name]?.removeAll(closes);

    final file = _fileOf(task['project'] as String? ?? '');
    if (scope == 'RUN_AND_PROJECT' && file.isEmpty) {
      return _narrowed(
        'NO_PROJECT_FILE',
        closes: closes,
        addresses: closes.length * 2,
        detail: 'taken back from the run; no project file is recorded, so nothing was written',
      );
    }
    return _narrowed('NARROWED', closes: closes, addresses: closes.length * 2, persisted: scope == 'RUN_AND_PROJECT');
  }

  static Map<String, dynamic> _narrowed(
    String outcome, {
    List<String> closes = const <String>[],
    int addresses = 0,
    bool persisted = false,
    String detail = '',
  }) => <String, dynamic>{
    'outcome': outcome,
    'closes': closes,
    'addresses': addresses,
    'persisted': persisted,
    'detail': detail,
  };

  /// Turns enforcement on or off on a task that is already running.
  ///
  /// **It opens nothing.** The ruleset stays loaded whichever mode is chosen; what changes is
  /// whether a blocked connection produces a question.
  Map<String, dynamic> _setClearance(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final mode = parameters['mode'] as String? ?? '';
    final preview = parameters['dryRun'] == true;

    if (!const <String>['prompt', 'allow', 'deny', 'off'].contains(mode)) {
      return _clearance('UNKNOWN_MODE', detail: '"$mode" is not a mode this machine knows');
    }
    final at = tasks.indexWhere((each) => each['name'] == name);
    if (at < 0) {
      return _clearance('NO_SUCH_TASK', detail: 'nothing here knows $name');
    }
    if (tasks[at]['running'] != true) {
      return _clearance('NOT_RUNNING', detail: '$name is not up');
    }

    final was = tasks[at]['clearance'] as String? ?? '';
    // Not a failure: it was already in that mode and nothing was restarted.
    if (was == mode) return _clearance('UNCHANGED', was: was);
    if (preview) return _clearance('PREVIEWED', was: was, now: mode);

    tasks[at] = <String, dynamic>{...tasks[at], 'clearance': mode};
    _changes.add(_snapshot);
    return _clearance('CHANGED', was: was, now: mode);
  }

  static Map<String, dynamic> _clearance(String outcome, {String was = '', String now = '', String detail = ''}) =>
      <String, dynamic>{
        'outcome': outcome,
        'was': was,
        // Empty when nothing changed, exactly as the contract says.
        'now': now,
        'detail': detail,
      };

  /// The scope of a widening or a narrowing, as the contract spells it.
  ///
  /// No default, and the daemon will not invent one: this run and this project are different
  /// intentions and choosing between them is not the daemon's to do. **Any other spelling is
  /// refused**, as varlink refuses a value outside an enum — accepting it let `NarrowTask` go out
  /// as `runAndProject` and be read as run-only.
  static String _scope(Map<String, dynamic> parameters) {
    final scope = parameters['scope'] as String? ?? '';
    if (scope.isEmpty) {
      throw const MockRefusal('org.fuin.porelo.Tasks1.ScopeRequired');
    }
    if (scope != 'RUN' && scope != 'RUN_AND_PROJECT') {
      throw const MockRefusal('org.varlink.service.InvalidParameter', <String, dynamic>{'parameter': 'scope'});
    }
    return scope;
  }

  Map<String, dynamic> _widenTask(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final asked = (parameters['domains'] as List?)?.cast<String>() ?? <String>[];
    final scope = _scope(parameters);
    final preview = parameters['dryRun'] == true;

    final task = tasks.firstWhere((each) => each['name'] == name, orElse: () => const <String, dynamic>{});
    if (task.isEmpty || task['running'] != true) {
      return _widened('NOT_RUNNING', detail: 'there is no running container called $name');
    }
    if (task['securityClass'] == 'offline') {
      return _widened('REFUSED_BY_CLASS', detail: "an offline project's tasks reach nothing");
    }

    // In the order asked for, and only what it does not have already.
    final already = _granted[name] ?? const <String>{};
    final opens = <String>[
      for (final host in asked)
        if (!already.contains(host)) host,
    ];
    if (opens.isEmpty) {
      return _widened('NO_CHANGE', detail: 'it can reach all of that already');
    }
    if (preview) return _widened('PREVIEWED', opens: opens);

    _granted.putIfAbsent(name, () => <String>{}).addAll(opens);

    // The run was widened either way. Whether the file was written is the other half, and a
    // project whose file has moved is the case where the two answers differ.
    final file = _fileOf(task['project'] as String? ?? '');
    if (scope == 'RUN_AND_PROJECT' && file.isEmpty) {
      return _widened(
        'NO_PROJECT_FILE',
        opens: opens,
        detail: 'the run can reach it; no project file is recorded, so nothing was written',
      );
    }
    return _widened('WIDENED', opens: opens, persisted: scope == 'RUN_AND_PROJECT');
  }

  static Map<String, dynamic> _widened(
    String outcome, {
    List<String> opens = const <String>[],
    bool persisted = false,
    String detail = '',
  }) => <String, dynamic>{'outcome': outcome, 'opens': opens, 'persisted': persisted, 'detail': detail};

  String _fileOf(String project) {
    final projects = (_projects(const <String, dynamic>{})['projects']! as List<Map<String, dynamic>>);
    return projects.firstWhere(
              (each) => each['name'] == project,
              orElse: () => const <String, dynamic>{'file': ''},
            )['file']
            as String? ??
        '';
  }

  static List<String> _domainsOf(String name) => <String>[
    ...(_installed.firstWhere(
          (set) => set['name'] == name,
          orElse: () => const <String, dynamic>{'domains': <String>[]},
        )['domains']
        as List<String>),
  ];

  /// Whether this machine can run a task.
  ///
  /// **One `DEGRADED` and the rest fine**, because a report that is all green proves nothing about
  /// the screen that has to tell three states apart — and degraded is the one that leaves a
  /// machine running while being worth knowing about.
  Map<String, dynamic> _doctor(Map<String, dynamic> parameters) => <String, dynamic>{
    'probes': <Map<String, dynamic>>[
      _probe('podman', 'OK', '5.2.1', ''),
      _probe('hook registration', 'OK', 'registered for this user', ''),
      _probe(
        'rootless network backend',
        'DEGRADED',
        'slirp4netns rather than pasta: the git gate binds every interface and is '
            'reachable from this machine\u0027s network',
        'install pasta (passt) and restart the daemon',
      ),
      _probe('dnsmasq nftset', 'OK', 'built with nftset support', ''),
      _probe('nft', 'OK', 'v1.0.9', ''),
      _probe('git', 'OK', '2.45.2', ''),
      _probe('nsenter', 'OK', 'util-linux 2.40', ''),
      _probe('SELinux policy', 'OK', 'loaded', ''),
      _probe('keyring', 'OK', 'libkeyutils present', ''),
    ],
    // DEGRADED leaves it ready: the machine runs tasks, and the report says how well.
    'ready': true,
  };

  static Map<String, dynamic> _probe(String name, String state, String detail, String action) => <String, dynamic>{
    'name': name,
    'state': state,
    'detail': detail,
    'action': action,
  };

  /// Which providers this machine has.
  Map<String, dynamic> _providers(Map<String, dynamic> parameters) => <String, dynamic>{
    'providers': <Map<String, dynamic>>[
      <String, dynamic>{
        'name': 'a-provider',
        'label': 'A Provider',
        'upstream': 'api.anthropic.com',
        'dialects': <String>['api-key', 'oauth'],
        'authenticated': true,
        'credentialType': 'api-key',
        'credentialName': 'a-provider',
        'storeCommand': 'porelo vault put a-provider',
      },
      // Stored under the *agent's* name, which is the fallback a client could never work out
      // by intersecting two lists.
      <String, dynamic>{
        'name': 'other-provider',
        'label': 'Another Provider',
        'upstream': 'api.other.test',
        'dialects': <String>['oauth'],
        'authenticated': false,
        'credentialType': '',
        'credentialName': 'an-agent',
        'storeCommand': 'porelo vault put an-agent --type oauth',
      },
    ],
    'readable': true,
  };

  /// Seals a credential of this stand-in to a host's key: a placeholder, there is no value here to seal.
  Map<String, dynamic> _sealCredential(Map<String, dynamic> parameters) {
    final name = parameters['name'] as String? ?? parameters['provider'] as String? ?? '';
    return <String, dynamic>{'outcome': 'SEALED', 'sealed': 'bW9jaw==', 'name': name, 'kind': 'api-key', 'detail': ''};
  }

  /// Imports a credential an agent already holds here.
  Map<String, dynamic> _importCredential(Map<String, dynamic> parameters) {
    final agent = parameters['agent'] as String?;
    // An empty name matches nothing, and omitting it means "the only one installed". Two
    // different things, kept apart here as they are on the daemon.
    if (agent != null && agent != 'an-agent') {
      return <String, dynamic>{
        'outcome': 'NO_SUCH_AGENT',
        'name': '',
        'type': '',
        'length': 0,
        'source': '',
        'detail': 'no agent called \u0027$agent\u0027 is installed here',
      };
    }
    return <String, dynamic>{
      'outcome': 'IMPORTED',
      'name': 'an-agent',
      'type': 'api-key',
      'length': 51,
      'source': '/home/somebody/.config/an-agent/credentials.json',
      'detail': '',
    };
  }

  /// What has been backed up, by project. **A record rather than a listing of files**: a bundle
  /// is written wherever an operator names it, so nothing could work this out afterwards.
  final Map<String, List<Map<String, dynamic>>> _backupRecords = <String, List<Map<String, dynamic>>>{
    'checkout': <Map<String, dynamic>>[
      <String, dynamic>{
        'taken': DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String(),
        'bundle': '/srv/checkout/backups/before-sync.bundle',
        'refs': 2,
        'present': true,
        'bytes': 4823 * 1024,
      },
      // A bundle somebody moved. Listed, because it was taken — dropping it would say the backup
      // was never made, which is a different and worse statement.
      <String, dynamic>{
        'taken': DateTime.now().toUtc().subtract(const Duration(days: 2)).toIso8601String(),
        'bundle': '/srv/checkout/backups/last-week.bundle',
        'refs': 5,
        'present': false,
        'bytes': 0,
      },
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
    return MockRefusal('org.fuin.porelo.Tasks1.FolderRefused', <String, dynamic>{
      'path': path,
      'reason': there ? 'NO_ACCESS' : 'NOT_THERE',
    });
  }

  static String _absolute(Object? path) => path is String && path.startsWith('/')
      ? path
      : throw const MockRefusal('org.varlink.service.InvalidParameter', <String, dynamic>{'parameter': 'path'});

  Map<String, dynamic> _folder(Map<String, dynamic> parameters) {
    final path = _absolute(parameters['path'] ?? _home);
    final names = _folders[path] ?? (throw _folderRefused(path));
    final from = parameters['from'] as int? ?? 0;
    return <String, dynamic>{
      'path': path,
      'parent': ?_above(path),
      'home': _home,
      'checkout': _checkouts.containsKey(path),
      'entries': <Map<String, dynamic>>[
        for (final name in names.where((each) => parameters['hidden'] == true || !each.startsWith('.')).skip(from))
          <String, dynamic>{
            'name': name,
            'path': _inFolder(path, name),
            'checkout': _checkouts.containsKey(_inFolder(path, name)),
            'link': false,
            'readable': _folders.containsKey(_inFolder(path, name)),
          },
      ],
    };
  }

  Map<String, dynamic> _checkout(Map<String, dynamic> parameters) {
    final path = _absolute(parameters['path']);
    if (!_folders.containsKey(path)) throw _folderRefused(path);
    final (branch, origin) =
        _checkouts[path] ??
        (throw MockRefusal('org.fuin.porelo.Tasks1.FolderRefused', <String, dynamic>{
          'path': path,
          'reason': 'NO_CHECKOUT',
        }));
    return <String, dynamic>{'path': path, 'branch': branch, 'origin': origin};
  }

  /// What a task holds that never reached the gate.
  ///
  /// A first start in a checkout: found Maven, once, and known after a yes.
  Map<String, dynamic> _firstStart(Map<String, dynamic> parameters) {
    final checkout = parameters['checkout'] as String? ?? '';
    final name = '${checkout.split('/').last}-project';
    if (_firstStartsApproved.contains(checkout)) {
      return <String, dynamic>{
        'outcome': 'KNOWN',
        'found': const <Object>[],
        'hosts': const <Object>[],
        'marked': const <Object>[],
        'file': '',
        'project': name,
        'hash': '',
      };
    }
    return <String, dynamic>{
      'outcome': 'ASK_NEW',
      'found': <Map<String, dynamic>>[
        <String, dynamic>{'what': 'tool', 'value': 'maven', 'source': 'pom.xml'},
      ],
      'hosts': const <String>['repo.maven.apache.org'],
      'marked': const <String>[],
      'file': 'project: $name\n',
      'project': name,
      'hash': 'mock-hash',
    };
  }

  /// A yes to the first start asked about.
  Map<String, dynamic> _confirmFirstStart(Map<String, dynamic> parameters) {
    final checkout = parameters['checkout'] as String? ?? '';
    _firstStartsApproved.add(checkout);
    final name = '${checkout.split('/').last}-project';
    if (!_listedProjects.any((each) => each['name'] == name)) {
      _listedProjects.add(<String, dynamic>{'name': name, 'securityClass': 'guarded', 'repositories': <String>[]});
    }
    return <String, dynamic>{'project': name};
  }

  final Set<String> _firstStartsApproved = <String>{};

  /// What a task's image was built with: a project's from its `project.yml`, Default's from Porelo.
  Map<String, dynamic> _imageSettings(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final task = tasks.firstWhere((each) => each['name'] == name, orElse: () => const <String, dynamic>{});
    if (task.isEmpty) throw MockRefusal('org.fuin.porelo.Tasks1.NoSuchTask');
    final source = task['project'] == 'default' ? 'porelo' : 'project.yml';
    Map<String, dynamic> from(String value, [String? where]) => <String, dynamic>{
      'value': value,
      'source': where ?? source,
    };
    return <String, dynamic>{
      'known': true,
      'baseImage': from('ubuntu:26.04'),
      'packages': <Map<String, dynamic>>[from('jq')],
      'tools': <Map<String, dynamic>>[from('git', 'porelo')],
      'lines': <Map<String, dynamic>>[from('RUN apt-get install -y jq')],
      'agent': from('claude', 'agent package'),
      'agentVersion': '1.0.0',
      'securityClass': from('standard'),
      'recorded': '2026-11-05T09:00:00Z',
    };
  }

  /// **Three answers, and the mock has to be able to give all three** — *holds nothing*, *holds
  /// this much*, and *nobody could look* — because a fake that only ever succeeded would prove
  /// none of what the screen is careful about.
  Map<String, dynamic> _workHeld(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final task = tasks.firstWhere((each) => each['name'] == name, orElse: () => const <String, dynamic>{});
    // A name that is no task at all is a refusal, never an unreadable answer: those are different
    // failures, and merging them makes a wrong argument arrive as a legitimate reading.
    if (task.isEmpty) throw MockRefusal('org.fuin.porelo.Tasks1.NoSuchTask');

    if (task['running'] == true) {
      // Current, so no instant: "holds" rather than "held".
      return <String, dynamic>{
        'readable': true,
        'changedFiles': name.endsWith('-shell') ? 3 : 0,
        'unpushedCommits': name.endsWith('-shell') ? 2 : 0,
      };
    }
    if (name == 'porelo-checkout-tests') {
      // Killed, or stopped by a Porelo that left no note. Not "nothing".
      return <String, dynamic>{'readable': false, 'changedFiles': 0, 'unpushedCommits': 0};
    }
    // Stopped with a note: what was true then, and when.
    return <String, dynamic>{
      'readable': true,
      'changedFiles': 0,
      'unpushedCommits': 4,
      'asOf': DateTime.now().toUtc().subtract(const Duration(minutes: 40)).toIso8601String(),
    };
  }

  Map<String, dynamic> _backups(Map<String, dynamic> parameters) => <String, dynamic>{
    // Newest first, and empty is ordinary: a project nobody has backed up.
    'backups': _backupRecords[parameters['project']] ?? <Map<String, dynamic>>[],
  };

  Map<String, dynamic> _deleteBackup(Map<String, dynamic> parameters) {
    final project = parameters['project'] as String? ?? '';
    final bundle = parameters['bundle'] as String? ?? '';
    final preview = parameters['dryRun'] == true;
    final records = _backupRecords[project] ?? <Map<String, dynamic>>[];
    final known = records.where((each) => each['bundle'] == bundle);
    if (known.isEmpty) {
      // Refused rather than obeyed: otherwise this is a file-deletion primitive wearing a
      // backup's name, reachable by anything that can open the socket.
      return <String, dynamic>{
        'outcome': 'NO_SUCH_BACKUP',
        'fileRemoved': false,
        'refs': 0,
        'detail': 'no record names that path',
      };
    }
    final record = known.first;
    if (!preview) {
      _backupRecords[project] = records.where((each) => each['bundle'] != bundle).toList();
    }
    return <String, dynamic>{
      'outcome': preview ? 'PREVIEWED' : 'DELETED',
      // False with DELETED means the record was cleared for a bundle somebody had already
      // moved — a tidy-up, not a loss.
      'fileRemoved': record['present'] == true,
      'refs': record['refs'],
      'detail': '',
    };
  }

  Map<String, dynamic> _restoreBackup(Map<String, dynamic> parameters) {
    final project = parameters['project'] as String? ?? '';
    final bundle = parameters['bundle'] as String? ?? '';
    final preview = parameters['dryRun'] == true;
    final force = parameters['force'] == true;
    final records = _backupRecords[project] ?? <Map<String, dynamic>>[];
    if (!records.any((each) => each['bundle'] == bundle)) {
      return <String, dynamic>{
        'outcome': 'NO_SUCH_BACKUP',
        'mirror': '',
        'unreviewed': <String>[],
        'detail': 'no record names that path',
      };
    }
    // The checkout gate holds unreviewed work, so restoring over it destroys the only copy
    // there has ever been. That is the refusal worth having.
    final unreviewed = project == 'checkout' ? _waiting.keys.toList() : <String>[];
    final refused = unreviewed.isNotEmpty && !preview && !force;
    return <String, dynamic>{
      'outcome': preview
          ? 'PREVIEWED'
          : refused
          ? 'HOLDS_WORK'
          : 'RESTORED',
      'mirror': '/srv/$project/.porelo/mirror',
      // Filled under force too: it is what force destroyed, and that belongs in the record
      // afterwards rather than only in the warning.
      'unreviewed': unreviewed,
      'detail': '',
    };
  }

  Map<String, dynamic> _syncUpstream(Map<String, dynamic> parameters) {
    final project = parameters['project'] as String? ?? '';
    if (project == 'billing') {
      // Offline: nothing was tried, and zero would read as up to date.
      return <String, dynamic>{
        'outcome': 'MEASURED',
        'behind': 0,
        'measured': false,
        'reason': 'OFFLINE',
        'detail': '',
      };
    }
    if (project == 'never-run') {
      return <String, dynamic>{
        'outcome': 'NO_MIRROR',
        'behind': 0,
        'measured': false,
        'reason': 'NEVER_CHECKED',
        'detail': '',
      };
    }
    return <String, dynamic>{'outcome': 'MEASURED', 'behind': 3, 'measured': true, 'reason': 'MEASURED', 'detail': ''};
  }

  /// What this mock answers when asked which node it is.
  final String _nodeId = 'mock-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';

  /// Projects removed by `RemoveProject`, which stop being listed.
  final Set<String> _removedProjects = <String>{};

  /// Every project on the machine, assembled the way the daemon assembles it.
  ///
  /// `never-run` is here on purpose: a project with no tasks, which a client deriving projects
  /// from the task list could never show. `no-file` is the other state worth having — listed, and
  /// nothing can act on it.
  Map<String, dynamic> _projects(Map<String, dynamic> parameters) => <String, dynamic>{
    'projects': <Map<String, dynamic>>[
      for (final project in _listedProjects)
        if (!_removedProjects.contains(project['name'])) project,
      for (final (:name, :url, commit: _) in _seeded)
        if (!_removedProjects.contains(name) && !_listedProjects.any((each) => each['name'] == name))
          <String, dynamic>{
            'name': name,
            'securityClass': 'guarded',
            'file': '/srv/$name/project.yml',
            'mirror': '/srv/$name/.porelo/mirror',
            'pending': 0,
            'tasks': 0,
            'running': 0,
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{'name': name, 'own': true, 'upstream': url},
            ],
          },
    ],
  };

  List<Map<String, dynamic>> get _listedProjects => situation == 'host' ? _hostProjects : _everyProject;

  List<Map<String, dynamic>> get _hostProjects => <Map<String, dynamic>>[
    <String, dynamic>{
      'name': 'checkout',
      'securityClass': 'guarded',
      'file': '/srv/checkout/project.yml',
      'mirror': '',
      'prepared': false,
      'preparedState': 'ABSENT',
      'behind': 0,
      'behindMeasured': '',
      'behindReason': 'NEVER_CHECKED',
      'behindDetail': '',
      'pending': _waiting.length,
      'tasks': tasks.length,
      'running': tasks.where((task) => task['running'] == true).length,
    },
  ];

  List<Map<String, dynamic>> get _everyProject => <Map<String, dynamic>>[
    <String, dynamic>{
      'name': 'checkout',
      'securityClass': 'guarded',
      'file': '/srv/checkout/project.yml',
      'mirror': '/srv/checkout/.porelo/mirror',
      'services': <Map<String, dynamic>>[
        for (final service in <String>['git', 'review'])
          <String, dynamic>{
            'service': service,
            'instance': <String, dynamic>{
              'adapter': 'forgejo',
              'address': 'https://code.example.org/',
              'path': 'acme/',
            },
          },
        <String, dynamic>{
          'service': 'build',
          'instance': <String, dynamic>{'adapter': 'jenkins', 'address': 'https://ci.example.org/'},
        },
      ],
      'prepared': true,
      'preparedState': 'READY',
      'behind': 3,
      'behindMeasured': DateTime.now().toUtc().subtract(const Duration(minutes: 20)).toIso8601String(),
      'behindReason': 'MEASURED',
      'behindDetail': '',
      'pending': _waiting.length,
      'tasks': tasks.where((task) => task['project'] == 'checkout').length,
      'running': tasks.where((task) => task['project'] == 'checkout' && task['running'] == true).length,
      // A host of the project, carrying its repository on its forge: the window watches its pull requests.
      if (situation == 'pull-request')
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'checkout',
            'own': true,
            'upstream': 'http://127.0.0.1:3001/checkout/checkout.git',
            'carriedHere': true,
          },
        ],
      // A host of the project whose approved main is ahead of central until it is brought there.
      if (situation == 'central-ahead')
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'checkout', 'own': true, 'upstream': '/srv/checkout'},
          <String, dynamic>{
            'name': 'payments-api',
            'own': false,
            'upstream': 'http://127.0.0.1:3001/checkout/payments-api.git',
            'carriedHere': true,
            'central': _centralAhead == 0 ? 'up-to-date' : 'ahead',
            'ahead': _centralAhead,
            'aheadMeasured': _centralMeasured.toUtc().toIso8601String(),
          },
        ],
    },
    <String, dynamic>{
      'name': 'billing',
      'securityClass': 'offline',
      'file': '/srv/billing/project.yml',
      'mirror': '',
      'prepared': true,
      'preparedState': 'STALE',
      'behind': 0,
      'behindMeasured': '',
      // An offline project reaches nothing, so nothing was tried. Distinct from zero.
      'behindReason': 'OFFLINE',
      'behindDetail': '',
      'pending': 0,
      'tasks': tasks.where((task) => task['project'] == 'billing').length,
      'running': tasks.where((task) => task['project'] == 'billing' && task['running'] == true).length,
    },
    <String, dynamic>{
      'name': 'never-run',
      'securityClass': '',
      'file': '/srv/never-run/project.yml',
      'mirror': '',
      // Nothing has run here, so no image was ever built.
      'prepared': false,
      'preparedState': 'ABSENT',
      'behind': 0,
      'behindMeasured': '',
      'behindReason': 'NEVER_CHECKED',
      'behindDetail': '',
      'pending': 0,
      'tasks': 0,
      'running': 0,
    },
    <String, dynamic>{
      'name': 'moved-away',
      'securityClass': 'guarded',
      'file': '',
      'mirror': '/srv/moved/.porelo/mirror',
      'prepared': true,
      'preparedState': 'UNKNOWN',
      'behind': 0,
      'behindMeasured': DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String(),
      'behindReason': 'FAILED',
      'behindDetail': 'the upstream refused the connection',
      'pending': 1,
      'tasks': tasks.where((task) => task['project'] == 'moved-away').length,
      'running': tasks.where((task) => task['project'] == 'moved-away' && task['running'] == true).length,
    },
  ];

  /// Which logs a task has. A task that was purged has none, and that is a normal answer.
  Map<String, dynamic> _logs(Map<String, dynamic> parameters) => <String, dynamic>{
    'logs': <Map<String, dynamic>>[
      for (final name in <String>{
        ...logs,
        for (final key in _logOutputs.keys)
          if (key.$1 == parameters['task']) key.$2,
      })
        <String, dynamic>{
          'name': name,
          'bytes': _sizes[name] ?? 182_311,
          'at': '2026-09-07T14:12:00Z',
          // Absent for the two whose names say what they are, which is the case the interface
          // has to render as nothing rather than as a blank line.
          if (_what[name] != null) 'what': _what[name],
        },
    ],
  };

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

  _MockOutput _logOutput(Map<String, dynamic> parameters) {
    final task = parameters['task'] as String;
    final log = parameters['log'] as String;
    if (!logs.contains(log) && !_logOutputs.containsKey((task, log))) _noSuchLog(parameters);
    return _logOutputs.putIfAbsent((task, log), () => _MockOutput('output-${_nextOutput++}', _logLines(log)));
  }

  Never _noSuchLog(Map<String, dynamic> parameters) => throw MockRefusal(
    'org.fuin.porelo.Tasks1.NoSuchLog',
    <String, dynamic>{'task': parameters['task'], 'log': parameters['log'] ?? ''},
  );

  void _requireOf(Map<String, dynamic> parameters) {
    if (parameters['of'] is! String) {
      throw const MockRefusal('org.fuin.porelo.Tasks1.InvalidParameter', <String, dynamic>{'parameter': 'of'});
    }
  }

  Map<String, dynamic> _logBefore(Map<String, dynamic> parameters) {
    _requireOf(parameters);
    return _before(_logOutput(parameters), parameters);
  }

  Map<String, dynamic> _screen(Map<String, dynamic> parameters) {
    final task = parameters['task'];
    final output = _recordings[task];
    final last = parameters['last'] as int? ?? 1000;
    return <String, dynamic>{
      'lines': output == null
          ? <String>[]
          : output.lines.sublist(output.lines.length > last ? output.lines.length - last : 0),
      'live': tasks.any((each) => each['name'] == task && each['running'] == true && each['mode'] == 'SHELL'),
      if (output != null) 'end': output.end,
      'of': output?.of ?? '',
    };
  }

  Map<String, dynamic> _screenBefore(Map<String, dynamic> parameters) {
    _requireOf(parameters);
    final output = _recordings[parameters['task']];
    if (output == null) _noSuchLog(parameters);
    return _before(output, parameters);
  }

  Map<String, dynamic> _before(_MockOutput output, Map<String, dynamic> parameters) {
    if (parameters['of'] != output.of) _noSuchLog(parameters);
    final before = parameters['before'];
    final count = parameters['lines'];
    if (before is int && before > output.end) _noSuchLog(parameters);
    final end = before == output.end ? output.lines.length : output.starts.indexOf(before is int ? before : -1);
    if (end < 0 || count is! int || count < 1 || count > 1000) {
      throw const MockRefusal('org.fuin.porelo.Tasks1.InvalidParameter', <String, dynamic>{'parameter': 'before'});
    }
    final first = end > count ? end - count : 0;
    return <String, dynamic>{
      'lines': output.lines.sublist(first, end),
      'offset': first < output.starts.length ? output.starts[first] : 0,
      'atStart': first == 0,
    };
  }

  Stream<Map<String, dynamic>> _tail(Map<String, dynamic> parameters) async* {
    final output = _logOutput(parameters);
    final last = parameters['last'] as int?;
    final first = last != null && last < output.lines.length ? output.lines.length - last : 0;
    if (output.lines.isEmpty) {
      yield <String, dynamic>{'lines': <String>[], 'offset': 0, 'of': output.of};
    }
    for (var at = first; at < output.lines.length; at++) {
      if (pace > Duration.zero) await Future<void>.delayed(pace);
      yield <String, dynamic>{
        'lines': <String>[output.lines[at]],
        'offset': output.starts[at],
        'of': output.of,
      };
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
  List<Map<String, dynamic>> get _listing => <Map<String, dynamic>>[
    for (final task in tasks)
      <String, dynamic>{
        'startAction': task['running'] == true
            ? 'RUNNING'
            : situation == 'vault-locked'
            ? 'NEEDS_VAULT'
            : 'RESUME',
        'startDetail': '',
        'phase': '',
        'run': '${task['name']}-run-1',
        'handInLimit': handInLimit,
        'files': <Map<String, dynamic>>[],
        // No forge follows this machine's work, which is a state, not an older machine.
        'builds': <Map<String, dynamic>>[],
        'buildReader': '',
        'buildProblem': '',
        // A task reports nothing until a test says it does.
        'reports': 0,
        ...task,
      },
  ];

  /// The bytes one file handed to a task may have, as a project's `limits.hand_in` sets it.
  int handInLimit = 64 * 1024 * 1024;

  final Map<String, ({int bytes, String sha256, List<int> got})> _incoming =
      <String, ({int bytes, String sha256, List<int> got})>{};

  final Map<String, List<Map<String, dynamic>>> _handInRecord = <String, List<Map<String, dynamic>>>{};

  /// Keeps one part of a file handed to a running task, and places the file once it is whole and
  /// its SHA-256 matches, as the machine does.
  Map<String, dynamic> _handIn(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final file = parameters['name'] as String? ?? '';
    final bytes = parameters['bytes'] as int? ?? 0;
    final sha256 = parameters['sha256'] as String? ?? '';
    final offset = parameters['offset'] as int? ?? 0;
    final task = _runningOrRefused(name);
    if (file.isEmpty || file.contains('/') || file.startsWith('.')) {
      throw MockRefusal('org.fuin.porelo.Tasks1.FileNameRefused', <String, dynamic>{
        'name': file,
        'reason': 'not a plain file name',
      });
    }
    if (bytes > handInLimit) {
      throw MockRefusal('org.fuin.porelo.Tasks1.FileTooLarge', <String, dynamic>{'bytes': bytes, 'limit': handInLimit});
    }
    final key = '$name/$file';
    var coming = _incoming[key];
    if (coming != null && (coming.bytes != bytes || coming.sha256 != sha256)) {
      throw MockRefusal('org.fuin.porelo.Tasks1.HandInInProgress', <String, dynamic>{
        'name': file,
        'received': coming.got.length,
        'bytes': coming.bytes,
      });
    }
    coming ??= _incoming[key] = (bytes: bytes, sha256: sha256, got: <int>[]);
    if (offset != coming.got.length) {
      throw MockRefusal('org.fuin.porelo.Tasks1.PartOutOfOrder', <String, dynamic>{
        'name': file,
        'received': coming.got.length,
      });
    }
    coming.got.addAll(base64.decode(parameters['part'] as String? ?? ''));
    if (coming.got.length < bytes) return <String, dynamic>{'received': coming.got.length};
    _incoming.remove(key);
    final actual = crypto.sha256.convert(coming.got).toString();
    if (coming.got.length != bytes || actual != sha256) {
      throw MockRefusal('org.fuin.porelo.Tasks1.FileDiffers', <String, dynamic>{'expected': sha256, 'actual': actual});
    }
    final placed = <String, dynamic>{
      'name': file,
      'bytes': bytes,
      'sha256': sha256,
      'at': DateTime.now().toUtc().toIso8601String(),
      'by': 'somebody',
      'run': '$name-run-1',
    };
    final before = _filesOf(task);
    _putFiles(name, <Map<String, dynamic>>[
      for (final each in before)
        if (each['name'] != file) each,
      placed,
    ]);
    (_handInRecord[name] ??= <Map<String, dynamic>>[]).add(<String, dynamic>{
      'event': before.any((each) => each['name'] == file) ? 'replaced' : 'given',
      'file': placed,
    });
    return <String, dynamic>{'received': bytes, 'file': placed};
  }

  /// Takes a handed-in file out of a running task again.
  Map<String, dynamic> _takeBack(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final file = parameters['name'] as String? ?? '';
    final files = _filesOf(_runningOrRefused(name));
    final taken = files.where((each) => each['name'] == file).firstOrNull;
    if (taken == null) {
      throw MockRefusal('org.fuin.porelo.Tasks1.NoSuchFile', <String, dynamic>{'task': name, 'name': file});
    }
    _putFiles(name, <Map<String, dynamic>>[
      for (final each in files)
        if (each['name'] != file) each,
    ]);
    (_handInRecord[name] ??= <Map<String, dynamic>>[]).add(<String, dynamic>{'event': 'taken back', 'file': taken});
    return <String, dynamic>{'file': taken};
  }

  /// The record under a task's name, also after the task is gone.
  Map<String, dynamic> _handIns(Map<String, dynamic> parameters) => <String, dynamic>{
    'record': _handInRecord[parameters['task'] as String? ?? ''] ?? <Map<String, dynamic>>[],
  };

  /// Brings a task up to its source, as Porelo does: an offline task has no gate to bring up, and
  /// the stand-in's gate never moves, so any other task, an online one included, is up to date.
  Map<String, dynamic> _refreshTask(Map<String, dynamic> parameters) {
    final name = parameters['task'] as String? ?? '';
    final task = tasks.where((each) => each['name'] == name).firstOrNull;
    if (task == null) {
      throw MockRefusal('org.fuin.porelo.Tasks1.NoSuchTask', <String, dynamic>{'task': name});
    }
    return <String, dynamic>{
      'outcome': task['securityClass'] == 'offline' ? 'NOT_GATED' : 'UNCHANGED',
      'moved': <String, String>{},
      'detail': '',
      'told': false,
    };
  }

  Map<String, dynamic> _runningOrRefused(String name) {
    final task = tasks.where((each) => each['name'] == name).firstOrNull;
    if (task == null) {
      throw MockRefusal('org.fuin.porelo.Tasks1.NoSuchTask', <String, dynamic>{'task': name});
    }
    if (task['running'] != true) {
      throw MockRefusal('org.fuin.porelo.Tasks1.NotRunning', <String, dynamic>{'task': name});
    }
    return task;
  }

  static List<Map<String, dynamic>> _filesOf(Map<String, dynamic> task) => task['files'] is List
      ? (task['files'] as List).whereType<Map<String, dynamic>>().toList()
      : <Map<String, dynamic>>[];

  void _putFiles(String name, List<Map<String, dynamic>> files) {
    tasks = <Map<String, dynamic>>[
      for (final each in tasks)
        if (each['name'] == name) <String, dynamic>{...each, 'files': files} else each,
    ];
    _changes.add(_snapshot);
  }

  /// Stops a task and keeps it: its container is its workspace.
  Map<String, dynamic> _stop(Map<String, dynamic> parameters) {
    final name = parameters['task'];
    final running = tasks.any((task) => task['name'] == name && task['running'] == true);
    if (running) {
      tasks = <Map<String, dynamic>>[
        for (final task in tasks)
          task['name'] != name
              ? task
              : <String, dynamic>{
                  ...task,
                  'running': false,
                  'state': 'Exited (143) 0 seconds ago',
                  'activity': 'DEAD',
                  'helpers': 0,
                },
      ];
      _changes.add(_snapshot);
    }
    return <String, dynamic>{
      'outcome': situation == 'newer-outcome'
          ? 'QUARANTINED'
          : running
          ? 'STOPPED'
          : 'NOTHING_TO_STOP',
      'helpers': running ? 2 : 0,
      // A count, as the daemon's Stop answers it; a stopped task's own Panic lists their names.
      'surviving': 0,
    };
  }

  /// Removes a task, or refuses rather than destroys.
  Map<String, dynamic> _remove(Map<String, dynamic> parameters) {
    final name = parameters['task'];
    final force = parameters['force'] == true;
    final rescue = parameters['rescue'] == true;
    final running = tasks.any((task) => task['name'] == name && task['running'] == true);
    final held = switch (situation) {
      'holds-work' => 'HOLDS_WORK',
      'nothing-knows' => 'NOTHING_KNOWS',
      _ => null,
    };
    // The daemon's order: held work first, while the container is up to rescue from; rescue needs
    // it up; and "still running" only for a task that holds nothing.
    final refusal = force
        ? null
        : rescue
        ? (running ? null : 'RESCUE_NEEDS_IT_RUNNING')
        : held ?? (running ? 'STILL_RUNNING' : null);
    if (refusal != null) {
      return <String, dynamic>{
        'outcome': refusal,
        'work': refusal == 'HOLDS_WORK' ? '2 commits on refs/heads/fix-rounding' : '',
        'rescuedRef': '',
        'removed': false,
        'discarded': 0,
      };
    }
    tasks = tasks.where((task) => task['name'] != name).toList();
    // Its reports go with it: a later task under its name starts at none.
    _reported.remove(name);
    _changes.add(_snapshot);
    return <String, dynamic>{
      'outcome': situation == 'newer-outcome' ? 'QUARANTINED' : 'REMOVED',
      'work': '',
      'rescuedRef': rescue ? 'refs/porelo/rescued/$name' : '',
      'removed': true,
      // Counted only when it was removed, and nothing else ever records that any of it existed.
      'discarded': 3 * 1024 * 1024,
    };
  }

  /// Starts a listed task again: refused while it runs or while the vault is locked.
  Map<String, dynamic> _startAgain(String name) {
    final running = tasks.any((task) => task['name'] == name && task['running'] == true);
    if (running) return <String, dynamic>{'action': 'RUNNING'};
    if (situation == 'vault-locked') {
      return <String, dynamic>{'action': 'NEEDS_VAULT'};
    }
    tasks = <Map<String, dynamic>>[
      for (final task in tasks)
        task['name'] != name
            ? task
            : <String, dynamic>{...task, 'running': true, 'state': 'Up 1 second', 'activity': 'WORKING', 'helpers': 1},
    ];
    _changes.add(_snapshot);
    return <String, dynamic>{
      'action': 'RESUME',
      'container': name,
      'exitCode': 0,
      'helpersStarted': 1,
      // Fewer started than recorded on purpose: a partial start is worth seeing said out loud.
      'helpersRecorded': 2,
      'problems': <String>['gate helper did not come back'],
      'imageDrift': 'the image was rebuilt 20 minutes ago',
    };
  }

  /// Builds a project's image without starting anything.
  ///
  /// **Streamed, because a build takes minutes** and showing nothing for that long is
  /// indistinguishable from having hung. The depth decides how much of it runs — which is the
  /// whole reason three depths exist rather than one button.
  Stream<Map<String, dynamic>> _prepare(Map<String, dynamic> parameters) async* {
    final depth = parameters['rebuild'] as String? ?? 'CACHED';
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
      yield <String, dynamic>{'line': line};
    }
    await Future<void>.delayed(const Duration(milliseconds: 350));
    yield <String, dynamic>{
      'outcome': 'PREPARED',
      'image': 'porelo/${parameters['project']}:latest',
      // Read back rather than echoed blindly: a depth this daemon did not recognize has to be
      // visible instead of silently defaulted.
      'rebuild': depth,
      'output': <String>[],
      'detail': '',
    };
  }

  /// Brings a container up, and — when a prompt is given — runs the agent in it.
  ///
  /// The two are different lengths of call, which is the whole point of the change that added
  /// `prompt`: without one this ends when the container is up, with one it lasts as long as the
  /// run and the agent's own output arrives as it is produced.
  Stream<Map<String, dynamic>> _launch(Map<String, dynamic> parameters) async* {
    if (situation == 'start-waits') {
      final waiting = Completer<void>();
      _waitingStart = waiting;
      if (parameters['steps'] == true) {
        for (final (name, text) in <(String, String)>[
          ('SOURCE', 'Reading the source'),
          ('CHECKS', 'Checking the repository'),
          ('CREDENTIALS', 'Reading credentials'),
        ]) {
          yield _startStep(name, 'DONE', text);
        }
        yield _startStep('CONVERSATION', 'WAITING', 'Preparing the conversation', waitingOn: "the room's homeserver");
      } else {
        yield <String, dynamic>{'line': 'Preparing the conversation'};
      }
      await waiting.future;
      const cause = 'Error: I/O error: Resource temporarily unavailable (os error 11)';
      if (parameters['steps'] == true) {
        yield _startStep('CONVERSATION', 'FAILED', 'Preparing the conversation', cause: cause);
      } else {
        yield <String, dynamic>{'line': cause};
      }
      if (identical(_waitingStart, waiting)) _waitingStart = null;
      yield <String, dynamic>{'exitCode': 69};
      return;
    }
    // A listed task is started again rather than built beside itself: same project, same name.
    final existing = tasks
        .where((task) => task['task'] == parameters['task'] && parameters['project'] == task['project'])
        .map((task) => task['name'] as String)
        .firstOrNull;
    if (existing != null) {
      yield _startAgain(existing);
      return;
    }
    // As Porelo does: an upstream it cannot read, with no mirror to start from, refuses before anything.
    if (situation == 'upstream-unreadable') {
      throw MockRefusal('org.fuin.porelo.Tasks1.UpstreamUnreadable', <String, dynamic>{
        'cause': 'KEY_REFUSED',
        'detail': _refusedKey,
        'fix': _keyFix,
      });
    }
    // As Porelo does: a task whose earlier work still waits at the gate is not started beside it.
    final waits = _waiting[parameters['task']];
    if (waits != null) {
      throw MockRefusal('org.fuin.porelo.Tasks1.EarlierWorkWaits', <String, dynamic>{
        'task': parameters['task'],
        'commit': waits['commit'],
        'subject': waits['subject'],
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
    final failing = situation == 'failing-start';
    final prompt = parameters['prompt'] as String? ?? '';
    // The backend's own rule, not this one's: a prompt means UNATTENDED unless something else was
    // asked for, and nothing without a prompt is unattended.
    final mode = parameters['mode'] as String? ?? (prompt.isEmpty ? 'SHELL' : 'UNATTENDED');

    for (final step in steps) {
      if (pace > Duration.zero) await Future<void>.delayed(pace);
      yield <String, dynamic>{'line': step};
    }
    if (parameters['steps'] == true) {
      yield _startStep(
        'IMAGE',
        failing ? 'FAILED' : 'DONE',
        'Building the image',
        cause: failing ? 'could not reach the registry' : '',
      );
    }
    if (failing) {
      yield <String, dynamic>{'line': 'could not reach the registry'};
    }
    if (failing || prompt.isEmpty) {
      yield <String, dynamic>{'container': 'porelo-checkout-shell', 'exitCode': failing ? 1 : 0};
      return;
    }

    // No agent installed is a refusal, not a failed run: nothing ran and there is no log.
    if (situation == 'no-agent') {
      if (parameters['steps'] == true) {
        yield _startStep('AGENT', 'FAILED', 'Starting the agent', cause: 'No agent is installed.');
      }
      yield <String, dynamic>{'container': '', 'exitCode': 69};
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
      yield <String, dynamic>{'line': line};
    }

    final project = (parameters['project'] as String? ?? '').contains('billing') ? 'billing' : 'checkout';
    // A name given to Start in a shape porelod gives this project's containers, new or from before, is that container's,
    // as porelod takes it; any other is a task's own name, even one that begins `porelo-`, and gets the container name
    // porelod gives a new task.
    final given = parameters['task'] as String? ?? 'run';
    final container = _taskIn(given, project) != given ? given : _newPrefix(project) + given;
    if (situation == 'out-of-time') {
      // Killed by its own limit. The log is kept, which is why the lines above still stand.
      yield <String, dynamic>{'container': container, 'exitCode': 124};
      return;
    }

    // The run is listed afterwards, carrying what it was asked to do — which is what continuing
    // it with a new prompt reads back.
    tasks = <Map<String, dynamic>>[
      ...tasks,
      <String, dynamic>{
        ..._task(
          container,
          project,
          running: false,
          helpers: 0,
          activity: 'DEAD',
          mode: mode,
          agent: parameters['agent'] as String? ?? 'an-agent',
          prompt: prompt,
        ),
        ..._partsRecorded(parameters, given),
      },
    ];
    _changes.add(_snapshot);
    yield <String, dynamic>{'container': container, 'exitCode': 0};
  }

  /// The parts of a start as Porelo records them on the task's row, each written out: the kind of workspace, and
  /// the defaults of what the start left out.
  static Map<String, dynamic> _partsRecorded(Map<String, dynamic> parameters, String task) {
    final place = parameters['place'];
    final push = place is Map ? place['gatePush'] : null;
    final foreign = (push is Map && push['name'] != task) || (place is Map && place['pullRequest'] is String);
    final workspace = parameters['noGate'] == true
        ? 'none'
        : parameters['allRepositories'] == true
        ? 'allRepositories'
        : parameters['readOnly'] == true
        ? 'readOnly'
        : foreign
        ? 'foreign'
        : 'own';
    final gated = workspace == 'own' || workspace == 'foreign';
    return <String, dynamic>{
      'workspace': workspace,
      // As Porelo does: only own work has a default set; any other kind without rights named holds none.
      'rights': parameters['rights'] ?? (workspace == 'own' ? const <String>['push', 'reply'] : const <String>[]),
      'readLanded': parameters['readLanded'] ?? const <String>[],
      'projectServices': parameters['projectServices'] ?? workspace != 'foreign',
      if (gated && place is Map)
        'place': place
      else if (workspace == 'own')
        'place': <String, dynamic>{
          'gatePush': <String, dynamic>{'name': task},
        },
    };
  }

  static Map<String, dynamic> _startStep(
    String step,
    String state,
    String text, {
    String waitingOn = '',
    String cause = '',
  }) => <String, dynamic>{
    'step': <String, dynamic>{'step': step, 'state': state, 'text': text, 'waitingOn': waitingOn, 'cause': cause},
  };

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

  static List<Map<String, dynamic>> _aMachineWithWorkOnIt() => <Map<String, dynamic>>[
    // One of each: telling the states apart is the point, and a machine with only
    // working tasks on it proves nothing.
    _task('porelo-checkout-shell', 'checkout', activity: 'WAITING', waitingFor: 'api.example.test:443', minutesAgo: 6),
    // Its own ref is waiting at the gate, which is what `waiting` says and what nothing
    // could be joined to work out.
    _task('porelo-checkout-migrate', 'checkout', running: false, helpers: 0, waiting: 1),
    _task(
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
    _task('porelo-billing-audit', 'billing', helpers: 0, activity: 'UNKNOWN', mode: 'AGENT', clearance: 'off'),
    // Attached agents that declare their rest: the machine reads it from their screens, so neither is a guess.
    _task('porelo-billing-pairing', 'billing', activity: 'AT_REST', mode: 'AGENT', minutesAgo: 12),
    <String, dynamic>{
      ..._task('porelo-checkout-pairing', 'checkout', activity: 'WORKING', mode: 'AGENT', minutesAgo: 3),
      'conversation': _planChat,
    },
    // A failed run is no longer swept away: a non-zero exit stops the container and leaves it
    // in place, workspace and logs intact, because the run worth looking at is the one that
    // went wrong. So a list has more exited tasks on it than it used to.
    _task('porelo-checkout-tests', 'checkout', running: false, helpers: 0),
    // Running, in a project whose file nothing can find any more. Widening its run works and
    // writing to its project does not, which is the one outcome most likely to be read as a
    // failure when it is not.
    _task('porelo-moved-work', 'moved-away'),
  ];

  static Map<String, dynamic> _task(
    String name,
    String project, {
    bool running = true,
    int helpers = 2,
    String securityClass = 'guarded',
    String activity = 'WORKING',
    String waitingFor = '',
    String mode = 'UNATTENDED',
    String agent = 'an-agent',
    int minutesAgo = 4,
    String clearance = 'prompt',
    String? prompt,
    int waiting = 0,
  }) => <String, dynamic>{
    'name': name,
    // porelod's naming rule, played here; a client never derives this.
    'task': _taskIn(name, project),
    'label': '',
    'project': project,
    'securityClass': securityClass,
    'state': running ? 'Up $minutesAgo minutes' : 'Exited (1) 12 minutes ago',
    'running': running,
    'helpers': helpers,
    'agent': agent,
    'mode': mode,
    'prompt': prompt ?? (mode == 'UNATTENDED' ? 'Fix the rounding in Money.pennies and add a test for it' : ''),
    // The ref carries the *task* name, not the container's.
    'branch': 'refs/porelo/incoming/${_taskIn(name, project)}',
    'forgeBranch': 'porelo/${_taskIn(name, project)}',
    'since': DateTime.now().toUtc().subtract(Duration(minutes: minutesAgo)).toIso8601String(),
    'activity': running ? activity : 'DEAD',
    'waitingFor': waitingFor,
    'clearance': clearance,
    'waiting': waiting,
  };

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
