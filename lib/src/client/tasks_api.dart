import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:porelo_contracts_daemon/agents.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/machine.dart' as contract;
import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_daemon/task_care.dart' as contract;
import 'package:porelo_contracts_daemon/task_certificates.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_daemon/task_files.dart' as contract;
import 'package:porelo_contracts_daemon/task_history.dart' as contract;
import 'package:porelo_contracts_daemon/task_reports.dart' as contract;

import '../wire/limit_factors.dart';
import '../wire/daemon_exception.dart';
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
  TasksApi(this._session);

  final PoreloSession _session;

  /// Every task on the machine, running or stopped.
  Future<List<Task>> tasks() async {
    final said = await _session.call(
      (transport) => contract.TaskControlClient(transport).list(const contract.ListRequest()),
    );
    return _tasksOf(said.tasks);
  }

  /// Every task on the machine with what it said of the holds on its unattended starts.
  Future<TaskListing> listing() async {
    final said = await _session.call(
      (transport) => contract.TaskControlClient(transport).list(const contract.ListRequest()),
    );
    return (_tasksOf(said.tasks), HostHolds.from(said.startsHeld, said.restartedAt), _startsOf(said.starts));
  }

  /// [listing], again whenever it changes; a hold set or lifted is a change, and so is a start's progress.
  Stream<TaskListing> watchListing() => _watch().map(
    (said) => (_tasksOf(said.tasks), HostHolds.from(said.startsHeld, said.restartedAt), _startsOf(said.starts)),
  );

  static List<RunningStart>? _startsOf(List<contract.RunningStart>? said) =>
      said == null ? null : List.unmodifiable([for (final each in said) RunningStart.from(each)]);

  /// Ends the start [id], whoever began it.
  Future<StartStopped> stopStart(String id) async {
    final said = await _session.call(
      (transport) => contract.TaskControlClient(transport).stopStart(contract.StopStartRequest(id: id)),
    );
    return StartStopped(said.outcome, said.detail);
  }

  Stream<contract.WatchAnswer> _watch() =>
      _session.stream((transport) => contract.TaskControlClient(transport).watchStream(const contract.WatchRequest()));

  /// Lets the hold [kind]/[id] go, as the person's Go on; answers the unattended tasks put on the come-back list.
  ///
  /// Throws a [LiftRefused] where the machine refused it, and [FeatureNotSupported] where it has no such call.
  Future<List<String>> liftStartsHold(String kind, String id) async {
    try {
      final said = await _session.call(
        (transport) =>
            contract.TaskCareClient(transport).liftStartsHold(contract.LiftStartsHoldRequest(kind: kind, id: id)),
      );
      return said.listed;
    } on DaemonRefusal catch (error) {
      if (const {'NotHeld', 'NotLiftable', 'NotAllowed'}.contains(error.name)) {
        throw LiftRefused(error.name, kind, id);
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
        await _session.call(
          (transport) => contract.TaskCertificatesClient(transport).keyStock(
            contract.KeyStockRequest(
              project: project,
              purpose: purpose,
              count: count,
              until: until.toUtc().toIso8601String(),
              release: release.toWire(),
            ),
          ),
        ),
      );
    } on DaemonRefusal catch (error) {
      if (error.name == 'VaultLocked') throw const StockVaultLocked();
      rethrow;
    }
  }

  /// Hands the stock of [purpose] in [project] the [certificates] of the keys [keyStock] wanted; answers how many
  /// certified keys are left. Throws a [StockCertificateRefused] naming a key whose certificate was refused, and a
  /// [StockVaultLocked] while the machine's vault is locked.
  Future<int> certifyStock(String project, String purpose, List<String> certificates) async {
    try {
      final said = await _session.call(
        (transport) => contract.TaskCertificatesClient(transport)
            .certifyStock(contract.CertifyStockRequest(project: project, purpose: purpose, certificates: certificates)),
      );
      return said.left;
    } on DaemonRefusal catch (error) {
      if (error.name == 'VaultLocked') throw const StockVaultLocked();
      if (error.name == 'StockCertificateRefused') {
        throw StockCertificateRefused('${error.parameters['name'] ?? ''}', '${error.parameters['reason'] ?? ''}');
      }
      rethrow;
    }
  }

  /// The task list, again whenever it changes.
  ///
  /// Only on change, and the age in [Task.state] does not count as one - it moves on its own, and
  /// a view redrawing for it would redraw every second forever.
  Stream<List<Task>> watchTasks() => _watch().map((said) => _tasksOf(said.tasks));

  /// Agent binaries installed on the machine.
  ///
  /// The second value is what could not be asked, by file name. An agent that fails to describe
  /// itself is installed and unusable, and leaving it out would read as absent.
  Future<AgentsOnTheMachine> agents() async {
    final said = await _session.call(
      (transport) => contract.TaskControlClient(transport).agents(const contract.AgentsRequest()),
    );
    return (
      // One entry per name: they are keyed by name on the daemon side, and a copy that loses to
      // another is resolved away before this list is built rather than marked in it.
      agents: said.agents.map(Agent.from).toList(),
      failures: said.failures,
      shadowed: said.shadowed.map(ShadowedAgent.from).toList(),
    );
  }

  /// The models [provider] offers this machine, for [agent] where the provider is that agent's own sign-in.
  Future<OfferedModels> models(String provider, {String? agent}) async {
    final said = await _session.call(
      (transport) => contract.AgentsClient(transport).models(contract.ModelsRequest(provider: provider, agent: agent)),
    );
    return (models: said.models.map(OfferedModel.from).where((each) => each.id.isNotEmpty).toList(), from: said.from);
  }

  /// The model a start on [project] (and [repository], where named) would run on for each provider this machine
  /// knows, when the start names none.
  Future<List<ProviderModel>> providerModels(String project, {String? repository}) async => ProviderModel.allIn(
    await _session.call(
      (transport) =>
          contract.ProjectsClient(transport)
              .providerModels(contract.ProviderModelsRequest(project: project, repository: repository)),
    ),
  );

  /// The adapters this machine has, each as its describe answered, with the instances its project files name.
  Future<List<AdapterInfo>> adapters() async {
    final said = await _session.call(
      (transport) => contract.GateClient(transport).adapters(const contract.AdaptersRequest()),
    );
    return said.adapters.map(AdapterInfo.from).toList();
  }

  /// Records the one key of [host] a person confirmed, and only if the host still offers it.
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint) async => HostKeyTrusted.from(
    await _session.call(
      (transport) =>
          contract.ProjectsClient(transport)
              .trustHostKey(contract.TrustHostKeyRequest(host: host, fingerprint: fingerprint)),
    ),
  );

  /// Allows what [repository]'s `porelo.yml` sets in `default`, and only the text [hash] names, as `CanStart` showed it.
  Future<SettingsAllowed> allowSettings(String repository, String hash) async => SettingsAllowed.from(
    await _session.call(
      (transport) =>
          contract.ProjectsClient(transport)
              .allowSettings(contract.AllowSettingsRequest(repository: repository, hash: hash)),
    ),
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
  ///
  /// [hostDirectory] is a folder of the host given to the task, sent only together with [hostDirectoryAccepted], the
  /// person's word after the reminder; a machine that gives none refuses it by name.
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
    contract.Place? place,
    List<String>? rights,
    List<String>? readLanded,
    bool? projectServices,
    List<ChosenSource>? sources,
    NewCheckout? checkout,
    bool? online,
    String? conversation,
    String? hostDirectory,
    bool? hostDirectoryAccepted,
    String? runtimeNoticeShown,
  }) async* {
    _onlyWholeSources(sources, checkout, repository ?? from);
    if ((hostDirectory != null) != (hostDirectoryAccepted ?? false)) {
      throw ArgumentError('A folder of the host goes with its acceptance, and neither without the other.');
    }
    // One that does not know the folder could start the task without it, and say nothing.
    if (hostDirectory != null && !(_session.offered?.offers(PoreloFunction.hostDirectory) ?? false)) {
      throw const FeatureNotSupported(PoreloFunction.hostDirectory);
    }
    // Only what the caller named is sent, so the backend's own defaults stay the only defaults.
    // Restating them here would be a second place for them to drift.
    final request = _asOffered(
      contract.StartRequest.functions,
      contract.StartRequest(
        task: task,
        project: project,
        agent: agent,
        provider: provider,
        credentialType: credentialType,
        tokenHours: tokenHours,
        upstream: upstream,
        noGate: noGate,
        online: online,
        dryRun: dryRun,
        clearance: clearance,
        rm: rm,
        // Answers once the task exists, without waiting for its image to be built.
        now: now,
        mode: mode?.name,
        prompt: prompt,
        model: model,
        maxTurns: maxTurns,
        minutes: minutes,
        // A vault entry's name to the destination or provider it is for, beyond the project's own.
        credentials: credentials == null || credentials.isEmpty ? null : credentials,
        repository: repository,
        // The branch a checkout here is on, which the machine cannot see.
        from: from,
        steps: true,
        certify: certify ? true : null,
        allRepositories: allRepositories,
        result: result,
        readOnly: readOnly,
        given: given,
        // As its order names them: the window builds no place of its own.
        place: place,
        // An empty list is sent as one: left out, the machine would give the task its default set.
        rights: rights,
        readLanded: readLanded,
        projectServices: projectServices,
        sources: sources?.map((each) => each.toWire()).toList(),
        checkout: checkout?.toWire(),
        conversation: conversation,
        // Exactly as the machine named it: a space at its end leads to another folder.
        hostDirectory: hostDirectory,
        hostDirectoryAccepted: hostDirectory == null ? null : hostDirectoryAccepted,
        // What the person read of the runtime, so that the machine does not ask for it again.
        runtimeNoticeShown: runtimeNoticeShown,
        // Only a help to find the task again.
        callerKey: callerKey,
      ).toJson(),
      contract.StartRequest.fromJson,
    );
    yield* _session
        .stream((transport) => contract.TaskControlClient(transport).startStream(request))
        .map(StartProgress.from);
  }

  /// Starts the review of the pull request at [url], open from the checkout at [checkout], streaming as [start] does;
  /// each reply comes with the review's task. It is guarded unless [online], also where the task that reviews it again
  /// is online, which the machine then refuses.
  Stream<({String task, StartProgress progress})> startReview({
    required String checkout,
    required String url,
    String? agent,
    String? text,
    bool certify = false,
    bool online = false,
  }) => _session
      .stream(
        (transport) => contract.TaskControlClient(transport).startReviewStream(
          contract.StartReviewRequest(
            checkout: checkout,
            url: url,
            agent: agent,
            text: text,
            certify: certify ? true : null,
            online: online ? true : null,
          ),
        ),
      )
      .map((said) => (task: said.task, progress: StartProgress.from(said.start)));

  /// The inputs this window adds by itself, which nobody chose.
  static const _addedHere = {'certify', 'from'};

  /// [request] without what belongs, by [functions], to a function the machine does not offer and either asks for
  /// nothing or was added by this window alone. What a person or an order chose stays, and the machine refuses it.
  R _asOffered<R>(Map<String, String> functions, Map<String, Object?> request, R Function(Object? document) read) {
    final offered = _session.offered;
    bool leftOut(String input, Object? value) {
      final function = functions[input];
      if (offered == null || function == null || offered.offers(function)) return false;
      final asksForNothing =
          value == null || value == false || (value is List && value.isEmpty) || (value is Map && value.isEmpty);
      return asksForNothing || _addedHere.contains(input);
    }

    return read({
      for (final MapEntry(:key, :value) in request.entries)
        if (!leftOut(key, value)) key: value,
    });
  }

  /// Throws where a start of several repositories names none of them, no new checkout, or one [alone] beside them: that
  /// is a start nobody chose.
  void _onlyWholeSources(List<ChosenSource>? sources, NewCheckout? checkout, String? alone) {
    if (sources == null && checkout == null) return;
    if (sources == null || sources.isEmpty || checkout == null || alone != null) {
      throw ArgumentError('several repositories are started with at least one of them and a new checkout alone');
    }
  }

  /// Answers a start's [StartProgress.certify]: the certificate this computer's agent made, or why not.
  Future<void> certifyStart(String start, {String? certificate, String? refused}) async {
    await _session.call(
      (transport) =>
          contract.TaskCertificatesClient(transport)
              .certify(contract.CertifyRequest(start: start, certificate: certificate, refused: refused)),
    );
  }

  /// Stops a task, keeping it: its container is its workspace. Removing is [remove].
  Future<Stopped> stop(String task) async => Stopped.from(
    await _session.call((transport) => contract.TaskControlClient(transport).stop(contract.StopRequest(task: task))),
  );

  /// Ends the view of a task that is open, whoever opened it; false where none was. One that does not end in time is
  /// refused as `ViewNotClosed`.
  Future<bool> closeView(String task) async => (await _session.call(
    (transport) => contract.TaskControlClient(transport).closeView(contract.CloseViewRequest(task: task)),
  )).closed;

  /// Removes a task, or refuses rather than destroys.
  ///
  /// A task holding commits that never reached the gate comes back as [Outcome.holdsWork],
  /// untouched. That refusal needs a real place in the interface - it is the product working.
  Future<Removed> remove(String task, {bool? rescue, bool? force}) async => Removed.from(
    await _session.call(
      (transport) =>
          contract.TaskControlClient(transport)
              .remove(contract.RemoveRequest(task: task, rescue: rescue, force: force)),
    ),
  );

  /// The reports [task] made after the one numbered [after], all where it is null, oldest first: as many as one
  /// answer holds, with [TaskReports.more] where some were left out.
  Future<TaskReports> reports(String task, {int? after}) async {
    final page = TaskReports.from(
      await _session.call(
        (transport) => contract.TaskReportsClient(transport).reports(contract.ReportsRequest(task: task, after: after)),
      ),
    );
    if (after != null && page.reports.any((report) => report.seq <= after)) {
      throw FormatException('Reports answered a report at or before $after');
    }
    return page;
  }

  /// The drafts [task] showed its person: first every one the machine keeps, then each new one as it comes, and one
  /// pushed out again with [ShownDraft.dropped].
  Stream<ShownChange> shown(String task) {
    var first = true;
    return _session
        .stream((transport) => contract.TaskReportsClient(transport).shownStream(contract.ShownRequest(task: task)))
        .map((said) {
          final change = ShownChange.from(said, whole: first);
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
      final contract.ShownContentAnswer(:data, :more) = await _session.call(
        (transport) =>
            contract.TaskReportsClient(transport)
                .shownContent(contract.ShownContentRequest(task: task, number: draft.number, offset: bytes.length)),
      );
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
    final said = await _session.call(
      (transport) => contract.TaskControlClient(transport).projects(const contract.ProjectsRequest()),
    );
    return said.projects.map(Project.from).toList();
  }

  /// Takes a project the machine carries for this person, so that it stands here with its file.
  ///
  /// For a person's act and never for a list: it fetches once and, on a host, asks one forge token. An older daemon
  /// raises [FeatureNotSupported], for this call alone.
  Future<TakenProject> takeProject(String project) async => TakenProject.from(
    await _session.call(
      (transport) => contract.ProjectsClient(transport).takeProject(contract.TakeProjectRequest(project: project)),
    ),
  );

  /// Sets or clears the caption a task reads by.
  ///
  /// **Beside the identity, never instead of it.** The container name, the gate ref, the
  /// workspace and the log files do not move: renaming would move a ref that may have unreviewed
  /// pushes behind it, which is what was asked for and not what anybody wanted.
  ///
  /// An empty [label] clears it rather than storing spaces.
  Future<Labelled> label(String task, {String? label}) async => Labelled.from(
    await _session.call(
      (transport) => contract.TaskCareClient(transport).label(contract.LabelRequest(task: task, label: label)),
    ),
  );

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
    await _session.call(
      (transport) => contract.TaskFilesClient(transport).handIn(
        contract.HandInRequest(
          task: task,
          name: name,
          bytes: bytes,
          sha256: sha256,
          offset: offset,
          part: base64.encode(part),
        ),
      ),
    ),
  );

  /// Takes the file [name] out of a running [task] again.
  Future<HandedFile> takeBack(String task, String name) async {
    final said = await _session.call(
      (transport) => contract.TaskFilesClient(transport).takeBack(contract.TakeBackRequest(task: task, name: name)),
    );
    return HandedFile.from(said.file);
  }

  /// How long a task's folder, or a part of a file of it, may take: a part is twice a hand-in's.
  static const _readsInATask = Duration(seconds: 60);

  /// The folders and files in the folder [path] of [task], running or stopped, or in its working folder for null; those
  /// whose name begins with a dot only where [hidden]. [from] is an earlier page's [FolderListing.next]. Once [left]
  /// completes the machine is told that nobody waits for it.
  Future<FolderListing> filesOf(String task, {String? path, bool hidden = false, int? from, Future<void>? left}) async {
    try {
      return FolderListing.ofATask(
        await _session.call(
          (transport) =>
              contract.TaskFilesClient(transport)
                  .filesOf(contract.FilesOfRequest(task: task, path: path, hidden: hidden ? true : null, from: from)),
          within: _readsInATask,
          abandoned: left,
        ),
        from: from ?? 0,
      );
    } on DaemonRefusal catch (refusal, trace) {
      Error.throwWithStackTrace(sourceRefusal(refusal), trace);
    }
  }

  /// One part of the file at [path] in [task], running or stopped, from [offset] on. [accepted] is the person's yes to
  /// the reminder, for this file alone. The first part has no [copy]; every other is of the copy the first one named.
  Future<FilePart> takeOut(
    String task, {
    required String path,
    required bool accepted,
    required int offset,
    String? copy,
  }) async => FilePart.from(
    await _session.call(
      (transport) =>
          contract.TaskFilesClient(transport)
              .takeOut(contract.TakeOutRequest(task: task, path: path, accepted: accepted, offset: offset, copy: copy)),
      within: _readsInATask,
    ),
  );

  /// Every hand-in, replacement and removal under [task]'s name, oldest first, of every run that
  /// carried it - also after the task is gone.
  Future<List<HandInEvent>> handIns(String task) async {
    final said = await _session.call(
      (transport) => contract.TaskFilesClient(transport).handIns(contract.HandInsRequest(task: task)),
    );
    return said.record.map(HandInEvent.from).toList();
  }

  /// Whether work can start, asked **before anything is created**.
  ///
  /// The rule turns on four things — the agent's declaration, the installed providers, the run's
  /// own override, and what the vault already holds — and a client has one of them. So this is
  /// asked rather than assembled, and `credential` names **the key that was actually looked
  /// for**: a vault written before the provider-keyed change answers under the agent's own name,
  /// and naming the other would report a key missing from a vault that has it.
  ///
  /// [reviewOf] is the pull request an online review would be of, asked as for a new one: with the rights of its class.
  /// [place] is where the run would work, and [noAgent] asks about a start without an agent.
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? provider,
    String? credentialType,
    String? repository,
    Map<String, String>? credentials,
    bool? allRepositories,
    bool? noGate,
    bool? online,
    String? from,
    List<ChosenSource>? sources,
    NewCheckout? checkout,
    String? reviewOf,
    RunPlace? place,
    bool? noAgent,
    Future<void>? abandoned,
  }) async {
    _onlyWholeSources(sources, checkout, repository);
    if (reviewOf != null && place != null) throw ArgumentError('A review is asked about at its pull request alone.');
    final request = _asOffered(
      contract.CanStartRequest.functions,
      contract.CanStartRequest(
        allRepositories: allRepositories,
        noGate: noGate,
        online: online,
        from: from,
        project: project,
        agent: agent,
        task: task,
        provider: provider,
        credentialType: credentialType,
        repository: repository,
        credentials: credentials == null || credentials.isEmpty ? null : credentials,
        sources: sources?.map((each) => each.toWire()).toList(),
        checkout: checkout?.toWire(),
        noAgent: noAgent,
        place: reviewOf == null ? place?.toWire() : contract.Place(pullRequest: reviewOf),
        rights: reviewOf == null ? null : const <String>[contract.Right.reply, contract.Right.openThreads],
      ).toJson(),
      contract.CanStartRequest.fromJson,
    );
    return Readiness.from(
      await _session.call(
        (transport) => contract.TaskControlClient(transport).canStart(request),
        abandoned: abandoned,
        // Each source, and the pull request, is asked at its forge before the machine answers.
        within: sources == null && reviewOf == null ? null : SourcesApi.asksOutside,
      ),
    );
  }

  /// The result file [task] handed back at its end, with its content: kept until the task's next start or its removal.
  Future<TaskResult> result(String task) async => TaskResult.answered(
    await _session.call(
      (transport) => contract.TaskControlClient(transport).result(contract.ResultRequest(task: task)),
    ),
  );

  /// Stops every running task and its helpers at once.
  ///
  /// **It stops and never removes.** Workspaces, logs and unpushed commits all survive, and
  /// `Start` brings a task back with the work it had — so nothing here is a cleanup, and saying
  /// otherwise would send somebody looking for work that is exactly where they left it.
  ///
  /// With [dryRun] it lists what it would stop and stops nothing. Worth doing every time: this is
  /// the action somebody reaches for without yet knowing what is wrong.
  Future<Panicked> panic({bool? dryRun}) async => Panicked.from(
    await _session.call((transport) => contract.TaskCareClient(transport).panic(contract.PanicRequest(dryRun: dryRun))),
  );

  /// What backups have been taken of a project's mirror.
  ///
  /// **Read from a record written when each was taken**, because a bundle is written wherever an
  /// operator names it and nothing could work that out afterwards. Newest first, and **empty is an
  /// ordinary answer**: a project nobody has backed up, or one backed up by a Porelo older than the
  /// record. It never means no bundle exists.
  ///
  /// [repository] names one of the project's repositories; without one, the project's own.
  Future<List<Backup>> backups(String project, {String? repository}) async {
    final said = await _session.call(
      (transport) =>
          contract.ProjectsClient(transport).backups(contract.BackupsRequest(project: project, repository: repository)),
    );
    return said.backups.map(Backup.from).toList();
  }

  /// What a task holds that never reached the gate.
  ///
  /// **Asked for one task, on demand** — never while drawing a list. A name that is no task at all
  /// raises `NoSuchTask` rather than answering unreadable: those are different failures, and
  /// collapsing them would make a client's wrong argument arrive as a legitimate answer.
  Future<HeldWork> workHeld(String task) async => HeldWork.from(
    await _session.call(
      (transport) => contract.TaskCareClient(transport).workHeld(contract.WorkHeldRequest(task: task)),
    ),
  );

  /// Asks the upstream how far behind a project's mirror is, now.
  Future<Synced> syncUpstream(String project, {String? repository}) async => Synced.from(
    await _session.call(
      (transport) =>
          contract.ProjectsClient(transport)
              .syncUpstream(contract.SyncUpstreamRequest(project: project, repository: repository)),
    ),
  );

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
    await _session.call(
      (transport) => contract.ProjectsClient(transport).restoreBackup(
        contract.RestoreBackupRequest(
          project: project,
          bundle: bundle,
          repository: repository,
          dryRun: dryRun,
          force: force,
        ),
      ),
    ),
  );

  /// Removes a backup, or says what removing it would take.
  ///
  /// **It takes the path rather than an index**: a list that shifted between somebody reading it
  /// and acting on it would otherwise delete a different backup than the one they chose. And it
  /// refuses a path no record names, which is what keeps it from being a file-deletion primitive
  /// wearing a backup's name.
  Future<BackupDeleted> deleteBackup(String project, String bundle, {bool? dryRun}) async => BackupDeleted.from(
    await _session.call(
      (transport) =>
          contract.ProjectsClient(transport)
              .deleteBackup(contract.DeleteBackupRequest(project: project, bundle: bundle, dryRun: dryRun)),
    ),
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
      .stream(
        (transport) => contract.TaskCareClient(transport)
            .prepareStream(contract.PrepareRequest(project: project, agent: agent, rebuild: rebuild, dryRun: dryRun)),
      )
      .map(PrepareProgress.from);

  /// Whether this machine can actually run a task, and what it is short of.
  ///
  /// **It runs external programs to find out, so it takes a moment and is not something to
  /// poll.** Still a read: nothing about it changes anything.
  Future<Health> doctor() async => Health.from(
    await _session.call((transport) => contract.MachineClient(transport).doctor(const contract.DoctorRequest())),
  );

  /// Which providers this machine has, and where a credential for each belongs.
  Future<Providers> providers() async => Providers.from(
    await _session.call((transport) => contract.AgentsClient(transport).providers(const contract.ProvidersRequest())),
  );

  /// Which node this is.
  ///
  /// **`Info` says what a daemon is and never which one.** This says which one — so two entries
  /// in a list of machines can be told to be the same node reached two ways, which a client
  /// cannot work out for itself: a hostname has many spellings, and a socket somebody else
  /// forwarded looks nothing like a tunnel this interface raised to the same place.
  ///
  /// **An empty answer is not an identity.** A daemon older than the method answers nothing, and
  /// treating that as a value would report every such machine as the same node.
  Future<String> node() async {
    final said = await _session.call(
      (transport) => contract.MachineClient(transport).node(const contract.NodeRequest()),
    );
    return said.id;
  }

  /// The port the person's own Matrix client reaches this machine's homeserver at, read anew from `Node`.
  Future<MatrixPort> matrixPort() async => MatrixPort.from(
    await _session.call((transport) => contract.MachineClient(transport).node(const contract.NodeRequest())),
  );

  /// The person's account settings on this machine, as its porelod read them from their config.yml.
  Future<AccountSettings> accountSettings() async {
    final said = await _session.call(
      (transport) => contract.MachineClient(transport).accountSettings(const contract.AccountSettingsRequest()),
    );
    return AccountSettings.from(said);
  }

  /// The limits line the machine's Porelo gives: its four time factors, as Limits() answers them.
  Future<String> limitsLine() async {
    final said = await _session.call(
      (transport) => contract.MachineClient(transport).limits(const contract.LimitsRequest()),
    );
    return said.line;
  }

  /// Brings [task]'s repository at the gate up to its source and tells its agent what moved.
  Future<TaskRefreshed> refreshTask(String task) async => TaskRefreshed.from(
    await _session.call(
      (transport) => contract.TaskCareClient(transport).refreshTask(contract.RefreshTaskRequest(task: task)),
    ),
  );

  /// Clears this machine of a project, or of every project with none named: its tasks, workspaces,
  /// gate, mirrors and conversation, leaving what only a person's credentials remove named.
  Future<Cleared> clear({String? project, bool? dryRun, bool? force}) async => Cleared.from(
    await _session.call(
      (transport) =>
          contract.ProjectsClient(transport)
              .clear(contract.ClearRequest(project: project, dryRun: dryRun, force: force)),
    ),
  );

  /// Removes a project registered on this machine alone, and everything Porelo built for it here.
  ///
  /// It **refuses rather than decides**: unreviewed pushes exist only in the mirror and a running
  /// task is work cut off mid-flight. [force] is how somebody says they meant it. The project's own
  /// repository is not on this machine and is never touched. A project of the organization and
  /// `default` are refused. An older daemon raises [FeatureNotSupported], for this call alone.
  Future<Deletion> removeProject(String name, {bool? dryRun, bool? force}) async => Deletion.from(
    await _session.call(
      (transport) =>
          contract.ProjectsClient(transport)
              .removeProject(contract.RemoveProjectRequest(name: name, dryRun: dryRun, force: force)),
    ),
  );

  /// What nothing on the machine owns any more; with [apply] it is removed. What holds work nobody has looked at stays.
  Future<Leftovers> prune({bool apply = false}) async => Leftovers.from(
    await _session.call(
      (transport) => contract.ProjectsClient(transport).prune(contract.PruneRequest(apply: apply ? true : null)),
    ),
  );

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
    final said = await _session.call(
      (transport) => contract.TaskHistoryClient(transport).logs(contract.LogsRequest(task: task)),
    );
    return said.logs.map(Log.from).toList();
  }

  /// Reads a task's log once.
  Future<List<String>> readLog(String task, String log) async => (await _session.call(
    (transport) => contract.TaskControlClient(transport).tail(contract.TailRequest(task: task, log: log)),
  )).lines;

  /// Follows a task's log as it is written.
  ///
  /// With [last], it starts from the log's last that many lines rather than its first; with
  /// [formatted], every line comes as the task's agent shows it, hidden ones left out. Both are sent
  /// only when given, so a Porelo older than them is asked what it knows.
  Stream<LogChunk> tailLog(String task, String log, {int? last, bool formatted = false}) => _session
      .stream(
        (transport) =>
            contract.TaskControlClient(transport)
                .tailStream(contract.TailRequest(task: task, log: log, last: last, formatted: formatted ? true : null)),
      )
      .map((said) => LogChunk(said.lines, offset: said.offset, of: said.of));

  /// The [lines] of a task's log that lie just before the byte position [before], which `Tail` or an earlier
  /// call of this gave as its offset, in the log [of] names; [lines] is 1 to 1000.
  ///
  /// A page, not a stream. A log replaced by a new run is the `NoSuchLog` refusal, which the caller answers by
  /// reading from `Tail` again; any other refusal is raised as it came. A reply missing a part is an
  /// [UnreadableAnswer], never taken for the log's start.
  Future<LogPage> logBefore(
    String task,
    String log, {
    required String of,
    required int before,
    required int lines,
    bool formatted = false,
  }) async {
    RangeError.checkValueInInterval(lines, 1, 1000, 'lines');
    final said = await _session.call(
      (transport) => contract.TaskHistoryClient(transport).logBefore(
        contract.LogBeforeRequest(
          task: task,
          log: log,
          of: of,
          before: before,
          lines: lines,
          formatted: formatted ? true : null,
        ),
      ),
    );
    return LogPage(lines: said.lines, offset: said.offset, atStart: said.atStart);
  }

  /// What [task]'s terminal session shows now, its last [last] lines, without attaching: nobody in
  /// the session sees anything happen. With [escapes], the lines keep the terminal's colours.
  Future<Screen> screen(String task, {required int last, bool escapes = false}) async => Screen.from(
    await _session.call(
      (transport) =>
          contract.TaskControlClient(transport)
              .screen(contract.ScreenRequest(task: task, last: last, escapes: escapes ? true : null)),
    ),
  );

  /// The lines of [task]'s terminal session that lie before the byte position [before], at most [lines] of them (1 to
  /// 1000), from the recording [of] names. [before] is the `end` of [screen] or the offset of the page before.
  ///
  /// Every answer the daemon refuses with, a method it does not serve included, stays its own [DaemonRefusal].
  Future<ScreenPage> screenBefore(
    String task, {
    required String of,
    required int before,
    required int lines,
    bool escapes = false,
  }) async => ScreenPage.from(
    await _session.call(
      (transport) => contract.TaskHistoryClient(transport).screenBefore(
        contract.ScreenBeforeRequest(task: task, of: of, before: before, lines: lines, escapes: escapes ? true : null),
      ),
    ),
  );

  /// What [task] used, as far as its agent's requests reported it, without network access.
  Future<Usage> usage(String task) async {
    final said = await _session.call(
      (transport) => contract.TaskHistoryClient(transport).usage(contract.UsageRequest(task: task)),
    );
    return Usage.from(said.usage);
  }

  /// What [task]'s image was built with and where each thing came from, as the image recorded it.
  Future<ImageSettings> imageSettings(String task) async => ImageSettings.from(
    await _session.call(
      (transport) => contract.TaskCareClient(transport).imageSettings(contract.ImageSettingsRequest(task: task)),
    ),
  );

  /// What a first start in [checkout], a folder of the machine's own computer, is to do. Changes nothing.
  Future<FirstStart> firstStart(String checkout) async => FirstStart.from(
    await _session.call(
      (transport) => contract.ProjectsClient(transport).firstStart(contract.FirstStartRequest(checkout: checkout)),
    ),
  );

  /// A person's yes to the text [hash] names: answers the project a start then names.
  Future<String> confirmFirstStart(String checkout, String hash) async {
    final said = await _session.call(
      (transport) =>
          contract.ProjectsClient(transport)
              .confirmFirstStart(contract.ConfirmFirstStartRequest(checkout: checkout, hash: hash)),
    );
    return said.project;
  }

  static List<Task> _tasksOf(List<contract.Task> tasks) => tasks.map(Task.from).toList();
}
