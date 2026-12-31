// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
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
import 'package:porelo_frontend/src/wire/backend.dart';
import 'package:porelo_frontend/src/wire/daemon_transport.dart';
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// Every answer of the machine the interface is worked on with, read by the generated clients: one they cannot read
/// would show a person a lost connection where a real machine answers.
void main() {
  late MockMachine machine;
  late DaemonTransport transport;

  Future<void> stand([String situation = 'work']) async {
    final daemon = MockDaemon();
    await daemon.start();
    machine = MockMachine(daemon, situation: situation, pace: Duration.zero);
    addTearDown(() async {
      await machine.close();
      await daemon.stop();
    });
    transport = DaemonTransport(
      Backend(socketPath: daemon.socketPath, label: 'mock'),
      within: const Duration(seconds: 10),
    );
  }

  Matcher refused(String name, [Map<String, Object?>? parameters]) {
    final named = isA<ContractError>().having((each) => each.name, 'name', name);
    return parameters == null ? named : named.having((each) => each.parameters, 'parameters', parameters);
  }

  const shell = 'porelo-checkout-shell';

  test('what it says of its machine and its projects', () async {
    await stand();
    final control = TaskControlClient(transport);
    final host = MachineClient(transport);
    expect((await control.agents(const AgentsRequest())).agents, hasLength(2));
    expect((await control.projects(const ProjectsRequest())).projects.map((each) => each.name), [
      'checkout',
      'billing',
      'never-run',
      'moved-away',
    ]);
    expect((await control.canStart(const CanStartRequest())).ready, isTrue);
    expect((await host.doctor(const DoctorRequest())).ready, isTrue);
    expect((await host.node(const NodeRequest())).id, startsWith('mock-'));
    expect((await host.folder(const FolderRequest())).entries.map((each) => each.name), ['locked', 'src']);
    expect((await host.checkout(const CheckoutRequest(path: '/home/person/src/app'))).branch, 'main');
    expect((await AgentsClient(transport).providers(const ProvidersRequest())).providers, hasLength(2));

    final projects = ProjectsClient(transport);
    const bundle = '/srv/checkout/backups/before-sync.bundle';
    expect((await projects.backups(const BackupsRequest(project: 'checkout'))).backups, hasLength(2));
    expect(
      (await projects.restoreBackup(const RestoreBackupRequest(project: 'checkout', bundle: bundle))).outcome,
      'HOLDS_WORK',
    );
    expect(
      (await projects.deleteBackup(const DeleteBackupRequest(project: 'checkout', bundle: bundle))).outcome,
      'DELETED',
    );
    expect((await projects.syncUpstream(const SyncUpstreamRequest(project: 'checkout'))).behind, 3);
    const checkout = '/home/person/src/app';
    final first = await projects.firstStart(const FirstStartRequest(checkout: checkout));
    expect(first.outcome, 'ASK_NEW');
    await projects.confirmFirstStart(ConfirmFirstStartRequest(checkout: checkout, hash: first.hash));
    expect((await projects.firstStart(const FirstStartRequest(checkout: checkout))).outcome, 'KNOWN');
    for (final (name, outcome) in [('never-run', 'DELETED'), ('nothing', 'NO_SUCH_PROJECT')]) {
      expect((await projects.removeProject(RemoveProjectRequest(name: name))).outcome, outcome);
    }
  });

  test('a task is listed, watched, started, stopped and removed', () async {
    await stand();
    final control = TaskControlClient(transport);
    expect((await control.list(const ListRequest())).tasks, hasLength(8));
    final watched = StreamIterator(control.watchStream(const WatchRequest()));
    expect(await watched.moveNext(), isTrue);
    expect(watched.current.tasks.first.name, shell);

    expect((await control.stop(const StopRequest(task: shell))).outcome, 'STOPPED');
    expect(await watched.moveNext(), isTrue);
    expect((watched.current.tasks.first.running, watched.current.tasks.first.startAction), (false, 'RESUME'));
    await watched.cancel();
    final again = await control.startStream(const StartRequest(task: 'shell', project: 'checkout')).toList();
    expect((again.last.action, again.last.exitCode), ('RESUME', 0));

    final run = await control
        .startStream(const StartRequest(task: 'new', project: 'checkout', prompt: 'Say hello', steps: true))
        .toList();
    expect((run.last.container, run.last.exitCode), ('porelo-checkout_new', 0));
    final row = (await control.list(const ListRequest())).tasks.last;
    expect((row.prompt, row.workspace, row.place?.gatePush?.name), ('Say hello', 'own', 'new'));
    expect((await control.remove(const RemoveRequest(task: 'porelo-checkout_new'))).removed, isTrue);
    await expectLater(
      control.startStream(const StartRequest(task: 'migrate', project: 'nowhere')),
      emitsError(refused('EarlierWorkWaits')),
    );
  });

  test('what is done to a task and what it holds', () async {
    await stand();
    final care = TaskCareClient(transport);
    expect((await care.label(const LabelRequest(task: shell, label: 'mine'))).outcome, 'LABELLED');
    expect((await care.workHeld(const WorkHeldRequest(task: shell))).changedFiles, 3);
    expect((await care.imageSettings(const ImageSettingsRequest(task: shell))).baseImage.value, 'ubuntu:26.04');
    expect((await care.refreshTask(const RefreshTaskRequest(task: shell))).outcome, 'UNCHANGED');
    final built = await care.prepareStream(const PrepareRequest(project: 'checkout')).toList();
    expect((built.first.line, built.first.outcome), ('STEP 1/6: FROM ubuntu:24.04', null));
    expect((built.last.line, built.last.outcome, built.last.rebuild), (null, 'PREPARED', 'CACHED'));

    final files = TaskFilesClient(transport);
    final bytes = utf8.encode('hello');
    final given = await files.handIn(
      HandInRequest(
        task: shell,
        name: 'note.txt',
        bytes: bytes.length,
        sha256: '${crypto.sha256.convert(bytes)}',
        offset: 0,
        part: base64.encode(bytes),
      ),
    );
    expect(given.file?.name, 'note.txt');
    await files.takeBack(const TakeBackRequest(task: shell, name: 'note.txt'));
    expect((await files.handIns(const HandInsRequest(task: shell))).record.map((each) => each.event), [
      'given',
      'taken back',
    ]);

    machine
      ..report(shell, 'info', 'halfway')
      ..show(shell, 'text', bytes);
    final reports = TaskReportsClient(transport);
    expect((await reports.reports(const ReportsRequest(task: shell))).reports.single.text, 'halfway');
    expect((await reports.shownStream(const ShownRequest(task: shell)).first).drafts.single.number, 1);
    expect((await reports.shownContent(const ShownContentRequest(task: shell, number: 1))).more, isFalse);

    final panic = await care.panic(const PanicRequest());
    expect((panic.tasks.length, panic.hold?.kind), (6, 'emergency'));
    expect((await care.liftStartsHold(LiftStartsHoldRequest(kind: 'emergency', id: panic.hold!.id))).listed, isEmpty);
  });

  test('its logs and its recordings', () async {
    await stand();
    machine.recordScreen(shell, ['one', 'two', 'three']);
    final control = TaskControlClient(transport);
    final history = TaskHistoryClient(transport);
    expect((await history.logs(const LogsRequest(task: shell))).logs, hasLength(4));
    final tail = await control.tailStream(const TailRequest(task: shell, log: 'gate.log', last: 1)).toList();
    final before = await history.logBefore(
      LogBeforeRequest(task: shell, log: 'gate.log', of: tail.single.of, before: tail.single.offset, lines: 10),
    );
    expect((before.lines.length, before.atStart), (2, true));
    final screen = await control.screen(const ScreenRequest(task: shell, last: 1));
    expect(screen.lines, ['three']);
    final earlier = await history.screenBefore(
      ScreenBeforeRequest(task: shell, of: screen.of, before: screen.end!, lines: 2),
    );
    expect(earlier.lines, ['two', 'three']);
    await expectLater(
      history.logBefore(const LogBeforeRequest(task: shell, log: 'gate.log', of: 'other', before: 0, lines: 1)),
      throwsA(refused('NoSuchLog', {'task': shell, 'log': 'gate.log'})),
    );
  });

  test('what waits at the gate is reviewed and decided', () async {
    await stand();
    final gate = GateClient(transport);
    final waiting = (await gate.pending(const PendingRequest(project: 'checkout'))).pending;
    expect(waiting.map((each) => each.name), ['migrate', 'drop-dead-code']);
    final PendingPush(:name, :commit) = waiting.first;
    machine.reviewPageSize = 1;
    final review = await gate.review(ReviewRequest(project: 'checkout', name: name));
    expect((review.files.length, review.paged?.files), (1, 2));
    final page = await gate.reviewPage(
      ReviewPageRequest(
        project: 'checkout',
        name: name,
        commit: commit,
        against: '',
        ignoreLineEndings: false,
        part: 'files',
        from: review.paged!.filesNext!,
      ),
    );
    expect(page.files?.single.path, 'test/money_test.dart');
    expect(
      (await gate.reviewSummary(
        ReviewSummaryRequest(project: 'checkout', repository: 'checkout', name: name, commit: commit),
      )).runs.single.completeness,
      'partial',
    );
    expect(
      (await gate.reviewOpen(
        ReviewOpenRequest(
          project: 'checkout',
          place: Place(gatePush: GatePush(name: name)),
        ),
      )).decision,
      'OPEN',
    );
    expect((await gate.approve(ApproveRequest(project: 'checkout', name: name, branch: 'fix'))).branch, 'fix');
    expect(
      (await gate.reject(const RejectRequest(project: 'checkout', name: 'drop-dead-code', reviewed: '7f21b0e'))).told,
      isTrue,
    );
    expect((await gate.landed(const LandedRequest(project: 'checkout', name: 'gone', branch: 'main'))).landed, isTrue);
  });

  test('a pull request and a push to central', () async {
    await stand('pull-request');
    final gate = GateClient(transport);
    const project = 'checkout';
    expect((await gate.pullRequests(const PullRequestsRequest(project: project))).pullRequests, hasLength(1));
    final watched = StreamIterator(gate.watchPullRequestsStream(const WatchPullRequestsRequest(project: project)));
    expect(await watched.moveNext(), isTrue);
    machine.mergePullRequest();
    expect(await watched.moveNext(), isTrue);
    expect(watched.current.ended.single.state, 'merged');
    await watched.cancel();

    await stand('central-ahead');
    final pushed = await GateClient(transport)
        .pushToCentralStream(const PushToCentralRequest(project: project))
        .toList();
    expect(pushed.map((each) => each.stage), ['reading', 'pushing', 'pushed', null]);
    expect(pushed.last.pushed, ['payments-api']);
    final own = (await TaskControlClient(transport).projects(const ProjectsRequest())).projects.first.repositories;
    expect(own.last.central, 'up-to-date');
  });

  test('what a task may reach, and a blocked connection', () async {
    await stand();
    final egress = EgressClient(transport);
    expect((await egress.sets(const SetsRequest())).sets, hasLength(3));
    expect((await egress.egress(const EgressRequest(project: 'checkout', agent: 'an-agent'))).hosts, hasLength(4));
    expect(
      (await egress.setEgress(const SetEgressRequest(project: 'checkout', addSets: ['forges']))).opens,
      hasLength(2),
    );
    const domains = ['api.example.test'];
    expect(
      (await egress.widenTask(const WidenTaskRequest(task: shell, domains: domains, scope: 'RUN'))).outcome,
      'WIDENED',
    );
    expect(
      (await egress.narrowTask(const NarrowTaskRequest(task: shell, domains: domains, scope: 'RUN'))).outcome,
      'NARROWED',
    );
    await expectLater(
      egress.narrowTask(const NarrowTaskRequest(task: shell, domains: domains, scope: '')),
      throwsA(refused('ScopeRequired')),
    );
    await expectLater(
      Caller(transport)
          .once(EgressContract.name, 'WidenTask', const {'task': shell, 'domains': domains}, WidenTaskAnswer.fromJson),
      throwsA(refused('ScopeRequired')),
    );
    expect((await egress.setClearance(const SetClearanceRequest(task: shell, mode: 'deny'))).now, 'deny');

    final asked = machine.blocks('api.example.test:443');
    final prompts = StreamIterator(egress.promptsStream(const PromptsRequest()));
    expect(await prompts.moveNext(), isTrue);
    expect((prompts.current.key, prompts.current.port, prompts.current.verdict), (asked.key, 443, null));
    await egress.decide(DecideRequest(task: shell, key: asked.key, address: asked.destination, allow: true));
    expect(await prompts.moveNext(), isTrue);
    expect(prompts.current.verdict, 'allow');
    machine.expires(asked);
    expect(await prompts.moveNext(), isTrue);
    expect(prompts.current.verdict, 'timeout');
    await prompts.cancel();
  });

  test('its vault, its credentials and its keyslots', () async {
    await stand();
    final vault = VaultClient(transport);
    final kept = await vault.credentials(const CredentialsRequest());
    expect(kept.records.map((each) => each.id), ['key-github-com', 'a-provider-api-key']);
    expect(kept.credentials, isEmpty, reason: "a provider's key is a record, never a plain entry too");
    expect((await vault.sshKeys(const SshKeysRequest())).keys, hasLength(4));
    expect((await vault.importCredential(const ImportCredentialRequest())).outcome, 'IMPORTED');
    expect((await vault.importableCredentials(const ImportableCredentialsRequest())).rows, hasLength(1));
    expect((await vault.credentialReceiver(const CredentialReceiverRequest())).outcome, 'READY');
    final sealed = await vault.sealCredential(const SealCredentialRequest(key: '', name: 'a-provider'));
    expect((sealed.outcome, sealed.name, sealed.kind), ('SEALED', 'a-provider', 'api-key'));
    // Neither another name nor the record's own id finds it.
    for (final name in ['a', 'a-provider-api-key', 'key-github-com']) {
      expect((await vault.sealCredential(SealCredentialRequest(key: '', name: name))).outcome, 'NO_SUCH_ENTRY');
    }

    const holder = CredentialHolder(kind: 'PROJECT');
    final declared = await vault.credentialDeclare(
      const CredentialDeclareRequest(
        id: 'a-token',
        instance: CredentialInstance(adapter: 'github', address: 'https://github.com/'),
        holder: holder,
        kind: 'token',
      ),
    );
    expect((declared.outcome, declared.recorded), ('MISSING_VALUE', false));
    expect(machine.storeCommandRan('a-token'), isTrue);
    final checked = await vault.credentialCheck(
      const CredentialCheckRequest(
        need: Need(address: 'https://github.com/team/app', service: 'git', holder: holder),
      ),
    );
    expect((checked.outcome, checked.record?.id), ('READY', 'a-token'));
    expect((await vault.credentialForget(const CredentialForgetRequest(id: 'a-token'))).forgotten, isTrue);
    await expectLater(
      Caller(transport).once(VaultContract.name, 'CredentialDeclare', {
        'id': 'b',
        'instance': const CredentialInstance(adapter: 'github', address: 'https://github.com/').toJson(),
        'holder': holder.toJson(),
        'kind': 'token',
        'made-up': true,
      }, CredentialDeclareAnswer.fromJson),
      throwsA(refused('InvalidParameter', {'parameter': 'made-up'})),
    );

    final share = base64.encode(List.filled(32, 7));
    final enrolled = await vault.enrollDevice(EnrollDeviceRequest(name: 'here', share: share, storage: 'USER_SCOPED'));
    expect(enrolled.slot?.name, 'here');
    expect((await vault.lock(const LockRequest())).wasCached, isTrue);
    expect((await vault.unlockWithShare(UnlockWithShareRequest(share: share))).slot?.self, isTrue);
    expect((await vault.keyslots(const KeyslotsRequest())).slots, hasLength(2));
    expect((await vault.revokeKeyslot(RevokeKeyslotRequest(id: enrolled.slot!.id))).remaining, hasLength(1));
  });

  // Harm: the interface is worked on with a machine that takes every review, and its two refusals are never seen.
  test('a review keeps the class of its task, and an online one needs a key', () async {
    await stand();
    final control = TaskControlClient(transport);
    const url = 'https://git.example.org/example/shop/pulls/128';
    Future<StartAnswer> review({bool? online}) async =>
        (await control.startReviewStream(StartReviewRequest(checkout: '/shop', url: url, online: online)).last).start;
    Future<CanStartAnswer> asked({String? repository}) =>
        control.canStart(CanStartRequest(project: 'default', repository: repository, online: true));

    machine.certifies = false;
    final missing = await review(online: true);
    expect((missing.exitCode, missing.reason), (65, 'certification_refused'));
    expect(machine.reviewers, isEmpty);
    final told = await asked(repository: 'shop');
    expect((told.outcome, told.addKeyCommand.first), ('SIGNING_KEY_MISSING', 'ssh-add'));
    expect((await asked()).outcome, 'ONLINE_REFUSED');

    machine.certifies = true;
    expect((await review(online: true)).exitCode, 0);
    expect((await review(online: true)).exitCode, 0);
    await expectLater(
      review(),
      throwsA(
        isA<ContractError>()
            .having((each) => each.name, 'name', 'ReviewKeepsClass')
            .having((each) => each.parameters['task'], 'task', 'review-128')
            .having((each) => each.parameters['securityClass'], 'securityClass', 'online'),
      ),
    );
    machine.reviewers[url] = (task: 'review-128', securityClass: 'guarded');
    await expectLater(review(online: true), throwsA(refused('ReviewKeepsClass')));
    expect((await review()).exitCode, 0);
  });
}
