import 'dart:async';
import 'dart:typed_data';

import 'package:porelo_contracts_daemon/task_control.dart' as contract;

import '../wire/backend.dart';
import '../wire/daemon_exception.dart';
import '../wire/daemon_transport.dart';
import '../wire/limit_factors.dart';
import 'clearance_api.dart';
import 'gate_api.dart';
import 'host_identity.dart';
import 'installation_api.dart';
import 'models.dart';
import 'porelo_session.dart';
import 'refusals.dart';
import 'settings_api.dart';
import 'sources_api.dart';
import 'start_progress.dart';
import 'tasks_api.dart';
import 'vault_api.dart';

export '../wire/backend.dart';
export 'clearance_api.dart';
export 'gate_api.dart';
export 'installation_api.dart';
export 'refusals.dart';
export 'settings_api.dart';
export 'sources_api.dart';
export 'start_progress.dart';
export 'tasks_api.dart';
export 'vault_api.dart';

/// The Porelo backend, typed.
///
/// One [Backend] per instance. Every call opens its own connection, so a stream can be canceled without disturbing
/// anything else.
class PoreloClient {
  /// Where this is pointed.
  Backend get backend => _session.backend;

  /// What the backend says it is.
  final ServiceInfo info;

  /// How long a single call may go unanswered. Never applied to a stream.
  Duration get answerWithin => _session.answerWithin;

  PoreloClient._(this._session, this.info) {
    _tasks = TasksApi(_session);
    sources = SourcesApi(_session);
    _gate = GateApi(_session);
    _clearance = ClearanceApi(_session);
    _vault = VaultApi(_session);
    _settings = SettingsApi(_session);
    _installation = InstallationApi(_session);
  }

  final PoreloSession _session;
  late final TasksApi _tasks;

  /// The repositories a start can be made of, and the subtrees of a checkout.
  late final SourcesApi sources;

  late final GateApi _gate;
  late final ClearanceApi _clearance;
  late final VaultApi _vault;
  late final SettingsApi _settings;
  late final InstallationApi _installation;

  /// The machine whose factors its calls' bounds follow; this computer's for null.
  String? get machine => _session.machine;

  /// Connects and asks who answers.
  ///
  /// Throws [Disconnected] when there is nothing there, and [StateError] when what answers does not serve TaskControl,
  /// which every Porelo serves, or does not say what it offers: that is worth saying plainly rather than failing on the
  /// first call.
  static Future<PoreloClient> connect(
    Backend backend, {
    Duration answerWithin = const Duration(seconds: 30),
    String? machine,
  }) async {
    final session = PoreloSession(backend, answerWithin, machine);
    final contract.InfoAnswer said;
    try {
      said = await session.call(
        (transport) => contract.TaskControlClient(transport).info(const contract.InfoRequest()),
        // Shorter than the default: "is there a daemon on the other end of this socket" has to
        // answer quickly, or the window sits on an empty frame saying it is connecting.
        within: const Duration(seconds: 5),
      );
    } on FeatureNotSupported {
      throw StateError('${backend.label} serves no ${contract.TaskControlContract.name}, which this build needs');
    }
    final served = [for (final each in said.contracts) each.contract];
    if (!served.contains(contract.TaskControlContract.name)) {
      throw StateError(
        '${backend.label} serves $served, none of which this build understands '
        '(it knows [${contract.TaskControlContract.name}])',
      );
    }
    try {
      // At the session's own deadline: the machine probes its protections for up to 10 seconds before it answers.
      return PoreloClient._(session, ServiceInfo.from(said, await _describe(session)));
    } on FeatureNotSupported {
      throw StateError('${backend.label} does not say what it offers, which this build needs');
    } on DaemonRefusal catch (refusal) {
      // It may say it at the next try, as after a call it did not answer in time.
      throw Disconnected('${backend.label} did not say what it offers: $refusal');
    }
  }

  static Future<ContractCapabilities> _describe(PoreloSession session) async =>
      session.offered = ContractCapabilities.from(
        await session.call(
          (transport) => contract.TaskControlClient(transport).describe(const contract.DescribeRequest()),
        ),
      );

  /// What the machine last said it offers and protects.
  ContractCapabilities? get offered => _session.offered;

  /// What the machine offers and protects now, asked anew.
  Future<ContractCapabilities> capabilities() => _describe(_session);

  /// See [VaultApi.signInStartWithin].
  static Duration get signInStartWithin => VaultApi.signInStartWithin;

  /// See [VaultApi.signInWaitWithin].
  static Duration get signInWaitWithin => VaultApi.signInWaitWithin;

  /// See [DaemonTransport.watches].
  static const watches = DaemonTransport.watches;

  /// See [DaemonTransport.follows].
  static const follows = DaemonTransport.follows;

  /// See [GateApi.pullRequestPagesAtMost].
  static const pullRequestPagesAtMost = GateApi.pullRequestPagesAtMost;

  /// See [GateApi.pullRequestRowsAtMost].
  static const pullRequestRowsAtMost = GateApi.pullRequestRowsAtMost;

  /// See [TasksApi.tasks].
  Future<List<Task>> tasks() => _tasks.tasks();

  /// See [TasksApi.listing].
  Future<TaskListing> listing() => _tasks.listing();

  /// See [TasksApi.stopStart].
  Future<StartStopped> stopStart(String id) => _tasks.stopStart(id);

  /// See [TasksApi.watchListing].
  Stream<TaskListing> watchListing() => _tasks.watchListing();

  /// See [TasksApi.keyStock].
  Future<KeyStockAnswer> keyStock(
    String project,
    String purpose,
    int count,
    DateTime until, {
    required StockRelease release,
  }) => _tasks.keyStock(project, purpose, count, until, release: release);

  /// See [TasksApi.certifyStock].
  Future<int> certifyStock(String project, String purpose, List<String> certificates) =>
      _tasks.certifyStock(project, purpose, certificates);

  /// See [TasksApi.liftStartsHold].
  Future<List<String>> liftStartsHold(String kind, String id) => _tasks.liftStartsHold(kind, id);

  /// See [TasksApi.watchTasks].
  Stream<List<Task>> watchTasks() => _tasks.watchTasks();

  /// See [TasksApi.agents].
  Future<AgentsOnTheMachine> agents() => _tasks.agents();

  /// See [TasksApi.models].
  Future<OfferedModels> models(String provider, {String? agent}) => _tasks.models(provider, agent: agent);

  /// See [VaultApi.credentials].
  Future<VaultState> credentials() => _vault.credentials();

  /// See [VaultApi.agentSignIns].
  Future<List<AgentSignIn>> agentSignIns() => _vault.agentSignIns();

  /// See [VaultApi.agentSignInStart].
  Future<SignInStarted> agentSignInStart(String agent, {bool? force, bool? remote, Future<void>? abandoned}) =>
      _vault.agentSignInStart(agent, force: force, remote: remote, abandoned: abandoned);

  /// See [VaultApi.agentSignInWait].
  Stream<SignInWaited> agentSignInWait(String agent) => _vault.agentSignInWait(agent);

  /// See [TasksApi.providerModels].
  Future<List<ProviderModel>> providerModels(String project, {String? repository}) =>
      _tasks.providerModels(project, repository: repository);

  /// See [VaultApi.credentialDeclare].
  Future<CredentialDeclared> credentialDeclare({
    required String id,
    required CredentialInstance instance,
    CredentialException? exception,
    CredentialHolder holder = CredentialHolder.person,
    String? account,
    required String kind,
    Map<String, String>? parameters,
    String? source,
    String? location,
    String? fromFile,
    bool? dryRun,
  }) => _vault.credentialDeclare(
    id: id,
    instance: instance,
    exception: exception,
    holder: holder,
    account: account,
    kind: kind,
    parameters: parameters,
    source: source,
    location: location,
    fromFile: fromFile,
    dryRun: dryRun,
  );

  /// See [VaultApi.credentialForget].
  Future<CredentialForgotten> credentialForget(String id) => _vault.credentialForget(id);

  /// See [VaultApi.credentialRemove].
  Future<void> credentialRemove(String name) => _vault.credentialRemove(name);

  /// See [VaultApi.credentialCheck].
  Future<CredentialChecked> credentialCheck(CredentialNeed need) => _vault.credentialCheck(need);

  /// See [TasksApi.adapters].
  Future<List<AdapterInfo>> adapters() => _tasks.adapters();

  /// See [TasksApi.trustHostKey].
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint) => _tasks.trustHostKey(host, fingerprint);

  /// See [TasksApi.allowSettings].
  Future<SettingsAllowed> allowSettings(String repository, String hash) => _tasks.allowSettings(repository, hash);

  /// See [VaultApi.sshKeys].
  Future<List<SshKey>> sshKeys() => _vault.sshKeys();

  /// See [TasksApi.startReview].
  Stream<({String task, StartProgress progress})> startReview({
    required String checkout,
    required String url,
    String? agent,
    String? text,
    bool certify = false,
    bool online = false,
  }) => _tasks.startReview(checkout: checkout, url: url, agent: agent, text: text, certify: certify, online: online);

  /// See [TasksApi.start].
  Stream<StartProgress> start({
    String? task,
    String? project,
    String? agent,
    String? provider,
    String? credentialType,
    int? tokenHours,
    String? upstream,
    bool? noGate,
    bool? online,
    String? conversation,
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
    String? hostDirectory,
    bool? hostDirectoryAccepted,
    String? runtimeNoticeShown,
  }) => _tasks.start(
    hostDirectory: hostDirectory,
    hostDirectoryAccepted: hostDirectoryAccepted,
    runtimeNoticeShown: runtimeNoticeShown,
    sources: sources,
    checkout: checkout,
    task: task,
    project: project,
    agent: agent,
    provider: provider,
    credentialType: credentialType,
    tokenHours: tokenHours,
    upstream: upstream,
    noGate: noGate,
    online: online,
    conversation: conversation,
    dryRun: dryRun,
    clearance: clearance,
    rm: rm,
    now: now,
    mode: mode,
    prompt: prompt,
    model: model,
    maxTurns: maxTurns,
    minutes: minutes,
    repository: repository,
    credentials: credentials,
    from: from,
    certify: certify,
    allRepositories: allRepositories,
    result: result,
    callerKey: callerKey,
    readOnly: readOnly,
    given: given,
    place: place,
    rights: rights,
    readLanded: readLanded,
    projectServices: projectServices,
  );

  /// See [TasksApi.certifyStart].
  Future<void> certifyStart(String start, {String? certificate, String? refused}) =>
      _tasks.certifyStart(start, certificate: certificate, refused: refused);

  /// See [TasksApi.stop].
  Future<Stopped> stop(String task) => _tasks.stop(task);

  /// Ends the view of a task that is open; false where none was.
  Future<bool> closeView(String task) => _tasks.closeView(task);

  /// See [TasksApi.remove].
  Future<Removed> remove(String task, {bool? rescue, bool? force}) => _tasks.remove(task, rescue: rescue, force: force);

  /// See [TasksApi.reports].
  Future<TaskReports> reports(String task, {int? after}) => _tasks.reports(task, after: after);

  /// See [TasksApi.shown].
  Stream<ShownChange> shown(String task) => _tasks.shown(task);

  /// See [TasksApi.shownContent].
  Future<Uint8List> shownContent(String task, ShownDraft draft) => _tasks.shownContent(task, draft);

  /// See [TasksApi.projects].
  Future<List<Project>> projects() => _tasks.projects();

  /// See [TasksApi.takeProject].
  Future<TakenProject> takeProject(String project) => _tasks.takeProject(project);

  /// See [ClearanceApi.sets].
  Future<(List<EgressSet>, List<String>)> sets() => _clearance.sets();

  /// See [ClearanceApi.egress].
  Future<(List<EgressHost>, List<String>, List<RemovedSetting>)> egress(
    String project, {
    String? agent,
    String? repository,
  }) => _clearance.egress(project, agent: agent, repository: repository);

  /// See [ClearanceApi.setEgress].
  Future<EgressChange> setEgress(
    String project, {
    List<String>? addSets,
    List<String>? removeSets,
    List<String>? addDomains,
    List<String>? removeDomains,
    bool? dryRun,
    String? repository,
  }) => _clearance.setEgress(
    project,
    addSets: addSets,
    removeSets: removeSets,
    addDomains: addDomains,
    removeDomains: removeDomains,
    dryRun: dryRun,
    repository: repository,
  );

  /// See [ClearanceApi.widenTask].
  Future<Widened> widenTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) =>
      _clearance.widenTask(task, domains, scope: scope, dryRun: dryRun);

  /// See [TasksApi.label].
  Future<Labelled> label(String task, {String? label}) => _tasks.label(task, label: label);

  /// See [TasksApi.handIn].
  Future<HandInPart> handIn(
    String task, {
    required String name,
    required int bytes,
    required String sha256,
    required int offset,
    required List<int> part,
  }) => _tasks.handIn(task, name: name, bytes: bytes, sha256: sha256, offset: offset, part: part);

  /// See [TasksApi.filesOf].
  Future<FolderListing> filesOf(String task, {String? path, bool hidden = false, int? from, Future<void>? left}) =>
      _tasks.filesOf(task, path: path, hidden: hidden, from: from, left: left);

  /// See [TasksApi.takeOut].
  Future<FilePart> takeOut(
    String task, {
    required String path,
    required bool accepted,
    required int offset,
    String? copy,
  }) => _tasks.takeOut(task, path: path, accepted: accepted, offset: offset, copy: copy);

  /// See [TasksApi.takeBack].
  Future<HandedFile> takeBack(String task, String name) => _tasks.takeBack(task, name);

  /// See [TasksApi.handIns].
  Future<List<HandInEvent>> handIns(String task) => _tasks.handIns(task);

  /// See [VaultApi.lock].
  Future<Locked> lock() => _vault.lock();

  /// See [VaultApi.enrollDevice].
  Future<Enrolled> enrollDevice({required String name, required String share, required KeyslotStorage storage}) =>
      _vault.enrollDevice(name: name, share: share, storage: storage);

  /// See [VaultApi.keyslots].
  Future<List<Keyslot>> keyslots() => _vault.keyslots();

  /// See [VaultApi.revokeKeyslot].
  Future<Revoked> revokeKeyslot(String id) => _vault.revokeKeyslot(id);

  /// See [VaultApi.unlockWithShare].
  Future<UnlockedWithShare> unlockWithShare({required String share, int? minutes}) =>
      _vault.unlockWithShare(share: share, minutes: minutes);

  /// See [TasksApi.canStart].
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
  }) => _tasks.canStart(
    noGate: noGate,
    online: online,
    from: from,
    sources: sources,
    checkout: checkout,
    project: project,
    agent: agent,
    task: task,
    provider: provider,
    credentialType: credentialType,
    repository: repository,
    credentials: credentials,
    allRepositories: allRepositories,
    reviewOf: reviewOf,
    place: place,
    noAgent: noAgent,
    abandoned: abandoned,
  );

  /// See [TasksApi.result].
  Future<TaskResult> result(String task) => _tasks.result(task);

  /// See [TasksApi.panic].
  Future<Panicked> panic({bool? dryRun}) => _tasks.panic(dryRun: dryRun);

  /// See [ClearanceApi.setClearance].
  Future<ClearanceSet> setClearance(String task, String mode, {bool? dryRun}) =>
      _clearance.setClearance(task, mode, dryRun: dryRun);

  /// See [ClearanceApi.narrowTask].
  Future<Narrowed> narrowTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) =>
      _clearance.narrowTask(task, domains, scope: scope, dryRun: dryRun);

  /// See [TasksApi.backups].
  Future<List<Backup>> backups(String project, {String? repository}) => _tasks.backups(project, repository: repository);

  /// See [TasksApi.workHeld].
  Future<HeldWork> workHeld(String task) => _tasks.workHeld(task);

  /// See [TasksApi.syncUpstream].
  Future<Synced> syncUpstream(String project, {String? repository}) =>
      _tasks.syncUpstream(project, repository: repository);

  /// See [TasksApi.restoreBackup].
  Future<Restored> restoreBackup(String project, String bundle, {bool? dryRun, bool? force, String? repository}) =>
      _tasks.restoreBackup(project, bundle, dryRun: dryRun, force: force, repository: repository);

  /// See [TasksApi.deleteBackup].
  Future<BackupDeleted> deleteBackup(String project, String bundle, {bool? dryRun}) =>
      _tasks.deleteBackup(project, bundle, dryRun: dryRun);

  /// See [TasksApi.prepare].
  Stream<PrepareProgress> prepare(String project, {String? agent, String? rebuild, bool? dryRun}) =>
      _tasks.prepare(project, agent: agent, rebuild: rebuild, dryRun: dryRun);

  /// See [TasksApi.doctor].
  Future<Health> doctor() => _tasks.doctor();

  /// See [InstallationApi.installation].
  Future<Installation> installation() => _installation.installation();

  /// See [TasksApi.providers].
  Future<Providers> providers() => _tasks.providers();

  /// See [VaultApi.importCredential].
  Future<Imported> importCredential({String? agent, String? provider, String? configDirectory}) =>
      _vault.importCredential(agent: agent, provider: provider, configDirectory: configDirectory);

  /// See [VaultApi.importableCredentials].
  Future<List<ImportableCredential>> importableCredentials() => _vault.importableCredentials();

  /// See [VaultApi.credentialReceiver].
  Future<CredentialReceiver> credentialReceiver() => _vault.credentialReceiver();

  /// See [VaultApi.sealCredential].
  Future<SealedCredential> sealCredential({
    required String key,
    String? name,
    String? agent,
    String? provider,
    String? configDirectory,
  }) => _vault.sealCredential(key: key, name: name, agent: agent, provider: provider, configDirectory: configDirectory);

  /// See [VaultApi.receiveCredential].
  Future<ReceivedCredential> receiveCredential({
    required String sealed,
    required String name,
    required String kind,
    required bool replace,
  }) => _vault.receiveCredential(sealed: sealed, name: name, kind: kind, replace: replace);

  /// See [VaultApi.hostIdentityKeep].
  Future<void> hostIdentityKeep(String host, HostIdentity identity, {bool replace = false}) =>
      _vault.hostIdentityKeep(host, identity, replace: replace);

  /// See [VaultApi.hostIdentityRead].
  Future<HostIdentity> hostIdentityRead(String host) => _vault.hostIdentityRead(host);

  /// See [VaultApi.hostIdentityPublic].
  Future<HostIdentityPublic> hostIdentityPublic(String host) => _vault.hostIdentityPublic(host);

  /// See [VaultApi.hostIdentities].
  Future<List<String>> hostIdentities() => _vault.hostIdentities();

  /// See [TasksApi.node].
  Future<String> node() => _tasks.node();

  /// See [TasksApi.matrixPort].
  Future<MatrixPort> matrixPort() => _tasks.matrixPort();

  /// See [TasksApi.accountSettings].
  Future<AccountSettings> accountSettings() => _tasks.accountSettings();

  /// See [TasksApi.limitsLine].
  Future<String> limitsLine() => _tasks.limitsLine();

  /// See [TasksApi.refreshTask].
  Future<TaskRefreshed> refreshTask(String task) => _tasks.refreshTask(task);

  /// See [TasksApi.clear].
  Future<Cleared> clear({String? project, bool? dryRun, bool? force}) =>
      _tasks.clear(project: project, dryRun: dryRun, force: force);

  /// See [TasksApi.prune].
  Future<Leftovers> prune({bool apply = false}) => _tasks.prune(apply: apply);

  /// See [TasksApi.removeProject].
  Future<Deletion> removeProject(String name, {bool? dryRun, bool? force}) =>
      _tasks.removeProject(name, dryRun: dryRun, force: force);

  /// See [TasksApi.logsOf].
  Future<List<Log>> logsOf(String task) => _tasks.logsOf(task);

  /// See [TasksApi.readLog].
  Future<List<String>> readLog(String task, String log) => _tasks.readLog(task, log);

  /// See [TasksApi.tailLog].
  Stream<LogChunk> tailLog(String task, String log, {int? last, bool formatted = false}) =>
      _tasks.tailLog(task, log, last: last, formatted: formatted);

  /// See [TasksApi.logBefore].
  Future<LogPage> logBefore(
    String task,
    String log, {
    required String of,
    required int before,
    required int lines,
    bool formatted = false,
  }) => _tasks.logBefore(task, log, of: of, before: before, lines: lines, formatted: formatted);

  /// See [TasksApi.screen].
  Future<Screen> screen(String task, {required int last, bool escapes = false}) =>
      _tasks.screen(task, last: last, escapes: escapes);

  /// See [TasksApi.screenBefore].
  Future<ScreenPage> screenBefore(
    String task, {
    required String of,
    required int before,
    required int lines,
    bool escapes = false,
  }) => _tasks.screenBefore(task, of: of, before: before, lines: lines, escapes: escapes);

  /// See [TasksApi.usage].
  Future<Usage> usage(String task) => _tasks.usage(task);

  /// See [TasksApi.imageSettings].
  Future<ImageSettings> imageSettings(String task) => _tasks.imageSettings(task);

  /// See [TasksApi.firstStart].
  Future<FirstStart> firstStart(String checkout) => _tasks.firstStart(checkout);

  /// See [TasksApi.confirmFirstStart].
  Future<String> confirmFirstStart(String checkout, String hash) => _tasks.confirmFirstStart(checkout, hash);

  /// See [GateApi.gate].
  Future<GateState> gate(String project, {String? upstream, String? repository}) =>
      _gate.gate(project, upstream: upstream, repository: repository);

  /// See [GateApi.pullRequests].
  Future<PullRequestsSeen> pullRequests(String project) => _gate.pullRequests(project);

  /// See [GateApi.watchPullRequests].
  Stream<PullRequestsSeen> watchPullRequests(String project) => _gate.watchPullRequests(project);

  /// See [GateApi.pushToCentral].
  Stream<CentralPushProgress> pushToCentral(String project, {List<String>? repositories}) =>
      _gate.pushToCentral(project, repositories: repositories);

  /// See [GateApi.review].
  Future<PushReview> review(
    String project,
    String name, {
    String? upstream,
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  }) => _gate.review(
    project,
    name,
    upstream: upstream,
    against: against,
    repository: repository,
    ignoreLineEndings: ignoreLineEndings,
  );

  /// See [GateApi.reviewSummary].
  Future<ReviewSummary> reviewSummary(
    String project,
    String name, {
    required String repository,
    required String commit,
  }) => _gate.reviewSummary(project, name, repository: repository, commit: commit);

  /// See [GateApi.reviewPage].
  Future<ReviewPage> reviewPage(
    String project,
    String name, {
    String? upstream,
    String? repository,
    required String commit,
    required String against,
    required bool ignoreLineEndings,
    required String part,
    required int from,
  }) => _gate.reviewPage(
    project,
    name,
    upstream: upstream,
    repository: repository,
    commit: commit,
    against: against,
    ignoreLineEndings: ignoreLineEndings,
    part: part,
    from: from,
  );

  /// See [GateApi.approve].
  Future<ForwardedPush> approve(
    String project,
    String name,
    String? branch, {
    String? upstream,
    String? repository,
    String? commit,
  }) => _gate.approve(project, name, branch, upstream: upstream, repository: repository, commit: commit);

  /// See [GateApi.credentialTryPush].
  Future<TriedPush> credentialTryPush(
    String project, {
    String? repository,
    required String refspec,
    required String source,
    required String id,
  }) => _gate.credentialTryPush(project, repository: repository, refspec: refspec, source: source, id: id);

  /// See [GateApi.reject].
  Future<({bool? told, String? endUnkept})> reject(
    String project,
    String name, {
    required String reviewed,
    String? upstream,
    String? repository,
    String? reason,
  }) => _gate.reject(project, name, reviewed: reviewed, upstream: upstream, repository: repository, reason: reason);

  /// See [GateApi.reviewOpen].
  Future<PushEnd> reviewOpen(String project, RunPlace place) => _gate.reviewOpen(project, place);

  /// See [ClearanceApi.prompts].
  Stream<Prompt> prompts() => _clearance.prompts();

  /// See [ClearanceApi.held].
  Future<List<HeldMessage>> held({String? task}) => _clearance.held(task: task);

  /// See [ClearanceApi.readHeld].
  Future<HeldMessageRead> readHeld(String task, String id) => _clearance.readHeld(task, id);

  /// See [ClearanceApi.release].
  Future<MessageRelease> release(String task, String id, {bool refuse = false, String? reason}) =>
      _clearance.release(task, id, refuse: refuse, reason: reason);

  /// See [ClearanceApi.peers].
  Future<List<TalkPeer>> peers(String task, String project) => _clearance.peers(task, project);

  /// See [ClearanceApi.roomMembers].
  Future<RoomMembers> roomMembers(String project, String conversation) => _clearance.roomMembers(project, conversation);

  /// See [ClearanceApi.joinMessages].
  Future<MessagesJoined> joinMessages(String project, String conversation, String person) =>
      _clearance.joinMessages(project, conversation, person);

  /// See [GateApi.pendingBundle].
  Future<({List<int> bundle, int bytes})> pendingBundle(
    String project,
    String name, {
    String? repository,
    String? branch,
  }) => _gate.pendingBundle(project, name, repository: repository, branch: branch);

  /// See [GateApi.signedMergePrepare].
  Future<PreparedMerge> signedMergePrepare(
    String project,
    String name, {
    required String commit,
    required List<int> bundle,
    required String address,
  }) => _gate.signedMergePrepare(project, name, commit: commit, bundle: bundle, address: address);

  /// See [GateApi.signedMergeMake].
  Future<({String merge, String branch})> signedMergeMake(PreparedMerge prepared, {required String fingerprint}) =>
      _gate.signedMergeMake(prepared, fingerprint: fingerprint);

  /// See [GateApi.landed].
  Future<({bool landed, String commit, String detail, String? endUnkept})> landed(
    String project,
    String name, {
    String? repository,
    required String branch,
  }) => _gate.landed(project, name, repository: repository, branch: branch);

  /// See [SettingsApi.defaultRepositories].
  Future<List<DefaultRepository>> defaultRepositories() => _settings.defaultRepositories();

  /// See [SettingsApi.addToDefault].
  Future<DefaultRepository> addToDefault({String? upstream, String? checkout, String? name}) =>
      _settings.addToDefault(upstream: upstream, checkout: checkout, name: name);

  /// See [SettingsApi.removeFromDefault].
  Future<({bool removed, List<MachineDeployKey> keys})> removeFromDefault(String name) =>
      _settings.removeFromDefault(name);

  /// See [SettingsApi.leaveDefault].
  Future<({bool removed, List<MachineDeployKey> keys})> leaveDefault(String name) => _settings.leaveDefault(name);

  /// See [SettingsApi.projectFileSchema].
  Future<ProjectFileSchema> projectFileSchema() => _settings.projectFileSchema();

  /// See [SettingsApi.checkProjectFile].
  Future<ProjectFileCheck> checkProjectFile(String text) => _settings.checkProjectFile(text);

  /// See [ClearanceApi.messageMembers].
  Future<List<MessageMember>> messageMembers(String project, String conversation) =>
      _clearance.messageMembers(project, conversation);

  /// See [ClearanceApi.moderate].
  Future<TalkPeer> moderate(String task, String project, String name, {bool? held, String? mode}) =>
      _clearance.moderate(task, project, name, held: held, mode: mode);

  /// See [ClearanceApi.tell].
  Future<String> tell(String task, String text) => _clearance.tell(task, text);

  /// See [SettingsApi.destinations].
  Future<List<Destination>> destinations() => _settings.destinations();

  /// See [SettingsApi.writeDestination].
  Future<({Destination destination, bool written})> writeDestination({
    required String name,
    required String upstream,
    String? label,
    String? authHeader,
    String? authPrefix,
    String? authQuery,
    bool dryRun = false,
  }) => _settings.writeDestination(
    name: name,
    upstream: upstream,
    label: label,
    authHeader: authHeader,
    authPrefix: authPrefix,
    authQuery: authQuery,
    dryRun: dryRun,
  );

  /// See [SettingsApi.removeDestination].
  Future<({bool removed, String file})> removeDestination(String name) => _settings.removeDestination(name);

  /// See [SettingsApi.authorizations].
  Stream<AuthorizationNeeded> authorizations() => _settings.authorizations();

  /// See [SettingsApi.authorize].
  Stream<AuthorizeProgress> authorize(String name) => _settings.authorize(name);

  /// See [ClearanceApi.talk].
  Stream<TalkEvent> talk() => _clearance.talk();

  /// See [ClearanceApi.decide].
  Future<String?> decide(Prompt prompt, {required bool allow}) => _clearance.decide(prompt, allow: allow);
}
