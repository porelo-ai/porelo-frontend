import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/egress.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/messaging.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/start_refusals.dart';
import 'package:porelo_frontend/src/app/window_log.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';

import '../features/support/recorded_log.dart';
import '../support/capabilities.dart';
import '../support/said.dart';

/// A backend that is reachable and useless: the socket opens and nothing is ever answered.
class _Wedged implements FleetBackend {
  @override
  SourcesApi get sources => throw UnimplementedError();

  @override
  Future<TakenProject> takeProject(String project) async => const TakenProject();

  @override
  String get label => 'the mock';

  @override
  Future<ServiceInfo> open() async => throw const Disconnected('the fake said nothing');

  @override
  Future<List<Task>> tasks() async => const <Task>[];

  @override
  Future<List<Project>> projects() async => const <Project>[];

  @override
  Stream<List<Task>> watch() => const Stream<List<Task>>.empty();

  @override
  Stream<StartEvent> startTask({
    String? task,
    String? project,
    String? agent,
    bool dryRun = false,
    Mode? mode,
    String? prompt,
    String? model,
    int? maxTurns,
    int? minutes,
    String? repository,
    Map<String, String>? credentials,
    bool? now,
    String? from,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    bool readOnly = false,
    bool allRepositories = false,
    String? conversation,
    String? hostFolder,
    bool insecureAccepted = false,
    String? runtimeNoticeShown,
  }) => const Stream<StartEvent>.empty();

  @override
  Future<Stopped> stopTask(String task) async => throw const Disconnected('nothing there');

  @override
  Future<bool> closeView(String task) async => throw const Disconnected('nothing there');

  @override
  Future<Removed> removeTask(String task, {bool? rescue, bool? force}) async =>
      throw const Disconnected('nothing there');

  @override
  Future<TaskResult> taskResult(String task) => throw UnimplementedError();

  @override
  Future<TaskReports> taskReports(String task, {int? after}) => throw UnimplementedError();

  @override
  Stream<ShownChange> shown(String task) => throw UnimplementedError();

  @override
  Future<Uint8List> shownContent(String task, ShownDraft draft) => throw UnimplementedError();

  @override
  Future<StartProgress> startOrdered({
    required String project,
    required String repository,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    required StartParts parts,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
    String? result,
    Map<String, String> given = const {},
    String? task,
  }) async => throw const Disconnected('nothing there');

  @override
  Future<StartProgress> startAgain({
    required String project,
    required String task,
    String? repository,
    bool noGate = false,
    bool readOnly = false,
    bool allRepositories = false,
  }) async => throw const Disconnected('nothing there');

  @override
  Future<Enrolled> enrollDevice({required String name, required String share, required KeyslotStorage storage}) async =>
      throw const Disconnected('nothing there');

  @override
  Future<List<Keyslot>> keyslots() async => throw const Disconnected('nothing there');

  @override
  Future<Revoked> revokeKeyslot(String id) async => throw const Disconnected('nothing there');

  @override
  Future<UnlockedWithShare> unlockWithShare({required String share, int? minutes}) async =>
      throw const Disconnected('nothing there');

  @override
  Future<List<Log>> logsOf(String task) async => const <Log>[];

  @override
  Future<GateState> gateOf(String projectFile, {String? repository}) async =>
      GateState.from(said(contract.PendingAnswer.fromJson, const <String, dynamic>{}));

  @override
  Future<PushReview> reviewOf(
    String projectFile,
    String name, {
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  }) async => const PushReview();

  @override
  Future<ReviewPage> reviewPageOf(
    String projectFile,
    String name, {
    String? repository,
    required String commit,
    required String against,
    required bool ignoreLineEndings,
    required String part,
    required int from,
  }) async => (files: null, commits: null, text: null, next: null);

  @override
  Future<ReviewSummary> reviewSummaryOf(
    String projectFile,
    String name, {
    required String repository,
    required String commit,
  }) => throw const FeatureNotSupported('ReviewSummary');

  @override
  Future<ForwardedPush> approve(
    String projectFile,
    String name,
    String? branch, {
    String? repository,
    String? commit,
  }) async => ForwardedPush(forwarded: name, branch: branch ?? '');

  @override
  Future<TriedPush> credentialTryPush(
    String project, {
    String? repository,
    required String refspec,
    required String source,
    required String id,
  }) async => throw UnimplementedError();

  @override
  Future<({bool? told, String? endUnkept})> reject(
    String projectFile,
    String name, {
    required String reviewed,
    String? repository,
    String? reason,
  }) async => (told: null, endUnkept: null);

  @override
  Future<PushEnd> pushEnd(String projectFile, String name, {String? repository}) async => throw UnimplementedError();

  @override
  Future<String> tell(String task, String text) async => '';

  @override
  Future<(List<EgressHost>, List<String>, List<RemovedSetting>)> egressOf(
    String projectFile, {
    String? repository,
    String? agent,
  }) async => (const <EgressHost>[], const <String>[], const <RemovedSetting>[]);

  @override
  Future<(List<EgressSet>, List<String>)> egressSets() async => (const <EgressSet>[], const <String>[]);

  @override
  Future<EgressChange> changeEgress(
    String projectFile, {
    List<String>? addSets,
    List<String>? removeSets,
    List<String>? addDomains,
    List<String>? removeDomains,
    bool? dryRun,
    String? repository,
  }) async => EgressChange.from(said(contract.SetEgressAnswer.fromJson, const <String, dynamic>{}));

  @override
  Stream<Prompt> prompts() => const Stream<Prompt>.empty();

  @override
  Future<List<HeldMessage>> messagesHeld({String? task}) async => const <HeldMessage>[];

  @override
  Future<HeldMessageRead> readHeld(String task, String id) async => HeldMessageRead.from(
    said(contract.ReadHeldAnswer.fromJson, const <String, dynamic>{'outcome': 'NO_SUCH_MESSAGE'}),
  );

  @override
  Future<MessageRelease> release(String task, String id, {bool refuse = false, String? reason}) async =>
      MessageRelease.from(said(contract.ReleaseAnswer.fromJson, const <String, dynamic>{'outcome': 'NO_SUCH_MESSAGE'}));

  @override
  Stream<TalkEvent> talk() => const Stream<TalkEvent>.empty();

  @override
  Stream<AuthorizeProgress> authorize(String name) => const Stream<AuthorizeProgress>.empty();

  @override
  Stream<AuthorizationNeeded> authorizations() => const Stream<AuthorizationNeeded>.empty();

  @override
  Stream<PullRequestsSeen> watchPullRequests(String project) => const Stream<PullRequestsSeen>.empty();

  @override
  Stream<CentralPushProgress> pushToCentral(String project, {List<String>? repositories}) =>
      const Stream<CentralPushProgress>.empty();

  @override
  Future<RoomMembers> roomMembers(String project, String conversation) async => throw UnimplementedError();

  @override
  Future<MatrixPort> matrixPort() async => const MatrixPort();

  @override
  Future<MessagesJoined> joinMessages(String project, String conversation, String person) async =>
      throw UnimplementedError();

  @override
  Future<List<MessageMember>> messageMembers(String project, String conversation) async => const <MessageMember>[];

  Future<MachineDeployKey> deployKey(
    String project, {
    String? repository,
    String? upstream,
    bool? readOnly,
    bool renew = false,
  }) async => throw UnimplementedError();

  @override
  Future<List<DefaultRepository>> defaultRepositories() async => const <DefaultRepository>[];

  @override
  Future<DefaultRepository> addToDefault({String? upstream, String? checkout, String? name}) async =>
      throw UnimplementedError();

  @override
  Future<({bool removed, List<MachineDeployKey> keys})> removeFromDefault(String name) async =>
      (removed: false, keys: const <MachineDeployKey>[]);

  @override
  Future<({bool removed, List<MachineDeployKey> keys})> leaveDefault(String name) async =>
      (removed: false, keys: const <MachineDeployKey>[]);

  @override
  Future<({List<int> bundle, int bytes})> pendingBundle(
    String project,
    String name, {
    String? repository,
    String? branch,
  }) async => throw UnimplementedError();

  @override
  Future<({bool landed, String commit, String detail, String? endUnkept})> landed(
    String project,
    String name, {
    String? repository,
    required String branch,
  }) async => throw UnimplementedError();

  @override
  Future<ProjectFileSchema> projectFileSchema() async => throw UnimplementedError();

  @override
  Future<ProjectFileCheck> checkProjectFile(String text) async => throw UnimplementedError();

  @override
  Future<List<TalkPeer>> peers(String task, String project) async => const <TalkPeer>[];

  @override
  Future<TalkPeer> moderate(String task, String project, String name, {bool? held, String? mode}) async =>
      throw UnimplementedError();

  @override
  Future<List<Destination>> destinations() async => const <Destination>[];

  @override
  Future<({Destination destination, bool written})> writeDestination({
    required String name,
    required String upstream,
    String? label,
    String? authHeader,
    String? authPrefix,
    String? authQuery,
    bool dryRun = false,
  }) async => throw UnimplementedError();

  @override
  Future<({bool removed, String file})> removeDestination(String name) async => throw UnimplementedError();

  @override
  Future<String?> decide(Prompt prompt, {required bool allow}) async => null;

  @override
  Future<Screen> screen(String task, {required int last, bool escapes = false}) async =>
      throw const FeatureNotSupported('Screen');

  @override
  Future<ScreenPage> screenBefore(
    String task, {
    required String of,
    required int before,
    required int lines,
    bool escapes = false,
  }) async => throw const FeatureNotSupported('ScreenBefore');

  @override
  Future<Usage> usage(String task) async => throw const FeatureNotSupported('Usage');

  @override
  Future<ImageSettings> imageSettings(String task) async => throw const FeatureNotSupported('ImageSettings');

  @override
  Future<FirstStart> firstStart(String checkout) async => throw const FeatureNotSupported('FirstStart');

  @override
  Future<String> confirmFirstStart(String checkout, String hash) async =>
      throw const FeatureNotSupported('ConfirmFirstStart');

  @override
  Stream<LogChunk> tailLog(String task, String log, {int? last, bool formatted = false}) =>
      const Stream<LogChunk>.empty();

  @override
  Future<LogPage> logBefore(
    String task,
    String log, {
    required String of,
    required int before,
    required int lines,
    bool formatted = false,
  }) => throw UnimplementedError();
  @override
  Future<Widened> widenTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async =>
      throw UnimplementedError();

  @override
  Future<AgentsOnTheMachine> agentsOn() async =>
      (agents: const <Agent>[], failures: const <String, String>{}, shadowed: const <ShadowedAgent>[]);

  @override
  Future<OfferedModels> modelsOn(String provider, {String? agent}) async => throw const FeatureNotSupported('Models');

  @override
  Future<Panicked> panic({bool? dryRun}) async =>
      const Panicked(tasks: <PanickedTask>[], surviving: <String>[], previewed: false);

  @override
  Future<String> node() async => '';

  @override
  Future<String> limitsLine() async => '';

  @override
  Future<AccountSettings> accountSettings() async => _someSettings;

  @override
  Stream<PrepareProgress> prepare(String project, {String? agent, String? rebuild, bool? dryRun}) =>
      const Stream<PrepareProgress>.empty();

  @override
  Future<ClearanceSet> setClearance(String task, String mode, {bool? dryRun}) async =>
      const ClearanceSet(outcome: 'CHANGED', was: 'prompt', now: 'off', detail: '');

  @override
  Future<Narrowed> narrowTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async =>
      const Narrowed(outcome: WidenOutcome.widened, closes: <String>[], persisted: false, detail: '');

  @override
  Future<HeldWork> workHeld(String task) async => const HeldWork(readable: true, changedFiles: 0, unpushedCommits: 0);

  @override
  Future<Synced> syncUpstream(String project, {String? repository}) async =>
      const Synced(outcome: 'MEASURED', behind: 0, measured: true, reason: 'MEASURED', detail: '');

  @override
  Future<TaskRefreshed> refreshTask(String task) async => const TaskRefreshed(outcome: 'UNCHANGED');

  @override
  Future<Restored> restoreBackup(
    String project,
    String bundle, {
    bool? dryRun,
    bool? force,
    String? repository,
  }) async => const Restored(outcome: 'RESTORED', mirror: '', unreviewed: <String>[], detail: '');

  @override
  Future<List<Backup>> backups(String project, {String? repository}) async => const <Backup>[];

  @override
  Future<BackupDeleted> deleteBackup(String project, String bundle, {bool? dryRun}) async =>
      const BackupDeleted(outcome: 'DELETED', fileRemoved: true, refs: 0, detail: '');

  @override
  Future<Health> doctor() async => const Health(probes: <Probe>[], ready: true);

  @override
  Future<Installation> installation() async =>
      const Installation(kind: InstallationKind.minimal, features: <Feature>[]);

  @override
  Future<Providers> providers() async => const Providers(providers: <Provider>[], readable: true);

  @override
  Future<List<ImportableCredential>> importableCredentials() async => const <ImportableCredential>[];

  @override
  Future<Imported> importCredential({String? agent, String? provider, String? configDirectory}) async =>
      const Imported(outcome: 'IMPORTED', name: '', type: '', length: 0, source: '', detail: '');

  @override
  Future<Cleared> clear({String? project, bool? dryRun, bool? force}) async => const Cleared();

  @override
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
  }) async => CredentialDeclared(
    record: CredentialRecord(id: id, instance: instance, kind: kind),
  );

  @override
  Future<CredentialForgotten> credentialForget(String id) async => const CredentialForgotten(forgotten: true);

  @override
  Future<void> credentialRemove(String name) async {}

  @override
  Future<CredentialChecked> credentialCheck(CredentialNeed need) async => const CredentialChecked(outcome: 'READY');

  @override
  Future<List<AdapterInfo>> adapters() async => const <AdapterInfo>[];

  @override
  Future<List<SshKey>> sshKeys() async => const <SshKey>[];

  @override
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint) async => const HostKeyTrusted();

  @override
  Future<SettingsAllowed> allowSettings(String repository, String hash) async =>
      const SettingsAllowed(outcome: 'ALLOWED');

  @override
  Future<Leftovers> prune({bool apply = false}) async => Leftovers(applied: apply);

  @override
  Future<Deletion> removeProject(String project, {bool? dryRun, bool? force}) async => const Deletion(
    outcome: DeleteOutcome.deleted,
    removes: <Removal>[],
    keeps: <String>[],
    unreviewed: <String>[],
    running: <String>[],
    detail: '',
  );

  @override
  Stream<StartEvent> startReview({
    required String checkout,
    required String url,
    String? agent,
    String? text,
    bool online = false,
  }) => const Stream<StartEvent>.empty();

  @override
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    String? from,
    String? reviewOf,
    Future<void>? abandoned,
  }) async =>
      const Readiness(ready: true, outcome: StartOutcome.ready, agent: '', provider: '', credential: '', detail: '');

  @override
  Future<Readiness> canStartTrial({
    required String project,
    String? repository,
    required RunPlace place,
    Future<void>? abandoned,
  }) async => throw const FeatureNotSupported('CanStart');

  @override
  Future<List<AgentSignIn>> agentSignIns() async => throw const FeatureNotSupported('AgentSignIns');

  @override
  Future<SignInStarted> agentSignInStart(String agent, {bool? force, bool? remote, Future<void>? abandoned}) async =>
      throw const FeatureNotSupported('AgentSignInStart');

  @override
  Stream<SignInWaited> agentSignInWait(String agent) =>
      Stream<SignInWaited>.error(const FeatureNotSupported('AgentSignInWait'));

  @override
  Future<List<ProviderModel>> providerModels(String project, {String? repository}) async =>
      throw const FeatureNotSupported('ProviderModels');

  @override
  Future<VaultState> credentials() async =>
      VaultState.from(said(contract.CredentialsAnswer.fromJson, const <String, dynamic>{}));

  @override
  Future<Locked> lock() async => const Locked(keyring: true, wasCached: false, holding: 0);

  @override
  Future<Labelled> labelTask(String task, {String? label}) async => const Labelled(outcome: 'LABELLED', label: '');

  @override
  Future<HandInPart> handIn(
    String task, {
    required String name,
    required int bytes,
    required String sha256,
    required int offset,
    required List<int> part,
  }) async => throw const FeatureNotSupported('HandIn');

  @override
  Future<HandedFile> takeBack(String task, String name) async => throw const FeatureNotSupported('TakeBack');

  @override
  Future<List<HandInEvent>> handIns(String task) async => throw const FeatureNotSupported('HandIns');
}

/// A machine that lists one project nothing has ever run on, and one task belonging to a project
/// it does not list at all.
class _Machine implements FleetBackend {
  @override
  Stream<StartEvent> startReview({
    required String checkout,
    required String url,
    String? agent,
    String? text,
    bool online = false,
  }) => const Stream<StartEvent>.empty();

  @override
  SourcesApi get sources => throw UnimplementedError();

  @override
  Future<TakenProject> takeProject(String project) async => const TakenProject();

  @override
  String get label => 'the mock';

  @override
  Future<ServiceInfo> open() async => ServiceInfo(
    product: 'Porelo',
    version: '0',
    vendor: 'fuin.org',
    contracts: const <String>[],
    capabilities: offersEverything,
  );

  @override
  Future<List<Task>> tasks() async => <Task>[
    Task.from(said(contract.Task.fromJson, const <String, dynamic>{'name': 'porelo-orphan', 'project': 'vanished'})),
  ];

  @override
  Future<List<Project>> projects() async => <Project>[
    Project.from(said(contract.Project.fromJson, const <String, dynamic>{'name': 'never-run', 'tasks': 0})),
    // Counts that do not match what List returned, on purpose: the daemon assembles them from
    // the mirrors and the tasks that exist, and knows about work this end has not matched.
    Project.from(said(contract.Project.fromJson, const <String, dynamic>{'name': 'busy', 'tasks': 7, 'running': 3})),
  ];

  /// How often [watch] was asked for.
  int watches = 0;

  @override
  Stream<List<Task>> watch() {
    watches++;
    return const Stream<List<Task>>.empty();
  }

  @override
  Stream<StartEvent> startTask({
    String? task,
    String? project,
    String? agent,
    bool dryRun = false,
    Mode? mode,
    String? prompt,
    String? model,
    int? maxTurns,
    int? minutes,
    String? repository,
    Map<String, String>? credentials,
    bool? now,
    String? from,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    bool readOnly = false,
    bool allRepositories = false,
    String? conversation,
    String? hostFolder,
    bool insecureAccepted = false,
    String? runtimeNoticeShown,
  }) => const Stream<StartEvent>.empty();

  @override
  Future<Stopped> stopTask(String task) async => throw UnimplementedError();

  @override
  Future<bool> closeView(String task) async => throw UnimplementedError();

  @override
  Future<Removed> removeTask(String task, {bool? rescue, bool? force}) async => throw UnimplementedError();

  @override
  Future<TaskResult> taskResult(String task) => throw UnimplementedError();

  @override
  Future<TaskReports> taskReports(String task, {int? after}) => throw UnimplementedError();

  @override
  Stream<ShownChange> shown(String task) => throw UnimplementedError();

  @override
  Future<Uint8List> shownContent(String task, ShownDraft draft) => throw UnimplementedError();

  @override
  Future<StartProgress> startOrdered({
    required String project,
    required String repository,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    required StartParts parts,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
    String? result,
    Map<String, String> given = const {},
    String? task,
  }) async => throw const Disconnected('nothing there');

  @override
  Future<StartProgress> startAgain({
    required String project,
    required String task,
    String? repository,
    bool noGate = false,
    bool readOnly = false,
    bool allRepositories = false,
  }) async => throw UnimplementedError();

  @override
  Future<Enrolled> enrollDevice({required String name, required String share, required KeyslotStorage storage}) async =>
      throw UnimplementedError();

  @override
  Future<List<Keyslot>> keyslots() async => throw UnimplementedError();

  @override
  Future<Revoked> revokeKeyslot(String id) async => throw UnimplementedError();

  @override
  Future<UnlockedWithShare> unlockWithShare({required String share, int? minutes}) async => throw UnimplementedError();

  @override
  Future<List<Log>> logsOf(String task) async => const <Log>[];

  @override
  Future<GateState> gateOf(String projectFile, {String? repository}) async =>
      GateState.from(said(contract.PendingAnswer.fromJson, const <String, dynamic>{}));

  @override
  Future<PushReview> reviewOf(
    String projectFile,
    String name, {
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  }) async => const PushReview();

  @override
  Future<ReviewPage> reviewPageOf(
    String projectFile,
    String name, {
    String? repository,
    required String commit,
    required String against,
    required bool ignoreLineEndings,
    required String part,
    required int from,
  }) async => (files: null, commits: null, text: null, next: null);

  @override
  Future<ReviewSummary> reviewSummaryOf(
    String projectFile,
    String name, {
    required String repository,
    required String commit,
  }) => throw const FeatureNotSupported('ReviewSummary');

  @override
  Future<ForwardedPush> approve(
    String projectFile,
    String name,
    String? branch, {
    String? repository,
    String? commit,
  }) async => ForwardedPush(forwarded: name, branch: branch ?? '');

  @override
  Future<TriedPush> credentialTryPush(
    String project, {
    String? repository,
    required String refspec,
    required String source,
    required String id,
  }) async => throw UnimplementedError();

  @override
  Future<({bool? told, String? endUnkept})> reject(
    String projectFile,
    String name, {
    required String reviewed,
    String? repository,
    String? reason,
  }) async => (told: null, endUnkept: null);

  @override
  Future<PushEnd> pushEnd(String projectFile, String name, {String? repository}) async => throw UnimplementedError();

  @override
  Future<String> tell(String task, String text) async => '';

  @override
  Stream<Prompt> prompts() => const Stream<Prompt>.empty();

  @override
  Future<List<HeldMessage>> messagesHeld({String? task}) async => const <HeldMessage>[];

  @override
  Future<HeldMessageRead> readHeld(String task, String id) async => HeldMessageRead.from(
    said(contract.ReadHeldAnswer.fromJson, const <String, dynamic>{'outcome': 'NO_SUCH_MESSAGE'}),
  );

  @override
  Future<MessageRelease> release(String task, String id, {bool refuse = false, String? reason}) async =>
      MessageRelease.from(said(contract.ReleaseAnswer.fromJson, const <String, dynamic>{'outcome': 'NO_SUCH_MESSAGE'}));

  @override
  Stream<TalkEvent> talk() => const Stream<TalkEvent>.empty();

  @override
  Stream<AuthorizeProgress> authorize(String name) => const Stream<AuthorizeProgress>.empty();

  @override
  Stream<AuthorizationNeeded> authorizations() => const Stream<AuthorizationNeeded>.empty();

  @override
  Stream<PullRequestsSeen> watchPullRequests(String project) => const Stream<PullRequestsSeen>.empty();

  @override
  Stream<CentralPushProgress> pushToCentral(String project, {List<String>? repositories}) =>
      const Stream<CentralPushProgress>.empty();

  @override
  Future<RoomMembers> roomMembers(String project, String conversation) async => throw UnimplementedError();

  @override
  Future<MatrixPort> matrixPort() async => const MatrixPort();

  @override
  Future<MessagesJoined> joinMessages(String project, String conversation, String person) async =>
      throw UnimplementedError();

  @override
  Future<List<MessageMember>> messageMembers(String project, String conversation) async => const <MessageMember>[];

  Future<MachineDeployKey> deployKey(
    String project, {
    String? repository,
    String? upstream,
    bool? readOnly,
    bool renew = false,
  }) async => throw UnimplementedError();

  @override
  Future<List<DefaultRepository>> defaultRepositories() async => const <DefaultRepository>[];

  @override
  Future<DefaultRepository> addToDefault({String? upstream, String? checkout, String? name}) async =>
      throw UnimplementedError();

  @override
  Future<({bool removed, List<MachineDeployKey> keys})> removeFromDefault(String name) async =>
      (removed: false, keys: const <MachineDeployKey>[]);

  @override
  Future<({bool removed, List<MachineDeployKey> keys})> leaveDefault(String name) async =>
      (removed: false, keys: const <MachineDeployKey>[]);

  @override
  Future<({List<int> bundle, int bytes})> pendingBundle(
    String project,
    String name, {
    String? repository,
    String? branch,
  }) async => throw UnimplementedError();

  @override
  Future<({bool landed, String commit, String detail, String? endUnkept})> landed(
    String project,
    String name, {
    String? repository,
    required String branch,
  }) async => throw UnimplementedError();

  @override
  Future<ProjectFileSchema> projectFileSchema() async => throw UnimplementedError();

  @override
  Future<ProjectFileCheck> checkProjectFile(String text) async => throw UnimplementedError();

  @override
  Future<List<TalkPeer>> peers(String task, String project) async => const <TalkPeer>[];

  @override
  Future<TalkPeer> moderate(String task, String project, String name, {bool? held, String? mode}) async =>
      throw UnimplementedError();

  @override
  Future<List<Destination>> destinations() async => const <Destination>[];

  @override
  Future<({Destination destination, bool written})> writeDestination({
    required String name,
    required String upstream,
    String? label,
    String? authHeader,
    String? authPrefix,
    String? authQuery,
    bool dryRun = false,
  }) async => throw UnimplementedError();

  @override
  Future<({bool removed, String file})> removeDestination(String name) async => throw UnimplementedError();

  @override
  Future<String?> decide(Prompt prompt, {required bool allow}) async => null;
  @override
  Future<(List<EgressHost>, List<String>, List<RemovedSetting>)> egressOf(
    String projectFile, {
    String? repository,
    String? agent,
  }) async => (const <EgressHost>[], const <String>[], const <RemovedSetting>[]);

  @override
  Future<(List<EgressSet>, List<String>)> egressSets() async => (const <EgressSet>[], const <String>[]);

  @override
  Future<EgressChange> changeEgress(
    String projectFile, {
    List<String>? addSets,
    List<String>? removeSets,
    List<String>? addDomains,
    List<String>? removeDomains,
    bool? dryRun,
    String? repository,
  }) async => EgressChange.from(said(contract.SetEgressAnswer.fromJson, const <String, dynamic>{}));

  @override
  Future<Screen> screen(String task, {required int last, bool escapes = false}) async =>
      throw const FeatureNotSupported('Screen');

  @override
  Future<ScreenPage> screenBefore(
    String task, {
    required String of,
    required int before,
    required int lines,
    bool escapes = false,
  }) async => throw const FeatureNotSupported('ScreenBefore');

  @override
  Future<Usage> usage(String task) async => throw const FeatureNotSupported('Usage');

  @override
  Future<ImageSettings> imageSettings(String task) async => throw const FeatureNotSupported('ImageSettings');

  @override
  Future<FirstStart> firstStart(String checkout) async => throw const FeatureNotSupported('FirstStart');

  @override
  Future<String> confirmFirstStart(String checkout, String hash) async =>
      throw const FeatureNotSupported('ConfirmFirstStart');

  @override
  Stream<LogChunk> tailLog(String task, String log, {int? last, bool formatted = false}) =>
      const Stream<LogChunk>.empty();

  @override
  Future<LogPage> logBefore(
    String task,
    String log, {
    required String of,
    required int before,
    required int lines,
    bool formatted = false,
  }) => throw UnimplementedError();
  @override
  Future<Widened> widenTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async =>
      throw UnimplementedError();

  @override
  Future<AgentsOnTheMachine> agentsOn() async =>
      (agents: const <Agent>[], failures: const <String, String>{}, shadowed: const <ShadowedAgent>[]);

  @override
  Future<OfferedModels> modelsOn(String provider, {String? agent}) async => throw const FeatureNotSupported('Models');

  @override
  Future<Panicked> panic({bool? dryRun}) async =>
      const Panicked(tasks: <PanickedTask>[], surviving: <String>[], previewed: false);

  @override
  Future<String> node() async => '';

  /// The limits line this machine gives; null for one that does not answer the call.
  String? limits = '';

  /// What asking for the limits throws instead, where set.
  Exception? limitsFail;

  @override
  Future<String> limitsLine() async {
    if (limitsFail case final fail?) throw fail;
    return limits ?? (throw const FeatureNotSupported('Limits'));
  }

  /// The account settings this machine gives; null for one that does not answer the call.
  AccountSettings? settings = _someSettings;

  @override
  Future<AccountSettings> accountSettings() async => settings ?? (throw const FeatureNotSupported('AccountSettings'));

  @override
  Stream<PrepareProgress> prepare(String project, {String? agent, String? rebuild, bool? dryRun}) =>
      const Stream<PrepareProgress>.empty();

  @override
  Future<ClearanceSet> setClearance(String task, String mode, {bool? dryRun}) async =>
      const ClearanceSet(outcome: 'CHANGED', was: 'prompt', now: 'off', detail: '');

  @override
  Future<Narrowed> narrowTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async =>
      const Narrowed(outcome: WidenOutcome.widened, closes: <String>[], persisted: false, detail: '');

  @override
  Future<HeldWork> workHeld(String task) async => const HeldWork(readable: true, changedFiles: 0, unpushedCommits: 0);

  @override
  Future<Synced> syncUpstream(String project, {String? repository}) async =>
      const Synced(outcome: 'MEASURED', behind: 0, measured: true, reason: 'MEASURED', detail: '');

  @override
  Future<TaskRefreshed> refreshTask(String task) async => const TaskRefreshed(outcome: 'UNCHANGED');

  @override
  Future<Restored> restoreBackup(
    String project,
    String bundle, {
    bool? dryRun,
    bool? force,
    String? repository,
  }) async => const Restored(outcome: 'RESTORED', mirror: '', unreviewed: <String>[], detail: '');

  @override
  Future<List<Backup>> backups(String project, {String? repository}) async => const <Backup>[];

  @override
  Future<BackupDeleted> deleteBackup(String project, String bundle, {bool? dryRun}) async =>
      const BackupDeleted(outcome: 'DELETED', fileRemoved: true, refs: 0, detail: '');

  @override
  Future<Health> doctor() async => const Health(probes: <Probe>[], ready: true);

  @override
  Future<Installation> installation() async =>
      const Installation(kind: InstallationKind.minimal, features: <Feature>[]);

  @override
  Future<Providers> providers() async => const Providers(providers: <Provider>[], readable: true);

  @override
  Future<List<ImportableCredential>> importableCredentials() async => const <ImportableCredential>[];

  @override
  Future<Imported> importCredential({String? agent, String? provider, String? configDirectory}) async =>
      const Imported(outcome: 'IMPORTED', name: '', type: '', length: 0, source: '', detail: '');

  @override
  Future<Cleared> clear({String? project, bool? dryRun, bool? force}) async => const Cleared();

  @override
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
  }) async => CredentialDeclared(
    record: CredentialRecord(id: id, instance: instance, kind: kind),
  );

  @override
  Future<CredentialForgotten> credentialForget(String id) async => const CredentialForgotten(forgotten: true);

  @override
  Future<void> credentialRemove(String name) async {}

  @override
  Future<CredentialChecked> credentialCheck(CredentialNeed need) async => const CredentialChecked(outcome: 'READY');

  @override
  Future<List<AdapterInfo>> adapters() async => const <AdapterInfo>[];

  @override
  Future<List<SshKey>> sshKeys() async => const <SshKey>[];

  @override
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint) async => const HostKeyTrusted();

  @override
  Future<SettingsAllowed> allowSettings(String repository, String hash) async =>
      const SettingsAllowed(outcome: 'ALLOWED');

  @override
  Future<Leftovers> prune({bool apply = false}) async => Leftovers(applied: apply);

  @override
  Future<Deletion> removeProject(String project, {bool? dryRun, bool? force}) async => const Deletion(
    outcome: DeleteOutcome.deleted,
    removes: <Removal>[],
    keeps: <String>[],
    unreviewed: <String>[],
    running: <String>[],
    detail: '',
  );

  @override
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool online = false,
    String? from,
    String? reviewOf,
    Future<void>? abandoned,
  }) async =>
      const Readiness(ready: true, outcome: StartOutcome.ready, agent: '', provider: '', credential: '', detail: '');

  @override
  Future<Readiness> canStartTrial({
    required String project,
    String? repository,
    required RunPlace place,
    Future<void>? abandoned,
  }) async => throw const FeatureNotSupported('CanStart');

  @override
  Future<List<AgentSignIn>> agentSignIns() async => throw const FeatureNotSupported('AgentSignIns');

  @override
  Future<SignInStarted> agentSignInStart(String agent, {bool? force, bool? remote, Future<void>? abandoned}) async =>
      throw const FeatureNotSupported('AgentSignInStart');

  @override
  Stream<SignInWaited> agentSignInWait(String agent) =>
      Stream<SignInWaited>.error(const FeatureNotSupported('AgentSignInWait'));

  @override
  Future<List<ProviderModel>> providerModels(String project, {String? repository}) async =>
      throw const FeatureNotSupported('ProviderModels');

  @override
  Future<VaultState> credentials() async =>
      VaultState.from(said(contract.CredentialsAnswer.fromJson, const <String, dynamic>{}));

  @override
  Future<Locked> lock() async => const Locked(keyring: true, wasCached: false, holding: 0);

  @override
  Future<Labelled> labelTask(String task, {String? label}) async => const Labelled(outcome: 'LABELLED', label: '');

  @override
  Future<HandInPart> handIn(
    String task, {
    required String name,
    required int bytes,
    required String sha256,
    required int offset,
    required List<int> part,
  }) async => throw const FeatureNotSupported('HandIn');

  @override
  Future<HandedFile> takeBack(String task, String name) async => throw const FeatureNotSupported('TakeBack');

  @override
  Future<List<HandInEvent>> handIns(String task) async => throw const FeatureNotSupported('HandIns');
}

/// A backend that answers nothing, for a test that must not reach one.
final aBackendThatRefusesEverything = _Machine();

/// A backend whose socket answers only when the test says so.
class _Slow extends _Wedged {
  final Completer<void> answer = Completer<void>();

  @override
  Future<ServiceInfo> open() async {
    await answer.future;
    return super.open();
  }
}

class _StopReply extends _Wedged {
  _StopReply(this.reply);

  final Map<String, dynamic> reply;

  @override
  Future<Stopped> stopTask(String task) async => Stopped.from(said(contract.StopAnswer.fromJson, reply));
}

class _CannotReach extends _Machine {
  _CannotReach(this.failure);

  final Disconnected failure;

  @override
  String get label => 'orchard';

  @override
  Future<ServiceInfo> open() async => throw failure;
}

class _LiftLosesContact extends _Machine implements ReadsHolds {
  _LiftLosesContact(this.failure);

  final Disconnected failure;

  @override
  String get label => 'orchard';

  @override
  Stream<HostHolds> get holdsSeen => const Stream<HostHolds>.empty();

  @override
  Future<List<String>> liftStartsHold(String kind, String id) async => throw failure;
}

void main() {
  // Harm: a machine that answers reads as gone, and is connected anew without end, for one answer nobody can read.
  test('a watch or a list that cannot be read is said, and the machine stays connected', () async {
    final backend = _Unread();
    final fleet = FleetModel(backend, machine: 'orchard', retryAfter: const Duration(milliseconds: 1));
    addTearDown(fleet.dispose);
    await fleet.connect();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(fleet.reachability, Reachability.connected);
    expect(fleet.status, contains('cut short'));
    expect(backend.opened, 1);
    expect(backend.watches, greaterThan(1), reason: 'it is watched again on the same connection');

    backend.listFails = true;
    await fleet.refresh();
    expect(fleet.reachability, Reachability.connected);
    expect(fleet.status, allOf(contains('cannot read'), contains('no such list')));
    expect(fleet.tasks, isNotEmpty, reason: 'what was read before stays');
  });

  // Harm: Go on returns raw transport details after the status line already gave a plain reason.
  test('Go on losing contact returns the plain refusal and keeps the diagnostic only in the log', () async {
    final scratch = Directory.systemTemp.createTempSync('fleet-go-on-');
    final before = windowLog;
    windowLog = WindowLog(scratch.path, keepPrivate: (_, {directory = false}) async {});
    await windowLog.ready();
    addTearDown(() {
      windowLog = before;
      scratch.deleteSync(recursive: true);
    });
    const failure = Disconnected(
      'SocketException: cannot reach /run/user/1000/porelod.sock: Connection refused',
      reason: DisconnectionReason.socketUnavailable,
    );
    final fleet = FleetModel(_LiftLosesContact(failure), machine: 'orchard', retryAfter: Duration.zero);
    addTearDown(fleet.dispose);
    await fleet.connect();

    final result = await fleet.goOn(const StartsHold(kind: 'restart', id: 'held-work', since: ''));

    expect(result.outcome, GoOn.refused);
    expect(result.words, 'orchard stopped answering: no service answers at its socket.');
    expect(result.words, fleet.status);
    expect(fleet.reachability, Reachability.unreachable);
    for (final raw in ['/run/user', 'SocketException', 'Connection refused']) {
      expect(result.words, isNot(contains(raw)));
      expect(fleet.status, isNot(contains(raw)));
    }
    final log = File('${scratch.path}/${WindowLog.fileName}').readAsStringSync();
    expect(log, contains(result.words));
    expect(log, contains(failure.message));
  });

  // Harm: a daemon failure makes a reached host or a host waiting for a key read as an unreachable computer.
  for (final (state, words) in [
    (HostReachability.reached, 'Reached'),
    (HostReachability.waitingForKey, 'Waiting for your key'),
  ]) {
    test('a daemon connection failure keeps the host state $words and uses a plain reason', () async {
      final fleet = FleetModel(
        _CannotReach(
          const Disconnected(
            'cannot reach /run/user/1000/porelod.sock: Connection refused',
            reason: DisconnectionReason.socketUnavailable,
          ),
        ),
        hostConnection: () => state,
        retryAfter: Duration.zero,
      );
      addTearDown(fleet.dispose);
      await fleet.connect();

      expect(fleet.status, '$words: orchard. Daemon unavailable: no service answers at its socket.');
      expect(fleet.status, isNot(contains('/run/user')));
      expect(fleet.status, isNot(contains('Connection refused')));
    });
  }

  // Harm: a raw transport failure hides which computer is unreachable and why; losing the raw detail prevents
  // diagnosis.
  for (final (failure, words) in [
    (
      const Disconnected(
        'cannot reach /run/user/1000/porelod.sock: Connection refused',
        reason: DisconnectionReason.socketUnavailable,
      ),
      'no service answers at its socket',
    ),
    (
      const Disconnected('GetInfo was not answered within 30 seconds', reason: DisconnectionReason.timedOut),
      'the call was not answered in time',
    ),
    (
      const Disconnected(
        '`ssh` could not be started: ProcessException: No such file or directory',
        reason: DisconnectionReason.relayNotStarted,
      ),
      'the relay program could not be started',
    ),
    (const Disconnected('SocketException: Connection reset by peer'), 'the connection closed'),
    (const RelayDisconnected('ssh: Connection refused at /run/user/1000/porelod.sock', 255), 'the connection closed'),
  ]) {
    for (final lost in [false, true]) {
      test('${lost ? 'a lost contact' : 'an unreachable machine'} says $words and logs the detail', () async {
        final scratch = Directory.systemTemp.createTempSync('fleet-disconnection-');
        final before = windowLog;
        windowLog = WindowLog(scratch.path, keepPrivate: (_, {directory = false}) async {});
        await windowLog.ready();
        addTearDown(() {
          windowLog = before;
          scratch.deleteSync(recursive: true);
        });
        final fleet = FleetModel(
          lost ? _WatchFails(failure) : _CannotReach(failure),
          machine: 'stored-machine-key',
          retryAfter: Duration.zero,
        );
        addTearDown(fleet.dispose);
        await fleet.connect();
        await pumpEventQueue();

        final label = lost ? 'the mock' : 'orchard';
        final expected = '$label ${lost ? 'stopped answering' : 'cannot be reached'}: $words.';
        expect(fleet.status, expected);
        expect(fleet.reachability, Reachability.unreachable);
        for (final raw in ['/run/user', 'Exception', 'Connection refused', 'GetInfo', 'No such file']) {
          expect(fleet.status, isNot(contains(raw)));
        }
        final log = File('${scratch.path}/${WindowLog.fileName}').readAsStringSync();
        expect(log, contains(expected));
        expect(log, contains(failure.message));
        if (lost) expect(fleet.tasks, isNotEmpty, reason: 'a lost connection keeps its last report');
      });
    }
  }

  for (final words in ['This machine is stopped.', 'This transport is unavailable']) {
    for (final lost in [false, true]) {
      test('${lost ? 'a lost contact' : 'a connection refusal'} keeps and logs the setup words once: $words', () async {
        final scratch = Directory.systemTemp.createTempSync('fleet-setup-refusal-');
        final before = windowLog;
        windowLog = WindowLog(scratch.path, keepPrivate: (_, {directory = false}) async {});
        await windowLog.ready();
        addTearDown(() {
          windowLog = before;
          scratch.deleteSync(recursive: true);
        });
        final failure = Disconnected(words, reason: DisconnectionReason.setupRefused);
        final fleet = FleetModel(lost ? _WatchFails(failure) : _CannotReach(failure), retryAfter: Duration.zero);
        addTearDown(fleet.dispose);
        await fleet.connect();
        await pumpEventQueue();

        final about = lost ? 'the mock stopped answering' : 'orchard cannot be reached';
        expect(fleet.status, '$about: ${words.endsWith('.') ? words : '$words.'}');
        final log = File('${scratch.path}/${WindowLog.fileName}').readAsStringSync();
        expect(log, contains(fleet.status));
        expect(RegExp(RegExp.escape(words)).allMatches(log), hasLength(1));
      });
    }
  }

  test('a transport refusal keeps its words without opening the backend', () async {
    final fleet = FleetModel(
      _Machine(),
      prepareConnection: () async => 'Unlock the key before connecting.',
      retryAfter: Duration.zero,
    );
    addTearDown(fleet.dispose);
    await fleet.connect();
    expect(fleet.status, 'the mock cannot be reached: Unlock the key before connecting.');
  });

  test('a stopped distribution keeps the words its setup supplied', () async {
    final fleet = FleetModel(
      _CannotReach(const NotNow('The distribution is stopped.', stopped: true)),
      retryAfter: Duration.zero,
    );
    addTearDown(fleet.dispose);
    await fleet.connect();
    expect(fleet.status, 'The distribution is stopped.');
  });

  // Harm: hiding a surviving helper in the frame leaves it running without an actionable name.
  test('the frame reports the helper that outlived a stop by name', () async {
    final fleet = FleetModel(
      _StopReply({
        'outcome': 'STOPPED',
        'surviving': ['porelo-x-proxy'],
      }),
    );
    addTearDown(fleet.dispose);

    await fleet.stopWork('porelo-demo-shell-1');

    expect(
      fleet.saidAbout('porelo-demo-shell-1'),
      allOf(
        contains('One helper outlived the stop'),
        contains('porelo-x-proxy'),
        contains('killed on the machine by hand'),
      ),
    );
  });

  for (final sample in <String, Map<String, dynamic>>{
    'a string': {'surviving': '0'},
    'a map': {'surviving': <String, dynamic>{}},
    'an absent field': {},
  }.entries) {
    // Harm: an unreported helper count is presented as a confirmed clean stop.
    test('a stop whose survivors come as ${sample.key} is refused whole, never read as clean', () {
      final reply = said(contract.StopAnswer.fromJson, {'outcome': 'STOPPED'}).toJson()
        ..remove('surviving')
        ..addAll(sample.value);
      expect(() => contract.StopAnswer.fromJson(reply), throwsA(isA<contract.BrokenAnswer>()));
    });
  }

  // Harm: what waits for a server with no project to be asked, as reading one of its pages, waits for ever: it is
  // never connected and never unreachable, so its connecting never ends.
  test('a server with no project counts as asked at once, so nothing waits for it for ever', () async {
    final fleet = FleetModel(_Machine(), noProject: true);
    addTearDown(fleet.dispose);
    await fleet.connect();
    var asked = false;
    unawaited(fleet.untilAsked().then((_) => asked = true));
    await Future<void>.delayed(Duration.zero);
    expect(asked, isTrue);
    expect(fleet.reachability, isNot(Reachability.connected), reason: 'nothing on it answers');
  });

  // Harm: a machine's factors are not the ones its waits follow, or a machine that gives none leaves the window with
  // factors another machine gave, unsaid.
  test('the factors a machine gives are kept for it on connecting, and one that gives none is said', () async {
    addTearDown(() => machineLimits.forget('slow-box'));
    final backend = _Machine()..limits = 'services=2.0,machines=2.0';
    final fleet = FleetModel(backend, machine: 'slow-box');
    addTearDown(fleet.dispose);
    await fleet.connect();

    expect(fleet.limitsProblem, isNull);
    expect(machineLimits.lineOf('slow-box'), 'services=2.0,machines=2.0');
    expect(serviceWait(const Duration(seconds: 30), machine: 'slow-box'), const Duration(seconds: 60));
    expect(machineWait(const Duration(seconds: 5), machine: 'slow-box'), const Duration(seconds: 10));
    expect(serviceWait(const Duration(seconds: 30), machine: 'another'), const Duration(seconds: 30));

    // Factors that could not be read are said as such, the ones given before stay, and the machine stays connected.
    backend.limits = 'services=fast';
    await fleet.connect();
    expect(fleet.limitsProblem, contains('cannot read'));
    expect(fleet.reachability, Reachability.connected);
    expect(serviceWait(const Duration(seconds: 30), machine: 'slow-box'), const Duration(seconds: 60));
    backend.limitsFail = const Disconnected('Limits was not answered within 30 seconds');
    await fleet.connect();
    expect(fleet.limitsProblem, contains('did not give them'));
    expect(fleet.reachability, Reachability.connected);
    backend.limitsFail = null;

    backend.limits = null;
    await fleet.connect();
    expect(fleet.limitsProblem, contains('did not give them'));
    expect(fleet.reachability, Reachability.connected);
    expect(machineWait(const Duration(seconds: 5), machine: 'slow-box'), const Duration(seconds: 10));
    expect(machineWait(const Duration(seconds: 5), machine: 'never-read'), const Duration(seconds: 5));
  });

  // Harm: what follows a machine's factors from the start (the planner the window starts) starts on a default after a
  // connection that could not read them, or waits for ever after the machine is let go.
  test('the first factors are waited for until a connection read them, or the machine is let go', () async {
    addTearDown(() => machineLimits.forget('late-box'));
    final backend = _Machine()..limitsFail = const Disconnected('Limits was not answered');
    final fleet = FleetModel(backend, machine: 'late-box');
    var given = false;
    unawaited(fleet.untilLimitsAsked().then((_) => given = true));
    await fleet.connect();
    await Future<void>.delayed(Duration.zero);
    expect(given, isFalse, reason: 'released by a connection that did not read the factors');

    backend.limitsFail = null;
    await fleet.connect();
    await Future<void>.delayed(Duration.zero);
    expect(given, isTrue);
    fleet.dispose();

    final never = FleetModel(_Machine()..limitsFail = const Disconnected('no'), machine: 'late-box');
    var released = false;
    unawaited(never.untilLimitsAsked().then((_) => released = true));
    never.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(released, isTrue, reason: 'a machine let go leaves its waiters waiting');
  });

  // Harm: a machine that does not give the person's account settings runs on settings it never gave, unsaid.
  test('account settings a machine does not give are said and never replaced by a default', () async {
    addTearDown(() => machineSettings.forget('plain-box'));
    final backend = _Machine()..settings = null;
    final fleet = FleetModel(backend, machine: 'plain-box');
    addTearDown(fleet.dispose);
    await fleet.connect();

    expect(fleet.settingsProblem, contains('did not give them'));
    expect(fleet.reachability, Reachability.connected);
    expect(machineSettings.of('plain-box'), isNull);

    backend.settings = _someSettings;
    await fleet.connect();
    expect(fleet.settingsProblem, isNull);
    expect(machineSettings.of('plain-box'), _someSettings);
  });

  // What asks a machine just added waits for this, rather than a socket that is not open yet.
  test('waiting until a machine was asked ends only once connecting is over', () async {
    final backend = _Slow();
    final fleet = FleetModel(backend);
    unawaited(fleet.connect());
    var over = false;
    unawaited(fleet.untilAsked().then((_) => over = true));
    // Something else changing meanwhile is not the end of connecting.
    fleet.say('something else happened');
    await Future<void>.delayed(Duration.zero);
    expect(over, isFalse, reason: 'it ended while the machine was still being connected to');

    backend.answer.complete();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(over, isTrue);
    expect(fleet.reachability, Reachability.unreachable);
    fleet.dispose();
  });

  test('a backend that never answers reads as not connected, and says why', () async {
    // Otherwise the frame sits on "asking the backend what is here" for ever, which is the one
    // state a person can neither act on nor understand.
    final fleet = FleetModel(_Wedged());

    await fleet.connect();

    expect(fleet.reachability, Reachability.unreachable);
    expect(fleet.status, 'the mock cannot be reached: the connection closed.');
    fleet.dispose();
  });

  // Harm: a removed task's planning offer stays kept, or a refused removal drops the offer of a task still there.
  test('only a removal the machine confirmed is told, by the container it named', () async {
    final told = <String>[];
    final fleet = FleetModel(_Removing(removes: true), onRemoved: told.add);
    await fleet.connect();

    await fleet.removeWork('porelo-demo-st1');
    expect(told, ['porelo-demo-st1']);

    final refusing = FleetModel(_Removing(removes: false), onRemoved: told.add);
    await refusing.connect();
    await refusing.removeWork('porelo-demo-st2');
    expect(told, ['porelo-demo-st1'], reason: 'a refused removal keeps the task');
    fleet.dispose();
    refusing.dispose();
  });

  // Harm: a work tile's restart refused for a missing sign-in fails without a word, or says the wire's type name, and
  // the person does not know which agent needs signing in, or where.
  test('a restart refused for a missing sign-in says which agent on which machine', () async {
    final fleet = FleetModel(_SignInNeeded(), machine: 'build-host');
    await fleet.connect();
    final task = fleet.tasks.single;

    await fleet.startAgain(task);

    expect(fleet.status, contains('claude is not signed in on build-host'));
    expect(fleet.status, isNot(contains('SignInNeeded')));
    fleet.dispose();
  });

  // Harm: a fault on the way to the machine, a timeout among them, is said as Start's refusal and swallowed, so
  // the person reads a refusal the machine never gave.
  test('a restart that times out is no refusal: the timeout goes on as before', () async {
    final fleet = FleetModel(_SignInNeeded(fails: TimeoutException('Start')), machine: 'build-host');
    await fleet.connect();

    await expectLater(fleet.startAgain(fleet.tasks.single), throwsA(isA<TimeoutException>()));
    expect(fleet.status, isNot(contains('was not started')));
    fleet.dispose();
  });

  test('connecting again does not hear the same question twice', () async {
    // A dropped tunnel reconnects; every reconnect listening once more would redraw the whole
    // frame once more for every question, for as long as the window is open.
    final fleet = FleetModel(_Machine());
    await fleet.connect();
    await fleet.connect();
    var heard = 0;
    fleet.addListener(() => heard++);

    fleet.clearance.forget(
      Prompt.from(said(contract.PromptsAnswer.fromJson, const <String, dynamic>{'task': 't', 'key': 'k'})),
    );

    expect(heard, 1);
    fleet.dispose();
  });

  test('a project that has never run anything is listed, and so is orphaned work', () async {
    // Two things a derived list gets wrong in opposite directions: it cannot show a project with
    // no tasks at all, and it would silently drop work whose project the daemon no longer lists.
    final fleet = FleetModel(_Machine());

    await fleet.connect();

    // Harm: a task's orphan group must not become a project offered to project-scoped APIs.
    expect(fleet.listedProjects.map((project) => project.name), ['never-run', 'busy']);
    expect(fleet.projects.map((project) => project.name), containsAll(<String>['never-run', 'vanished']));
    final vanished = fleet.projects.firstWhere((project) => project.name == 'vanished');
    expect(vanished.tasks, hasLength(1));
    expect(vanished.canBeActedOn, isFalse);
    fleet.dispose();
  });

  test('how much work a project has is the daemon count, not one made up here', () async {
    // Projects lists every project, not only the busy ones, and gives both numbers rather than
    // leaving one to be inferred. Counting the tasks this end happened to match would report
    // nothing for a project whose work it could not pair up.
    final fleet = FleetModel(_Machine());

    await fleet.connect();

    final busy = fleet.projects.firstWhere((project) => project.name == 'busy');
    expect(busy.howMuchWork, 7);
    expect(busy.running, 3);
    expect(busy.tasks, isEmpty);
    fleet.dispose();
  });

  // Harm: a machine whose Porelo has no Watch is asked for one again every few seconds, for as long as the window is
  // open, and its status line repeats that it cannot push changes.
  test('a watch the machine cannot serve is not asked for again', () async {
    final backend = _WithoutWatch();
    final fleet = FleetModel(backend, retryAfter: const Duration(milliseconds: 5));
    await fleet.connect();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(backend.watches, 1);
    expect(fleet.liveUpdates, isFalse);
    fleet.dispose();
  });

  // Harm: a watch the machine ended is never opened again, and nothing it says reaches the window until a restart.
  test('a watch the machine ended is opened again after a pause', () async {
    final backend = _Machine();
    final fleet = FleetModel(backend, retryAfter: const Duration(milliseconds: 5));
    await fleet.connect();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(backend.watches, greaterThan(1));
    fleet.dispose();
  });

  group('a watch that failed', () {
    // As porelod answers once the podman ps it reads with was ended from outside.
    const ended = DaemonRefusal('Failed', <String, dynamic>{'message': 'podman ps ended with exit code 143'});

    void onFakeTime(
      _WatchScript backend,
      void Function(FakeAsync time, FleetModel fleet, List<int> Function() pauses) body,
    ) => fakeAsync((time) {
      backend.now = () => time.elapsed;
      final fleet = FleetModel(backend);
      unawaited(fleet.connect());
      time.flushMicrotasks();
      body(time, fleet, () {
        final at = backend.watchedAt;
        return <int>[for (var each = 1; each < at.length; each++) (at[each] - at[each - 1]).inSeconds];
      });
      fleet.dispose();
      time.elapse(const Duration(hours: 1));
      expect(time.pendingTimers, isEmpty);
    });

    // Harm: the window shows old tasks until it is restarted, or a machine that refuses is asked in a tight loop.
    for (final error in const <Object>[ended, UnreadableAnswer('cut short')]) {
      test('is opened again after a pause that doubles up to a minute: $error', () {
        final before = windowLog;
        final log = windowLog = RecordedLog();
        addTearDown(() => windowLog = before);
        onFakeTime(_WatchScript((_) => Stream<List<Task>>.error(error)), (time, fleet, pauses) {
          var said = 0;
          var last = '';
          fleet.addListener(() {
            if (fleet.status != last && fleet.status.startsWith('Watching failed')) said++;
            last = fleet.status;
          });
          expect(fleet.status, startsWith('Watching failed'));
          fleet.say('something else');
          time.elapse(const Duration(minutes: 5));
          expect(pauses(), <int>[2, 4, 8, 16, 32, 60, 60, 60]);
          expect(said, 0, reason: 'a row of failures is said once');
          expect(log.lines.where((each) => each.contains('Watching failed')), hasLength(9));
          expect(fleet.liveUpdates, isFalse);
          expect(fleet.watchesAgain, isTrue);
          expect(fleet.reachability, Reachability.connected);
        });
      });
    }

    // Harm: one failure long ago keeps every later one unwatched for a minute, or the tasks wait for a Refresh.
    test('shows the tasks of the next one, whose list sets the pause back', () {
      final open = StreamController<List<Task>>();
      onFakeTime(_WatchScript((count) => count == 4 ? open.stream : Stream<List<Task>>.error(ended)), (
        time,
        fleet,
        pauses,
      ) {
        time.elapse(const Duration(seconds: 14));
        expect(pauses(), <int>[2, 4, 8]);
        open.add(<Task>[
          Task.from(said(contract.Task.fromJson, const <String, dynamic>{'name': 'porelo-new', 'project': 'busy'})),
        ]);
        time.flushMicrotasks();
        expect(fleet.tasks.map((each) => each.name), <String>['porelo-new']);
        expect(fleet.liveUpdates, isTrue);
        expect(fleet.watchesAgain, isFalse);
        open.addError(ended);
        unawaited(open.close());
        time.elapse(const Duration(seconds: 6));
        expect(pauses(), <int>[2, 4, 8, 2, 4]);
      });
    });

    // Harm: a person who presses Refresh still waits up to a minute for the machine to be watched.
    test('is opened at once by Refresh, which sets the pause back, and not by a quiet one', () {
      var fails = true;
      final open = StreamController<List<Task>>();
      final backend = _WatchScript((_) => fails ? Stream<List<Task>>.error(ended) : open.stream);
      onFakeTime(backend, (time, fleet, pauses) {
        time.elapse(const Duration(seconds: 70));
        final before = backend.watches;
        unawaited(fleet.refresh(quietly: true));
        time.flushMicrotasks();
        expect(backend.watches, before);
        unawaited(fleet.refresh());
        time.flushMicrotasks();
        expect(backend.watches, before + 1);
        time.elapse(const Duration(seconds: 2));
        expect(backend.watches, before + 2, reason: 'the first pause again');
        fails = false;
        unawaited(fleet.refresh());
        time.flushMicrotasks();
        open.add(const <Task>[]);
        time.flushMicrotasks();
        expect(fleet.liveUpdates, isTrue);
        final live = backend.watches;
        unawaited(fleet.refresh());
        time.elapse(const Duration(minutes: 5));
        expect(backend.watches, live, reason: 'the one that is live stays');
      });
    });

    // Harm: between a watch's error and its end the tasks read as live, and where the end never comes nobody watches.
    test('counts as over at its error, though its end never comes', () {
      final first = StreamController<List<Task>>();
      final backend = _WatchScript((count) => count == 1 ? first.stream : StreamController<List<Task>>().stream);
      onFakeTime(backend, (time, fleet, pauses) {
        first.add(const <Task>[]);
        time.flushMicrotasks();
        expect(fleet.liveUpdates, isTrue);
        first.addError(ended);
        time.flushMicrotasks();
        expect(fleet.liveUpdates, isFalse);
        expect(fleet.watchesAgain, isTrue);
        time.elapse(const Duration(minutes: 5));
        expect(pauses(), <int>[2]);
      });
    });

    // Harm: each press of Refresh breaks off the watch that is being opened, so the machine is never watched.
    test('is opened once by Refresh, however often it is pressed before a list arrives', () {
      final backend = _WatchScript(
        (count) => count == 1 ? Stream<List<Task>>.error(ended) : StreamController<List<Task>>().stream,
      );
      onFakeTime(backend, (time, fleet, pauses) {
        for (var press = 0; press < 3; press++) {
          unawaited(fleet.refresh());
          time.flushMicrotasks();
        }
        time.elapse(const Duration(minutes: 5));
        expect(backend.watches, 2);
      });
    });

    // Harm: a machine is watched twice while the window connects to it again.
    test('leaves no timer behind that watches beside the reconnect', () {
      for (final error in const <Object?>[null, ended]) {
        final first = StreamController<List<Task>>();
        final backend = _WatchScript((count) => count == 1 ? first.stream : StreamController<List<Task>>().stream);
        onFakeTime(backend, (time, fleet, pauses) {
          final reads = backend.reads = Completer<void>();
          unawaited(fleet.refresh());
          time.flushMicrotasks();
          reads.completeError(const Disconnected('gone'));
          time.flushMicrotasks();
          expect(fleet.reachability, Reachability.unreachable);
          final slow = backend.reads = Completer<void>();
          time.elapse(const Duration(seconds: 1));
          if (error != null) first.addError(error);
          unawaited(first.close());
          time.elapse(const Duration(seconds: 30));
          expect(fleet.reachability, Reachability.connected);
          expect(backend.watches, 1, reason: 'the reconnect still reads what is there');
          slow.complete();
          time.elapse(const Duration(minutes: 5));
          expect(backend.watches, 2);
        });
      }
    });

    // Harm: every lost connection is answered by two tries, and the machine is watched twice.
    test('by a lost connection is left to the reconnect', () {
      final backend = _WatchScript((_) => Stream<List<Task>>.error(const Disconnected('gone')));
      onFakeTime(backend, (time, fleet, pauses) {
        time.elapse(const Duration(seconds: 10));
        expect(backend.opened, 6);
        expect(backend.watches, 6);
      });
    });

    // Harm: a window closed while a watch waited to be opened again keeps asking its machine for one.
    test('is not opened again once the machine is let go', () {
      final backend = _WatchScript((_) => Stream<List<Task>>.error(ended));
      onFakeTime(backend, (time, fleet, pauses) => time.elapse(const Duration(seconds: 3)));
      expect(backend.watches, 2);
    });
  });

  // Harm: a window closed while a watch waited to be opened again keeps asking its machine for one.
  test('a watch waiting to be opened again is not opened once the machine is let go', () async {
    final backend = _Machine();
    final fleet = FleetModel(backend, retryAfter: const Duration(milliseconds: 40));
    await fleet.connect();
    // The first watch has ended, and its reopening waits.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final before = backend.watches;
    fleet.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(backend.watches, before);
  });

  // Harm: a watch opened again that sends nothing at first leaves the projects as they were read before it ended.
  test('a watch opened again reads the projects anew', () async {
    final backend = _ProjectsCounted();
    final fleet = FleetModel(backend, retryAfter: const Duration(milliseconds: 20));
    await fleet.connect();
    final before = backend.projectsRead;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(backend.projectsRead, greaterThan(before));
    fleet.dispose();
  });

  // Harm: a machine that is shut down refuses the read a change asked for, and the window reports a fault of its own.
  test('a machine that refuses to list its projects again keeps those read before', () async {
    final backend = _ProjectsRefused();
    final uncaught = <Object>[];
    late final FleetModel fleet;
    late final int before;
    await runZonedGuarded(() async {
      fleet = FleetModel(backend, retryAfter: const Duration(milliseconds: 5));
      await fleet.connect();
      before = fleet.projects.length;
      backend.refuses = true;
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }, (error, _) => uncaught.add(error));
    expect(backend.refused, isPositive);
    expect(uncaught, isEmpty);
    expect(before, isPositive);
    expect(fleet.projects, hasLength(before));
    fleet.dispose();
  });
}

/// A machine whose one project lists one task, and whose Start refuses it because its agent is not signed in.
class _SignInNeeded extends _Machine {
  _SignInNeeded({this.fails});

  /// What Start fails with in place of its refusal, where set.
  final Object? fails;

  @override
  Future<List<Project>> projects() async => <Project>[
    Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'demo',
        'file': '/srv/demo/project.yml',
        'tasks': 1,
      }),
    ),
  ];

  @override
  Future<List<Task>> tasks() async => <Task>[
    Task.from(
      said(contract.Task.fromJson, const <String, dynamic>{
        'name': 'porelo-demo-fix',
        'task': 'fix',
        'project': 'demo',
      }),
    ),
  ];

  @override
  Future<StartProgress> startAgain({
    required String project,
    required String task,
    String? repository,
    bool noGate = false,
    bool readOnly = false,
    bool allRepositories = false,
  }) async =>
      throw fails ?? startRefusalSaid(const DaemonRefusal('SignInNeeded', <String, dynamic>{'agent': 'claude'}));
}

/// A machine whose watch fails with [error] and then ends.
class _WatchFails extends _Machine {
  _WatchFails(this.error);

  final Object error;

  @override
  Stream<List<Task>> watch() {
    watches++;
    return Stream<List<Task>>.error(error);
  }
}

/// A machine whose each watch is what [script] makes of its number, and the time each was asked at.
class _WatchScript extends _Machine {
  _WatchScript(this.script);

  final Stream<List<Task>> Function(int count) script;
  Duration Function() now = () => Duration.zero;
  final watchedAt = <Duration>[];
  int opened = 0;

  /// What the reading of the tasks waits for, where set.
  Completer<void>? reads;

  @override
  Future<List<Task>> tasks() async {
    await reads?.future;
    return super.tasks();
  }

  @override
  Future<ServiceInfo> open() {
    opened++;
    return super.open();
  }

  @override
  Stream<List<Task>> watch() {
    watches++;
    watchedAt.add(now());
    return script(watches);
  }
}

/// A machine whose watch ends at once and whose project list is counted.
class _ProjectsCounted extends _Machine {
  int projectsRead = 0;

  @override
  Future<List<Project>> projects() {
    projectsRead++;
    return super.projects();
  }
}

/// A machine that lists its projects until it [refuses], as one does while it is shut down.
class _ProjectsRefused extends _Machine {
  bool refuses = false;
  int refused = 0;

  @override
  Future<List<Project>> projects() async {
    if (!refuses) return super.projects();
    refused++;
    throw const DaemonRefusal('Failed');
  }
}

/// A machine whose Porelo is older than `Watch`.
class _WithoutWatch extends _Machine {
  @override
  Stream<List<Task>> watch() {
    watches++;
    return Stream<List<Task>>.error(const FeatureNotSupported('Watch'));
  }
}

/// A machine whose removals are confirmed, or refused as holding work.
class _Removing extends _Machine {
  _Removing({required this.removes});

  final bool removes;

  @override
  Future<Removed> removeTask(String task, {bool? rescue, bool? force}) async => Removed.from(
    said(contract.RemoveAnswer.fromJson, <String, dynamic>{
      'outcome': removes ? 'REMOVED' : 'HOLDS_WORK',
      'removed': removes,
    }),
  );
}

/// Account settings a stand-in machine gives.
const _someSettings = AccountSettings(
  certificateDays: 7,
  cardDays: 30,
  renewNoticeDays: 7,
  askedAboutDays: 7,
  keptDays: 30,
);

/// Answers its watch, and its projects where told, with what cannot be read.
class _Unread extends _Machine {
  int opened = 0;
  bool listFails = false;

  @override
  Future<ServiceInfo> open() {
    opened++;
    return super.open();
  }

  @override
  Future<List<Project>> projects() async =>
      listFails ? throw const UnreadableAnswer('no such list') : await super.projects();

  @override
  Stream<List<Task>> watch() {
    watches++;
    return Stream<List<Task>>.error(const UnreadableAnswer('cut short'));
  }
}
