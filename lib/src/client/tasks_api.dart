import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../wire/limit_factors.dart';
import '../wire/varlink_exception.dart';
import 'contract_capabilities.dart';
import 'models.dart';
import 'porelo_session.dart';
import 'refusals.dart';
import 'sources_api.dart';
import 'start_progress.dart';

/// What one machine has to run agents with: the ones it can use, the ones it cannot, and the ones
/// it will never reach.
///
/// Named rather than positional, because three lists of different things in a row is three
/// positions somebody has to remember at every call site.
typedef AgentsOnTheMachine = ({List<Agent> agents, Map<String, String> failures, List<ShadowedAgent> shadowed});

/// What a machine runs: its tasks, projects, agents, logs, backups and what it knows about itself.
///
/// Every call goes over the one [PoreloSession] it was given, and none opens a session of its own.
class TasksApi {
  /// Constructor taking the session its calls go over, and the contract capabilities start asks of it.
  TasksApi(this._session, this._capabilities);

  final PoreloSession _session;
  final ContractCapabilities _capabilities;

  /// Every task on the machine, running or stopped.
  Future<List<Task>> tasks() async => _tasksOf(await _session.call('List'));

  /// Every task on the machine with what it said of the holds on its unattended starts.
  Future<TaskListing> listing() async => _listingOf(await _session.call('List'));

  /// [listing], again whenever it changes; a hold set or lifted is a change.
  Stream<TaskListing> watchListing() => _session.callMore('Watch').map(_listingOf);

  /// Lets the hold [kind]/[id] go, as the person's Go on; answers the unattended tasks put on the come-back list.
  ///
  /// Throws a [LiftRefused] where the machine refused it, and [FeatureNotSupported] where it has no such call.
  Future<List<String>> liftStartsHold(String kind, String id) async {
    try {
      final reply = await _session.call('LiftStartsHold', <String, dynamic>{'kind': kind, 'id': id});
      final listed = reply['listed'];
      return listed is List ? listed.whereType<String>().toList() : const [];
    } on VarlinkException catch (error) {
      if (const {'NotHeld', 'NotLiftable', 'NotAllowed'}.contains(error.simpleName)) {
        throw LiftRefused(error.simpleName, kind, id);
      }
      rethrow;
    }
  }

  /// Has the machine's stock for [purpose] in [project] hold [count] unused keys until [until] whose own release covers
  /// [release], making those it lacks; answers the keys lacking a certificate. Throws a [StockVaultLocked] while the
  /// machine's vault is locked.
  Future<KeyStockAnswer> keyStock(
    String project,
    String purpose,
    int count,
    DateTime until, {
    required StockRelease release,
  }) async {
    try {
      return KeyStockAnswer.from(
        await _session.call('KeyStock', <String, dynamic>{
          'project': project,
          'purpose': purpose,
          'count': count,
          'until': until.toUtc().toIso8601String(),
          'release': release.toWire(),
        }),
      );
    } on VarlinkException catch (error) {
      if (error.simpleName == 'VaultLocked') throw const StockVaultLocked();
      rethrow;
    }
  }

  /// Hands the stock of [purpose] in [project] the [certificates] of the keys [keyStock] wanted; answers how many
  /// certified keys are left. Throws a [StockCertificateRefused] naming a key whose certificate was refused, and a
  /// [StockVaultLocked] while the machine's vault is locked.
  Future<int> certifyStock(String project, String purpose, List<String> certificates) async {
    try {
      final reply = await _session.call('CertifyStock', <String, dynamic>{
        'project': project,
        'purpose': purpose,
        'certificates': certificates,
      });
      final left = reply['left'];
      if (left is! int) throw const FormatException('CertifyStock answered without its count left.');
      return left;
    } on VarlinkException catch (error) {
      if (error.simpleName == 'VaultLocked') throw const StockVaultLocked();
      if (error.simpleName == 'StockCertificateRefused') {
        throw StockCertificateRefused('${error.parameters['name'] ?? ''}', '${error.parameters['reason'] ?? ''}');
      }
      rethrow;
    }
  }

  /// The task list, again whenever it changes.
  ///
  /// Only on change, and the age in [Task.state] does not count as one - it moves on its own, and
  /// a view redrawing for it would redraw every second forever.
  Stream<List<Task>> watchTasks() => _session.callMore('Watch').map(_tasksOf);

  /// Agent binaries installed on the machine.
  ///
  /// The second value is what could not be asked, by file name. An agent that fails to describe
  /// itself is installed and unusable, and leaving it out would read as absent.
  Future<AgentsOnTheMachine> agents() async {
    final reply = await _session.call('Agents');
    final found = reply['agents'];
    final failures = reply['failures'];
    final shadowed = reply['shadowed'];
    return (
      // One entry per name: they are keyed by name on the daemon side, and a copy that loses to
      // another is resolved away before this list is built rather than marked in it.
      agents: found is List ? found.whereType<Map<String, dynamic>>().map(Agent.from).toList() : <Agent>[],
      failures: failures is Map ? failures.map((key, value) => MapEntry('$key', '$value')) : <String, String>{},
      shadowed: shadowed is List
          ? shadowed.whereType<Map<String, dynamic>>().map(ShadowedAgent.from).toList()
          : <ShadowedAgent>[],
    );
  }

  /// The models [provider] offers this machine, for [agent] where the provider is that agent's own sign-in.
  Future<OfferedModels> models(String provider, {String? agent}) async {
    final reply = await _session.call('Models', <String, dynamic>{'provider': provider, 'agent': ?agent});
    final models = reply['models'];
    return (
      models: models is List
          ? models.whereType<Map<String, dynamic>>().map(OfferedModel.from).where((each) => each.id.isNotEmpty).toList()
          : <OfferedModel>[],
      from: reply['from'] is String ? reply['from']! as String : 'none',
    );
  }

  /// The model a start on [project] (and [repository], where named) would run on for each provider this machine
  /// knows, when the start names none.
  Future<List<ProviderModel>> providerModels(String project, {String? repository}) async => ProviderModel.allIn(
    await _session.call('ProviderModels', <String, dynamic>{'project': project, 'repository': ?repository}),
  );

  /// The adapters this machine has, each as its describe answered, with the instances its project files name.
  Future<List<AdapterInfo>> adapters() async =>
      AdapterInfo.allIn(await _session.call('Adapters', const <String, dynamic>{}));

  /// Records the one key of [host] a person confirmed, and only if the host still offers it.
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint) async => HostKeyTrusted.from(
    await _session.call('TrustHostKey', <String, dynamic>{'host': host, 'fingerprint': fingerprint}),
  );

  /// Allows what [repository]'s `porelo.yml` sets in `default`, and only the text [hash] names, as `CanStart` showed it.
  Future<SettingsAllowed> allowSettings(String repository, String hash) async => SettingsAllowed.from(
    await _session.call('AllowSettings', <String, dynamic>{'repository': repository, 'hash': hash}),
  );

  /// Starts a task, streaming the build as it happens.
  ///
  /// The task outlives this call: canceling the stream stops the reporting, never the launch.
  /// Building an image takes minutes, so an interface must show these lines rather than nothing.
  ///
  /// **Giving a [prompt] makes this call run the agent**, not merely bring the container up. It
  /// then lasts as long as the run — minutes, sometimes tens of them — which is why `Start`
  /// streams and why nothing here puts a deadline on it. A deadline would not stop the agent
  /// anyway: the run carries on in the container and the caller has only stopped watching, which
  /// is a different thing to tell somebody than "canceled".
  ///
  /// What arrives is the **raw log**, the same text `Tail` serves for `task.log`. The formatted
  /// view an agent can produce is made in the CLI process and is not on the wire.
  ///
  /// [mode] is genuinely optional and **the backend's default depends on the prompt** —
  /// `UNATTENDED` when one is given, `SHELL` otherwise — so nothing is restated here. What must
  /// never be sent is `SHELL` together with a prompt: it is accepted and recorded, and it says a
  /// person is driving a run nobody is attached to.
  ///
  /// Without a prompt nothing changed: the container comes up and the call returns.
  Stream<StartProgress> start({
    String? task,
    String? project,
    String? agent,
    String? provider,
    String? credentialType,
    int? tokenHours,
    String? upstream,
    bool? noGate,
    bool? dryRun,
    String? clearance,
    bool? rm,
    bool? now,
    Mode? mode,
    String? prompt,
    String? model,
    int? maxTurns,
    int? minutes,
    String? repository,
    Map<String, String>? credentials,
    String? from,
    bool certify = false,
    bool? allRepositories,
    String? result,
    String? callerKey,
    bool? readOnly,
    Map<String, String>? given,
    TrackedWork? work,
    Map<String, Object?>? place,
    List<String>? rights,
    List<String>? readLanded,
    bool? projectServices,
    List<ChosenSource>? sources,
    NewCheckout? checkout,
  }) async* {
    await _sayWhereSourcesAreNotTaken('Start', sources, checkout, repository ?? from, _capabilities.startDeclares);
    // Never dropped where the machine lacks them: without its rights a start would take the machine's default
    // set, and without its place, account or services it would be another start than the one ordered.
    for (final (input, named) in <(String, bool)>[
      ('rights', rights != null),
      // Named only by an order here: left out by a machine that takes none, the task would get a gate.
      ('noGate', noGate != null && rights != null),
      ('place', place != null),
      ('readLanded', readLanded != null),
      ('projectServices', projectServices != null),
    ]) {
      if (named && !await _capabilities.startDeclares(input)) throw FeatureNotSupported('Start($input)');
    }
    // Never dropped where the machine lacks them: without them the start would be an ordinary one, a repository
    // writable, where every repository read only and a file handed back were asked.
    if (allRepositories != null && !await _capabilities.startDeclares('allRepositories')) {
      throw const FeatureNotSupported('Start(allRepositories)');
    }
    if (result != null && !await _capabilities.startDeclares('result')) {
      throw const FeatureNotSupported('Start(result)');
    }
    // Without it a task that hands back a result would get its repository writable and a gate; without them it would not read the
    // issues as its order holds them now.
    if (readOnly != null && !await _capabilities.startDeclares('readOnly')) {
      throw const FeatureNotSupported('Start(readOnly)');
    }
    if (given != null && !await _capabilities.startDeclares('given')) {
      throw const FeatureNotSupported('Start(given)');
    }
    // Without it a stage of a project kept in a tracker would work on nothing it can name.
    if (work != null && !await _capabilities.startDeclares('work')) {
      throw const FeatureNotSupported('Start(work)');
    }
    // Only what the caller named is sent, so the backend's own defaults stay the only defaults.
    // Restating them here would be a second place for them to drift.
    final parameters = <String, dynamic>{
      'task': ?task,
      'project': ?project,
      'agent': ?agent,
      'provider': ?provider,
      'credentialType': ?credentialType,
      'tokenHours': ?tokenHours,
      'upstream': ?upstream,
      'noGate': ?noGate,
      'dryRun': ?dryRun,
      'clearance': ?clearance,
      'rm': ?rm,
      // Answers once the task exists, without waiting for its image to be built.
      'now': ?now,
      'mode': ?mode?.name,
      'prompt': ?prompt,
      'model': ?model,
      'maxTurns': ?maxTurns,
      'minutes': ?minutes,
      // A vault entry's name to the destination or provider it is for, beyond the project's own.
      if (credentials != null && credentials.isNotEmpty) 'credentials': credentials,
      // Required by a Porelo with repositories per project, with no default; sent only when named, so an older one never
      // meets a parameter it does not know.
      'repository': ?repository,
      // The branch a checkout here is on, which the machine cannot see; only one that takes it is told.
      if (from != null && await _capabilities.startsFrom) 'from': from,
      if (await _capabilities.startsSteps) 'steps': true,
      // Only one that says what to do with a request asks; an older daemon has no such input.
      if (certify && await _capabilities.startsCertify) 'certify': true,
      'allRepositories': ?allRepositories,
      'result': ?result,
      'readOnly': ?readOnly,
      'given': ?given,
      if (work != null) 'work': <String, String>{'issue': work.issue, 'phase': work.phase},
      // As its order names them: the window builds no place of its own.
      'place': ?place,
      // An empty list is sent as one: left out, the machine would give the task its default set.
      'rights': ?rights,
      'readLanded': ?readLanded,
      'projectServices': ?projectServices,
      'sources': ?sources?.map((each) => each.toWire()).toList(),
      'checkout': ?checkout?.toWire(),
      // Only a help to find the task again: a machine that keeps none starts the same task without it.
      if (callerKey != null && await _capabilities.startDeclares('callerKey')) 'callerKey': callerKey,
    };
    yield* _session.callMore('Start', parameters).map(StartProgress.from);
  }

  /// Throws where [method] would take fewer repositories than chosen: a machine that does not declare the inputs would
  /// start without them, and an empty list is a start nobody chose.
  Future<void> _sayWhereSourcesAreNotTaken(
    String method,
    List<ChosenSource>? sources,
    NewCheckout? checkout,
    String? alone,
    Future<bool> Function(String input) declares,
  ) async {
    if (sources == null && checkout == null) return;
    if (sources == null || sources.isEmpty || checkout == null || alone != null) {
      throw ArgumentError('several repositories are started with at least one of them and a new checkout alone');
    }
    for (final input in const <String>['sources', 'checkout']) {
      if (!await declares(input)) throw FeatureNotSupported('$method($input)');
    }
  }

  /// Answers a start's [StartProgress.certify]: the certificate this computer's agent made, or why not.
  Future<void> certifyStart(String start, {String? certificate, String? refused}) async {
    await _session.call('Certify', {'start': start, 'certificate': ?certificate, 'refused': ?refused});
  }

  /// Stops a task, keeping it: its container is its workspace. Removing is [remove].
  Future<Stopped> stop(String task) async => Stopped.from(await _session.call('Stop', {'task': task}));

  /// Removes a task, or refuses rather than destroys.
  ///
  /// A task holding commits that never reached the gate comes back as [Outcome.holdsWork],
  /// untouched. That refusal needs a real place in the interface - it is the product working.
  Future<Removed> remove(String task, {bool? rescue, bool? force}) async =>
      Removed.from(await _session.call('Remove', {'task': task, 'rescue': ?rescue, 'force': ?force}));

  /// The reports [task] made after the one numbered [after], all where it is null, oldest first: as many as one
  /// answer holds, with [TaskReports.more] where some were left out.
  Future<TaskReports> reports(String task, {int? after}) async {
    final page = TaskReports.from(await _session.call('Reports', {'task': task, 'after': ?after}));
    if (after != null && page.reports.any((report) => report.seq <= after)) {
      throw FormatException('Reports answered a report at or before $after');
    }
    return page;
  }

  /// The drafts [task] showed its person: first every one the machine keeps, then each new one as it comes, and one
  /// pushed out again with [ShownDraft.dropped].
  Stream<ShownChange> shown(String task) {
    var first = true;
    return _session.callMore('Shown', {'task': task}).map((reply) {
      final change = ShownChange.from(reply, whole: first);
      first = false;
      return change;
    });
  }

  /// [draft]'s bytes, read piece by piece, checked against the size and SHA-256 `Shown` named.
  ///
  /// Throws [DraftDiffers] where they do not match, or where the machine sends more than it named: nothing past that
  /// is read.
  Future<Uint8List> shownContent(String task, ShownDraft draft) async {
    if (draft.size > mostDraftBytes) throw DraftDiffers('it is said to be ${draft.size} bytes, more than a draft has');
    final bytes = BytesBuilder(copy: false);
    while (true) {
      final reply = await _session.call('ShownContent', {'task': task, 'number': draft.number, 'offset': bytes.length});
      final (data, more) = switch (reply) {
        {'data': final String data, 'more': final bool more} => (data, more),
        _ => throw const FormatException('ShownContent answered without its data and more'),
      };
      final List<int> piece;
      try {
        piece = base64.decode(data);
      } on FormatException {
        throw const FormatException('ShownContent answered data that is not base64');
      }
      if (bytes.length + piece.length > draft.size) {
        throw DraftDiffers('the machine sent more than the ${draft.size} bytes it named');
      }
      // A piece without bytes that promises more would ask the same offset for ever.
      if (more && piece.isEmpty) throw const FormatException('ShownContent answered an empty piece with more to come');
      bytes.add(piece);
      if (!more) break;
    }
    return checkedDraftBytes(bytes.takeBytes(), draft);
  }

  /// Every project on the machine.
  ///
  /// Nothing refreshes this: `WatchProjects` is not used yet, so it is asked again after anything
  /// that would change it — a task started or removed, a push approved.
  Future<List<Project>> projects() async {
    final reply = await _session.call('Projects');
    final projects = reply['projects'];
    return projects is List ? projects.whereType<Map<String, dynamic>>().map(Project.from).toList() : const <Project>[];
  }

  /// Takes a project the machine carries for this person, so that it stands here with its file.
  ///
  /// For a person's act and never for a list: it fetches once and, on a host, asks one forge token. An older daemon
  /// raises [FeatureNotSupported], for this call alone.
  Future<TakenProject> takeProject(String project) async =>
      TakenProject.from(await _session.call('TakeProject', {'project': project}));

  /// Sets or clears the caption a task reads by.
  ///
  /// **Beside the identity, never instead of it.** The container name, the gate ref, the
  /// workspace and the log files do not move: renaming would move a ref that may have unreviewed
  /// pushes behind it, which is what was asked for and not what anybody wanted.
  ///
  /// An empty [label] clears it rather than storing spaces.
  Future<Labelled> label(String task, {String? label}) async =>
      Labelled.from(await _session.call('Label', {'task': task, 'label': ?label}));

  /// Sends one part of a file handed to a running [task]: [part] starts at [offset] of a file of
  /// [bytes] with [sha256]. Each part is a call of its own, so a cut connection loses one part, and
  /// the machine's `PartOutOfOrder` says where to go on.
  Future<HandInPart> handIn(
    String task, {
    required String name,
    required int bytes,
    required String sha256,
    required int offset,
    required List<int> part,
  }) async => HandInPart.from(
    await _session.call('HandIn', <String, dynamic>{
      'task': task,
      'name': name,
      'bytes': bytes,
      'sha256': sha256,
      'offset': offset,
      'part': base64.encode(part),
    }),
  );

  /// Takes the file [name] out of a running [task] again.
  Future<HandedFile> takeBack(String task, String name) async {
    final reply = await _session.call('TakeBack', {'task': task, 'name': name});
    return HandedFile.from(reply['file'] is Map<String, dynamic> ? reply['file'] as Map<String, dynamic> : const {});
  }

  /// Every hand-in, replacement and removal under [task]'s name, oldest first, of every run that
  /// carried it - also after the task is gone.
  Future<List<HandInEvent>> handIns(String task) async {
    final record = (await _session.call('HandIns', {'task': task}))['record'];
    return record is List
        ? record.whereType<Map<String, dynamic>>().map(HandInEvent.from).toList()
        : const <HandInEvent>[];
  }

  /// Whether work can start, asked **before anything is created**.
  ///
  /// The rule turns on four things — the agent's declaration, the installed providers, the run's
  /// own override, and what the vault already holds — and a client has one of them. So this is
  /// asked rather than assembled, and `credential` names **the key that was actually looked
  /// for**: a vault written before the provider-keyed change answers under the agent's own name,
  /// and naming the other would report a key missing from a vault that has it.
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? provider,
    String? credentialType,
    String? repository,
    Map<String, String>? credentials,
    bool? allRepositories,
    List<ChosenSource>? sources,
    NewCheckout? checkout,
  }) async {
    await _sayWhereSourcesAreNotTaken('CanStart', sources, checkout, repository, _capabilities.canStartDeclares);
    final reply = await _session.call(
      'CanStart',
      {
        'allRepositories': ?allRepositories,
        'project': ?project,
        'agent': ?agent,
        'task': ?task,
        'provider': ?provider,
        'credentialType': ?credentialType,
        'repository': ?repository,
        // Sent only when there are some, so a machine older than them never meets the parameter.
        if (credentials != null && credentials.isNotEmpty) 'credentials': credentials,
        'sources': ?sources?.map((each) => each.toWire()).toList(),
        'checkout': ?checkout?.toWire(),
        // Each source is asked at its forge before the machine answers.
      },
      true,
      sources == null ? null : SourcesApi.asksOutside,
    );
    return Readiness.from(reply);
  }

  /// The result file [task] handed back at its end, with its content: kept until the task's next start or its removal.
  Future<TaskResult> result(String task) async => TaskResult.from(await _session.call('Result', {'task': task}));

  /// Stops every running task and its helpers at once.
  ///
  /// **It stops and never removes.** Workspaces, logs and unpushed commits all survive, and
  /// `Start` brings a task back with the work it had — so nothing here is a cleanup, and saying
  /// otherwise would send somebody looking for work that is exactly where they left it.
  ///
  /// With [dryRun] it lists what it would stop and stops nothing. Worth doing every time: this is
  /// the action somebody reaches for without yet knowing what is wrong.
  Future<Panicked> panic({bool? dryRun}) async => Panicked.from(await _session.call('Panic', {'dryRun': ?dryRun}));

  /// What backups have been taken of a project's mirror.
  ///
  /// **Read from a record written when each was taken**, because a bundle is written wherever an
  /// operator names it and nothing could work that out afterwards. Newest first, and **empty is an
  /// ordinary answer**: a project nobody has backed up, or one backed up by a Porelo older than the
  /// record. It never means no bundle exists.
  ///
  /// [repository] names one of the project's repositories; without one, the project's own.
  Future<List<Backup>> backups(String project, {String? repository}) async {
    final reply = await _session.call('Backups', {'project': project, 'repository': ?repository});
    final backups = reply['backups'];
    return backups is List ? backups.whereType<Map<String, dynamic>>().map(Backup.from).toList() : const <Backup>[];
  }

  /// What a task holds that never reached the gate.
  ///
  /// **Asked for one task, on demand** — never while drawing a list. A name that is no task at all
  /// raises `NoSuchTask` rather than answering unreadable: those are different failures, and
  /// collapsing them would make a client's wrong argument arrive as a legitimate answer.
  Future<HeldWork> workHeld(String task) async => HeldWork.from(await _session.call('WorkHeld', {'task': task}));

  /// Asks the upstream how far behind a project's mirror is, now.
  Future<Synced> syncUpstream(String project, {String? repository}) async =>
      Synced.from(await _session.call('SyncUpstream', {'project': project, 'repository': ?repository}));

  /// Restores a mirror from a backup, or says what restoring would take.
  ///
  /// **Refuses with `HOLDS_WORK` and names the refs.** Unreviewed pushes exist only in the mirror,
  /// so overwriting one destroys the only copy there has ever been.
  ///
  /// **[repository] is the one written into**, and a bundle is kept under the repository it was
  /// taken of — restoring one into another would put one history over the other's.
  Future<Restored> restoreBackup(
    String project,
    String bundle, {
    bool? dryRun,
    bool? force,
    String? repository,
  }) async => Restored.from(
    await _session.call('RestoreBackup', {
      'project': project,
      'bundle': bundle,
      'repository': ?repository,
      'dryRun': ?dryRun,
      'force': ?force,
    }),
  );

  /// Removes a backup, or says what removing it would take.
  ///
  /// **It takes the path rather than an index**: a list that shifted between somebody reading it
  /// and acting on it would otherwise delete a different backup than the one they chose. And it
  /// refuses a path no record names, which is what keeps it from being a file-deletion primitive
  /// wearing a backup's name.
  Future<BackupDeleted> deleteBackup(String project, String bundle, {bool? dryRun}) async => BackupDeleted.from(
    await _session.call('DeleteBackup', {'project': project, 'bundle': bundle, 'dryRun': ?dryRun}),
  );

  /// Builds a project's task image without starting anything.
  ///
  /// **Streamed, because a build takes minutes** and showing nothing for that long is
  /// indistinguishable from having hung.
  ///
  /// [rebuild] is `CACHED`, `AGENT` or `EVERYTHING`. `CACHED` is not *"skip the build"*: the build
  /// runs and the layer cache decides line by line, which is what every task start already does.
  /// `AGENT` keeps the base image and its packages, and is a mechanism rather than a switch —
  /// there is no *"rebuild from here"*, so it works by changing a build argument placed where the
  /// agent's layers begin.
  Stream<PrepareProgress> prepare(String project, {String? agent, String? rebuild, bool? dryRun}) => _session
      .callMore('Prepare', {'project': project, 'agent': ?agent, 'rebuild': ?rebuild, 'dryRun': ?dryRun})
      .map(PrepareProgress.from);

  /// Whether this machine can actually run a task, and what it is short of.
  ///
  /// **It runs external programs to find out, so it takes a moment and is not something to
  /// poll.** Still a read: nothing about it changes anything.
  Future<Health> doctor() async => Health.from(await _session.call('Doctor', const <String, dynamic>{}));

  /// Which providers this machine has, and where a credential for each belongs.
  Future<Providers> providers() async => Providers.from(await _session.call('Providers', const <String, dynamic>{}));

  /// Which node this is.
  ///
  /// **`GetInfo` says what a daemon is and never which one.** This says which one — so two entries
  /// in a list of machines can be told to be the same node reached two ways, which a client
  /// cannot work out for itself: a hostname has many spellings, and a socket somebody else
  /// forwarded looks nothing like a tunnel this interface raised to the same place.
  ///
  /// **An empty answer is not an identity.** A daemon older than the method answers nothing, and
  /// treating that as a value would report every such machine as the same node.
  Future<String> node() async {
    final answered = await _session.call('Node', const <String, dynamic>{});
    final id = answered['id'];
    return id is String ? id : '';
  }

  /// The port the person's own Matrix client reaches this machine's homeserver at, read anew from `Node`.
  Future<MatrixPort> matrixPort() async => MatrixPort.from(await _session.call('Node', const <String, dynamic>{}));

  /// The person's account settings on this machine, as its porelod read them from their config.yml.
  Future<AccountSettings> accountSettings() async =>
      AccountSettings.from(await _session.call('AccountSettings', const <String, dynamic>{}));

  /// The limits line the machine's Porelo gives: its four time factors, as Limits() answers them.
  Future<String> limitsLine() async {
    final answered = await _session.call('Limits', const <String, dynamic>{});
    final line = answered['line'];
    if (line is! String) throw const FormatException('Limits answered no line');
    return line;
  }

  /// Brings [task]'s repository at the gate up to its source and tells its agent what moved.
  Future<TaskRefreshed> refreshTask(String task) async =>
      TaskRefreshed.from(await _session.call('RefreshTask', {'task': task}));

  /// Clears this machine of a project, or of every project with none named: its tasks, workspaces,
  /// gate, mirrors and conversation, leaving what only a person's credentials remove named.
  Future<Cleared> clear({String? project, bool? dryRun, bool? force}) async =>
      Cleared.from(await _session.call('Clear', {'project': ?project, 'dryRun': ?dryRun, 'force': ?force}));

  /// Removes a project registered on this machine alone, and everything Porelo built for it here.
  ///
  /// It **refuses rather than decides**: unreviewed pushes exist only in the mirror and a running
  /// task is work cut off mid-flight. [force] is how somebody says they meant it. The project's own
  /// repository is not on this machine and is never touched. A project of the organization and
  /// `default` are refused. An older daemon raises [FeatureNotSupported], for this call alone.
  Future<Deletion> removeProject(String name, {bool? dryRun, bool? force}) async =>
      Deletion.from(await _session.call('RemoveProject', {'name': name, 'dryRun': ?dryRun, 'force': ?force}));

  /// Which logs a task has.
  ///
  /// Asked rather than assumed: which files exist depends on what the task started — one with no
  /// gate has no `gate.log`, one run with clearance off has no `clearance.log` — so a client that
  /// held the names would open an empty viewer on a file that was never going to exist, and would
  /// never show one a later release adds.
  ///
  /// **Not every log is called `.log`, and nothing here may narrow the answer by its name.** The
  /// daemon shipped a suffix rule of its own for a day and it hid `events.jsonl` — what the
  /// firewall blocked, which is the file to read when a task starts and then does nothing. The
  /// same rule written at this end would hide the same file, and no test of the daemon would see
  /// it.
  ///
  /// An empty list is a normal answer. A task whose state directory is gone, which is what `Stop`
  /// with purge does, has no logs; so does a name that is not a Porelo task.
  Future<List<Log>> logsOf(String task) async {
    final reply = await _session.call('Logs', {'task': task});
    final logs = reply['logs'];
    return logs is List ? logs.whereType<Map<String, dynamic>>().map(Log.from).toList() : const <Log>[];
  }

  /// Reads a task's log once.
  Future<List<String>> readLog(String task, String log) async =>
      _chunkOf(await _session.call('Tail', {'task': task, 'log': log})).lines;

  /// Follows a task's log as it is written.
  ///
  /// With [last], it starts from the log's last that many lines rather than its first; with
  /// [formatted], every line comes as the task's agent shows it, hidden ones left out. Both are sent
  /// only when given, so a Porelo older than them is asked what it knows.
  Stream<LogChunk> tailLog(String task, String log, {int? last, bool formatted = false}) => _session
      .callMore('Tail', {'task': task, 'log': log, 'last': ?last, if (formatted) 'formatted': true})
      .map(_chunkOf);

  /// The [lines] of a task's log that lie just before the byte position [before], which `Tail` or an earlier
  /// call of this gave as its offset, in the log [of] names; [lines] is 1 to 1000.
  ///
  /// A page, not a stream. A log replaced by a new run is the `NoSuchLog` refusal, which the caller answers by
  /// reading from `Tail` again; any other refusal is raised as it came. A reply missing a part is a
  /// [FormatException], never taken for the log's start.
  Future<LogPage> logBefore(
    String task,
    String log, {
    required String of,
    required int before,
    required int lines,
    bool formatted = false,
  }) async {
    RangeError.checkValueInInterval(lines, 1, 1000, 'lines');
    final reply = await _session.call('LogBefore', {
      'task': task,
      'log': log,
      'of': of,
      'before': before,
      'lines': lines,
      if (formatted) 'formatted': true,
    });
    final read = reply['lines'];
    final offset = reply['offset'];
    final atStart = reply['atStart'];
    if (read is! List || offset is! int || atStart is! bool) {
      throw const FormatException('LogBefore answered without its lines, offset and atStart');
    }
    return LogPage(lines: read.whereType<String>().toList(), offset: offset, atStart: atStart);
  }

  /// What [task]'s terminal session shows now, its last [last] lines, without attaching: nobody in
  /// the session sees anything happen. With [escapes], the lines keep the terminal's colours.
  Future<Screen> screen(String task, {required int last, bool escapes = false}) async =>
      Screen.from(await _session.call('Screen', {'task': task, 'last': last, if (escapes) 'escapes': true}));

  /// The lines of [task]'s terminal session that lie before the byte position [before], at most [lines] of them (1 to
  /// 1000), from the recording [of] names. [before] is the `end` of [screen] or the offset of the page before.
  ///
  /// Every answer the daemon refuses with, a method it does not serve included, stays its own [VarlinkException].
  Future<ScreenPage> screenBefore(
    String task, {
    required String of,
    required int before,
    required int lines,
    bool escapes = false,
  }) async => ScreenPage.from(
    await _session.call('ScreenBefore', {
      'task': task,
      'of': of,
      'before': before,
      'lines': lines,
      if (escapes) 'escapes': true,
    }),
  );

  /// What [task] used, as far as its agent's requests reported it, without network access.
  Future<Usage> usage(String task) async {
    final reply = await _session.call('Usage', {'task': task});
    return Usage.from(reply['usage'] is Map ? (reply['usage'] as Map).cast<String, dynamic>() : const {});
  }

  /// What [task]'s image was built with and where each thing came from, as the image recorded it.
  Future<ImageSettings> imageSettings(String task) async =>
      ImageSettings.from(await _session.call('ImageSettings', {'task': task}));

  /// What a first start in [checkout], a folder of the machine's own computer, is to do. Changes nothing.
  Future<FirstStart> firstStart(String checkout) async =>
      FirstStart.from(await _session.call('FirstStart', {'checkout': checkout}));

  /// A person's yes to the text [hash] names: answers the project a start then names.
  Future<String> confirmFirstStart(String checkout, String hash) async {
    final reply = await _session.call('ConfirmFirstStart', {'checkout': checkout, 'hash': hash});
    return reply['project'] as String? ?? '';
  }

  static TaskListing _listingOf(Map<String, dynamic> reply) => (_tasksOf(reply), HostHolds.from(reply));

  static List<Task> _tasksOf(Map<String, dynamic> reply) {
    final tasks = reply['tasks'];
    return tasks is List ? tasks.whereType<Map<String, dynamic>>().map(Task.from).toList() : const [];
  }

  // Without the log name and position, earlier lines cannot be asked for safely.
  static LogChunk _chunkOf(Map<String, dynamic> reply) {
    final offset = reply['offset'];
    final of = reply['of'];
    if (offset is! int || of is! String) {
      throw const FormatException('Tail answered without the offset of its first line or its log name');
    }
    return LogChunk(_linesOf(reply), offset: offset, of: of);
  }

  static List<String> _linesOf(Map<String, dynamic> reply) {
    final lines = reply['lines'];
    return lines is List ? lines.whereType<String>().toList() : const [];
  }
}
