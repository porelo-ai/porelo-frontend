import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh, HostFilesRefused;

import 'outcome_words.dart' show resumedFromWords, startReasonWords, startedFromWords;
import 'owned_process.dart';
import 'shown_text.dart' show oneLineShown;
import 'start_refusals.dart' show startRefusalSaid;
import 'task_certifying.dart';
import '../wire/limit_factors.dart';

/// Core's public result, independent of SSH authentication or daemon readiness.
enum HostUnlockState {
  /// Core confirmed the vault is open.
  unlocked,

  /// Core explicitly needs the local identity unlocked.
  waitingForKey,

  /// Core refused to unlock this host vault.
  refused,

  /// The host vault was opened by another key; it was kept, never reset without the person's yes.
  otherKey,

  /// This installation cannot perform the agreed operation.
  unsupported,
}

/// A public vault outcome containing no key material or CLI output.
class HostUnlockResult {
  /// Carries the public result and a safe explanation from the adapter.
  const HostUnlockResult(this.state, [this.words]);

  /// Whether Core unlocked the host or needs the person's key.
  final HostUnlockState state;

  /// The public refusal, without process output or secret values.
  final String? words;
}

/// Delegates signing and host vault delivery entirely to Core.
abstract interface class HostUnlocker {
  /// Opens the host vault of [card] through the host's published SSH configuration.
  Future<HostUnlockResult> unlock(HostCardSsh card, String config);

  /// Cancels this host's in-flight signing or secret delivery and awaits cleanup.
  Future<void> cancel(String host);
}

/// Invokes the agreed Core command without parsing its output.
class CoreHostUnlocker implements HostUnlocker {
  /// Accepts a process boundary for tests and installations of Core.
  CoreHostUnlocker({
    Future<Process> Function(List<String>)? start,
    this.deadline = const Duration(seconds: 30),
    this.environment,
  }) : _start = start ?? _startCore;

  /// The bound on Core signing and delivery before its owned child is terminated.
  final Duration deadline;

  /// The platform config environment shared with host publication.
  final Map<String, String>? environment;
  final Future<Process> Function(List<String>) _start;
  final Map<String, Process> _children = {};
  final Map<String, Future<HostUnlockResult>> _pending = {};
  final Map<String, int> _generations = {};
  static Future<Process> _startCore(List<String> command) => Process.start(command.first, command.sublist(1));

  @override
  Future<HostUnlockResult> unlock(HostCardSsh card, String config) => _pending.putIfAbsent(
    card.name,
    () => _unlock(card, config).whenComplete(() {
      _pending.remove(card.name);
    }),
  );

  Future<HostUnlockResult> _unlock(HostCardSsh card, String config) async {
    final host = card.name;
    final generation = _generations[host] ?? 0;
    Process? process;
    try {
      HostCardSsh.checkConfigPath(host, config, environment: environment, windows: Platform.isWindows);
      if (whyNotUnlockable(card) case final why?) return HostUnlockResult(HostUnlockState.refused, why);
      // Never --yes: a vault opened by another key is reset only after the person's own yes. The card's verified
      // address, never its bare name, which a resolver or the person's ssh configuration may send elsewhere; the
      // host key Core pinned, and the card's own key, whichever others the agent holds.
      process = await _start([
        'porelo',
        'host',
        'unlock',
        card.address,
        '--host-key',
        _fingerprint(card.hostKey),
        '--login',
        card.login,
        '--key',
        _fingerprint(card.publicKey),
        '--json',
      ]);
      // The answer is one short JSON line; anything longer is no answer and is only drained.
      final answer = process.stdout.fold(<int>[], (all, part) => all.length > 4096 ? all : (all..addAll(part)));
      unawaited(process.stderr.drain<void>());
      if (generation != (_generations[host] ?? 0)) {
        await stopOwnedProcess(process);
        return const HostUnlockResult(HostUnlockState.refused, 'Machine unlock was cancelled.');
      }
      _children[host] = process;
      final bound = serviceWait(deadline);
      final code = await process.exitCode.timeout(bound);
      final vault = _vault(await answer.timeout(bound));
      return switch ((code, vault)) {
        (0, 'open') => const HostUnlockResult(HostUnlockState.unlocked),
        (77, 'other-key') => const HostUnlockResult(
          HostUnlockState.otherKey,
          'The machine vault was opened by another key. It was kept; resetting it needs your yes in a terminal '
          'and every sign-in again.',
        ),
        _ => const HostUnlockResult(HostUnlockState.refused, 'Core could not unlock the machine vault.'),
      };
    } on TimeoutException {
      if (process != null) await stopOwnedProcess(process);
      return const HostUnlockResult(HostUnlockState.refused, 'Core machine unlock timed out.');
    } on ProcessException {
      return const HostUnlockResult(
        HostUnlockState.unsupported,
        'Core machine unlock is unavailable on this computer.',
      );
    } on HostFilesRefused catch (refused) {
      return HostUnlockResult(HostUnlockState.refused, refused.message);
    } finally {
      if (identical(_children[host], process)) _children.remove(host);
    }
  }

  /// Why Core's `host unlock` cannot reach [card]'s host as its card says, or null when it can.
  ///
  /// Core's `host unlock` takes a host name or an IPv4 address and always uses SSH's port 22; it takes no port and no
  /// ssh configuration of its own. A card on another port, or at an IPv6 address, is never probed elsewhere instead.
  static String? whyNotUnlockable(HostCardSsh card) {
    if (card.sshPort != 22) {
      return 'The vault of ${card.name} is not opened from here: Porelo\'s vault unlock reaches a machine only on SSH port '
          '22, and its card names port ${card.sshPort}.';
    }
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9.-]{0,252}$').hasMatch(card.address)) {
      return 'The vault of ${card.name} is not opened from here: Porelo\'s vault unlock takes a machine name or an IPv4 '
          'address, and its card names ${card.address}.';
    }
    return null;
  }

  /// Core's `vault` word, or null for any other answer.
  static String? _vault(List<int> bytes) {
    try {
      final answer = jsonDecode(utf8.decode(bytes));
      return answer is Map && answer['vault'] is String ? answer['vault'] as String : null;
    } on FormatException {
      return null;
    }
  }

  /// The pinned host key's `SHA256:` fingerprint, as `ssh-keygen -l` names it.
  static String _fingerprint(String key) =>
      'SHA256:${base64Encode(sha256.convert(base64Decode(key.split(' ')[1])).bytes).replaceAll('=', '')}';

  @override
  Future<void> cancel(String host) async {
    _generations[host] = (_generations[host] ?? 0) + 1;
    final child = _children.remove(host);
    if (child != null) await stopOwnedProcess(child);
    await _pending[host];
  }
}

/// The backend, narrowed to what the frame asks of it.
///
/// The frame is judged on what a person sees when a backend answers, refuses or goes away, and
/// all three have to be producible in a widget test. A widget test runs on a fake clock, under
/// which a real socket makes no progress — so the wire is proven where it belongs, over a real
/// socket against the mock daemon in `test/client`, and the frame is proven against this.
///
/// It is deliberately no wider than what the frame asks for. Anything that grows it is probably a
/// screen reaching past the frame for something it should be asking the client for directly.
abstract class FleetBackend
    implements
        KnowsTheMachine,
        ListsWork,
        StartsWork,
        SignsAgentsIn,
        HandsFilesIn,
        HoldsKeyslots,
        LocksTheVault,
        ManagesConnections,
        ChecksCredentials,
        JudgesPushes,
        ControlsReach,
        KeepsMirrors,
        Converses,
        GrantsAuthorizations,
        KeepsDefaultRepositories,
        ReadsTaskOutput,
        ChecksProjectFiles {}

/// What a machine says about itself and what it is fit for.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class KnowsTheMachine {
  /// What to call this machine. An action must never be ambiguous about where it acts.
  String get label;

  /// Opens it and answers what it says it is.
  ///
  /// Throws [Disconnected] when there is nothing there, and [StateError] when it serves
  /// no interface this build understands.
  Future<ServiceInfo> open();

  /// The limits line of this machine: the four factors its time limits follow.
  Future<String> limitsLine();

  /// Whether this machine can run a task, and what it is short of.
  Future<Health> doctor();

  /// Which installation this machine has, and how each of its features stands.
  Future<Installation> installation();

  /// The person's account settings on the machine.
  Future<AccountSettings> accountSettings();
}

/// The projects and tasks of a machine, and what a task has produced.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class ListsWork {
  /// Every task on it, running or stopped.
  Future<List<Task>> tasks();

  /// Every project on it.
  ///
  /// Asked for, never derived from the task list: a project that has never run anything would be
  /// invisible, and that is the one most likely to need attention.
  Future<List<Project>> projects();

  /// Takes a project the machine carries for this person, as a person's act; see [Project.carried].
  Future<TakenProject> takeProject(String project);

  /// The task list, again whenever it changes.
  ///
  /// Errors with [FeatureNotSupported] against a backend too old to have `Watch`, which is a
  /// reason to stop expecting changes rather than a reason to stop.
  Stream<List<Task>> watch();

  /// Sets or clears the caption a task reads by. **Nothing about its identity moves.**
  Future<Labelled> labelTask(String task, {String? label});

  /// The result file [task] handed back at its end, with its content.
  Future<TaskResult> taskResult(String task);

  /// The reports [task] made after the one numbered [after]; see [PoreloClient.reports].
  Future<TaskReports> taskReports(String task, {int? after});

  /// The drafts [task] showed its person, as they come; see [PoreloClient.shown].
  Stream<ShownChange> shown(String task);

  /// [draft]'s bytes, checked against what `Shown` named; see [PoreloClient.shownContent].
  Future<Uint8List> shownContent(String task, ShownDraft draft);

  /// What a task holds that never reached the gate. Asked for one task, never on a listing.
  Future<HeldWork> workHeld(String task);
}

/// Starting, stopping and removing tasks, and what has to be known before a start.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class StartsWork {
  /// What the machine has to run agents with.
  ///
  /// Asked rather than assumed: what is installed is a property of the machine, and a name this
  /// build knew would be one that was never going to exist somewhere else. Three answers, and the
  /// third is the one nobody would go looking for — a binary installed and permanently hidden by
  /// another copy.
  Future<AgentsOnTheMachine> agentsOn();

  /// The models [provider] offers the machine, for [agent] where the provider is its own sign-in. Throws
  /// [FeatureNotSupported] from a Porelo older than the list.
  Future<OfferedModels> modelsOn(String provider, {String? agent});

  /// The model a start on [project] (and [repository]) would run on for each provider, when it names none.
  Future<List<ProviderModel>> providerModels(String project, {String? repository});

  /// Whether work can start, asked before anything is created; with [noGate] a task without a gate, a repository named
  /// beside it being refused, and with [online] one whose work goes to the central forge at once. [reviewOf] is the
  /// pull request an online review would be of.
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
  });

  /// Whether a trial can start in [project] (and [repository]) at [place], without an agent, asked before anything is
  /// created. It takes only what that start names, so the answer is about that start.
  Future<Readiness> canStartTrial({
    required String project,
    String? repository,
    required RunPlace place,
    Future<void>? abandoned,
  });

  /// What a start of several repositories is chosen from.
  SourcesApi get sources;

  /// Starts a task, streaming what it prints, one line per event.
  ///
  /// Long: building an image takes minutes, and an interface showing nothing for that long is
  /// indistinguishable from one that has hung. The stream ending is success; it errors when the
  /// launch returned a non-zero code, because what an exit code means is known here and not by
  /// whatever records the result.
  ///
  /// Yields detailed lines and the daemon's steps, without composing words about those steps.
  /// With [dryRun] it does everything up to starting the container and then reports, creating
  /// nothing. With [now] it ends once the task exists, without waiting for its image to be built.
  /// [from] is the branch a chosen checkout is on, for work started from that checkout. Where the
  /// machine says which branch the work started from, and why, that is a line of its own.
  /// [sources] are added to the checkout made as [newCheckout]: both or neither, and then no [repository].
  /// With [online] this one task's work goes to the central forge at once, without a review.
  /// With [noGate] the task gets an empty folder, no gate and no [repository]. [readOnly] and [allRepositories] name a
  /// task that only reads, which has no gate either and takes no [noGate].
  /// [conversation] is the chat the task talks in, by name; null for none.
  /// [hostFolder] is a folder of the host the task runs on, by its whole path, given to the task. It is sent only with
  /// [insecureAccepted], the person's word after the reminder, and that only with a folder.
  ///
  /// [runtimeNoticeShown] is the id of the [RuntimeNotice] the person read before this start.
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
  });

  /// Starts the review of the pull request at [url], open from the checkout at [checkout] on the machine, or runs the
  /// task again that reviewed it before, which keeps its class: [online] names it every time. [text] is told to the
  /// agent besides; [agent] may be absent only where one is installed. The task's name comes first, as a [StartNamed].
  Stream<StartEvent> startReview({
    required String checkout,
    required String url,
    String? agent,
    String? text,
    bool online = false,
  });

  /// Starts a listed task by its project file and its name within the project, and answers what
  /// Start did. Without waiting for a build, which `Tail` reads.
  ///
  /// [repository] is the one the task works in; none is sent to a machine that names none. One made without a gate is started again
  /// with [noGate] and no repository.
  Future<StartProgress> startAgain({
    required String project,
    required String task,
    String? repository,
    bool noGate = false,
    bool readOnly = false,
    bool allRepositories = false,
  });

  /// Starts a task ordered elsewhere with exactly these arguments, and answers Start's final reply
  /// with what it printed: the [StartProgress.container] it made, or its refusal and why. **It answers once the task
  /// stands, not when its agent's run ends.**
  ///
  /// [callerKey] is kept with the task from its creation and listed with it, so a window that ended before it heard
  /// Start's answer finds the task again; a machine that keeps none is started without it. [onEvent] is told each
  /// line and step Start says on the way, as they come, so a person sees how far it is.
  ///
  /// [parts] are the workspace, equipment and rights the order names, handed to Start as they are: nothing is added,
  /// dropped or derived here, and its rights are always sent, an empty list as one.
  ///
  /// [result] is the file the task hands back when it ends and [given] the files it reads, name to text, as its
  /// order holds them now. [task] names the task within the project where the order needs
  /// a name of its own or names the task it goes back to; absent, Porelo takes the repository's.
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
  });

  /// Stops a task, keeping it and its workspace.
  Future<Stopped> stopTask(String task);

  /// Ends the open view of a task; false where none was open.
  Future<bool> closeView(String task);

  /// Removes a task, or refuses and says why.
  ///
  /// Refusing is the interesting answer: a task holding commits that never reached the gate comes
  /// back as `HOLDS_WORK`, untouched, and the caller decides what that work is worth.
  Future<Removed> removeTask(String task, {bool? rescue, bool? force});

  /// Stops every running task and its helpers at once, or says what it would stop.
  ///
  /// **Stops and never removes.** What comes back is what survived, not what was cleared away.
  Future<Panicked> panic({bool? dryRun});

  /// Brings a task's repository at the gate up to its source, and tells its agent what moved.
  Future<TaskRefreshed> refreshTask(String task);

  /// Builds a project's task image without starting anything. Streamed: a build takes minutes.
  Stream<PrepareProgress> prepare(String project, {String? agent, String? rebuild, bool? dryRun});

  /// A person's own words into [task]'s inbox, where its agent reads them. Answers the file written.
  Future<String> tell(String task, String text);

  /// What a first start in [checkout] is to do; call it only for the window's own computer.
  /// [FeatureNotSupported] from a Porelo without `FirstStart`.
  Future<FirstStart> firstStart(String checkout);

  /// A person's yes to the text [hash] names; answers the project a start then names.
  Future<String> confirmFirstStart(String checkout, String hash);
}

/// The agents' sign-ins on a machine and the providers behind them.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class SignsAgentsIn {
  /// Each installed agent's sign-in state on the machine, read once for all of them.
  ///
  /// Errors with [FeatureNotSupported] against a machine older than its sign-in, where a start goes as before.
  Future<List<AgentSignIn>> agentSignIns();

  /// Starts [agent]'s own login on the machine, or answers the one that runs already: never a second. [force] is
  /// the person's second decision after `ALREADY_SIGNED_IN`; [remote] says the person reaches the machine from
  /// another one. Once [abandoned] completes, this window stops waiting for the answer and frees what it held for it;
  /// the machine's own login goes on.
  Future<SignInStarted> agentSignInStart(String agent, {bool? force, bool? remote, Future<void>? abandoned});

  /// Waits until [agent]'s sign-in ends, at most 30 minutes, and answers once; at once where none runs. **On a
  /// connection of its own**, closed when the subscription is canceled, which does not end the sign-in.
  Stream<SignInWaited> agentSignInWait(String agent);

  /// Which providers this machine has, and where a credential for each belongs.
  Future<Providers> providers();

  /// The API keys this machine's installed agents hold, by name only. **Slow**: each agent is asked per provider.
  Future<List<ImportableCredential>> importableCredentials();

  /// Imports the API key [agent] already holds on the machine for [provider]. Moves no secret through here.
  Future<Imported> importCredential({String? agent, String? provider, String? configDirectory});
}

/// Files a person hands to a running task.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class HandsFilesIn {
  /// Sends one part of a file handed to a running task; see [PoreloClient.handIn].
  Future<HandInPart> handIn(
    String task, {
    required String name,
    required int bytes,
    required String sha256,
    required int offset,
    required List<int> part,
  });

  /// Takes a handed-in file out of a running task again.
  Future<HandedFile> takeBack(String task, String name);

  /// The hand-in record under a task's name, of every run that carried it.
  Future<List<HandInEvent>> handIns(String task);
}

/// A machine that gives a file out of a task to the person.
///
/// A role apart from [FleetBackend], so a stand-in that gives none out says so by not taking it.
abstract interface class GivesFilesOut {
  /// One page of the folders and files in the folder [path] of [task]; see [PoreloClient.filesOf].
  Future<FolderListing> filesOf(String task, {String? path, bool hidden = false, int? from, Future<void>? left});

  /// One part of the file at [path] in [task]; see [PoreloClient.takeOut].
  Future<FilePart> takeOut(
    String task, {
    required String path,
    required bool accepted,
    required int offset,
    String? copy,
  });
}

/// The keyslots of a machine's vault, which belong to one node.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class HoldsKeyslots {
  /// Which node this is, or empty from a daemon that does not answer.
  ///
  /// Only ever compared with another one. **Empty is never equal to empty here** — see
  /// `Machines`.
  Future<String> node();

  /// Enrolls this device as a keyslot. Proposed for Porelo's keyslots.
  Future<Enrolled> enrollDevice({required String name, required String share, required KeyslotStorage storage});

  /// Every credential that can open the vault. Proposed for Porelo's keyslots.
  Future<List<Keyslot>> keyslots();

  /// Revokes one keyslot. Proposed for Porelo's keyslots.
  Future<Revoked> revokeKeyslot(String id);

  /// Opens the vault with this device's share. Proposed for Porelo's keyslots.
  Future<UnlockedWithShare> unlockWithShare({required String share, int? minutes});
}

/// Shutting the vault.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class LocksTheVault {
  /// Shuts the vault. There is no `Unlock`: a daemon has no terminal for a passphrase.
  Future<Locked> lock();
}

/// What the vault holds by name, and the credentials declared on a machine for the adapters it has.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class ManagesConnections {
  /// What the vault holds, by name. **Never a value.**
  Future<VaultState> credentials();

  /// Records a credential this machine may use; the value is stored on the machine, never here.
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
  });

  /// Forgets the credential [id], leaving the secret where it is.
  Future<CredentialForgotten> credentialForget(String id);

  /// Removes the vault's entry [name] with its secret; `credential/<id>` only once its record is forgotten.
  Future<void> credentialRemove(String name);

  /// The adapters the machine has, with their services and the instances its project files name.
  Future<List<AdapterInfo>> adapters();
}

/// Which credential would serve, and the ssh keys and host keys they involve.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class ChecksCredentials {
  /// Which credential [need] would use and whether it would work, without touching the network.
  Future<CredentialChecked> credentialCheck(CredentialNeed need);

  /// The ssh keys the machine's account already has, described without their values.
  Future<List<SshKey>> sshKeys();

  /// Records the one key of [host] a person confirmed, if the host still offers it.
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint);
}

/// The gate: pushes that wait for a person, and what happens to them.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class JudgesPushes {
  /// What is waiting at a project's gate.
  ///
  /// [projectFile] is `Project.name`: every method takes a project's name, never a path on a
  /// machine this end cannot see. A project with no file here is listed and not asked
  /// about — a state to render, never a call to make anyway.
  ///
  /// [repository] names one of the project's repositories; without one the daemon answers the
  /// project's own.
  Future<GateState> gateOf(String projectFile, {String? repository});

  /// What one waiting push contains, so it can be judged before it is forwarded.
  ///
  /// [against] diffs against something other than the upstream's default branch.
  Future<PushReview> reviewOf(
    String projectFile,
    String name, {
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  });

  /// One more page of a part of a waiting push's review; see [PoreloClient.reviewPage].
  Future<ReviewPage> reviewPageOf(
    String projectFile,
    String name, {
    String? repository,
    required String commit,
    required String against,
    required bool ignoreLineEndings,
    required String part,
    required int from,
  });

  /// How many findings and review threads are open on a waiting push at [commit], and how far each check got; see
  /// [PoreloClient.reviewSummary].
  Future<ReviewSummary> reviewSummaryOf(
    String projectFile,
    String name, {
    required String repository,
    required String commit,
  });

  /// Forwards a waiting push upstream, onto a branch the caller names.
  ///
  /// The branch is never inferred here: [branch] is null only where the push's own target settles it, for work that
  /// goes into a checkout or to each repository of a checkout Porelo made.
  Future<ForwardedPush> approve(String projectFile, String name, String? branch, {String? repository, String? commit});

  /// Tries a forward with one ssh key alone and writes nothing; see [PoreloClient.credentialTryPush].
  Future<TriedPush> credentialTryPush(
    String project, {
    String? repository,
    required String refspec,
    required String source,
    required String id,
  });

  /// Drops the request for the commit [reviewed]. The work stays in the mirror; only the asking is gone.
  Future<({bool? told, String? endUnkept})> reject(
    String projectFile,
    String name, {
    required String reviewed,
    String? repository,
    String? reason,
  });

  /// How the gate's record of a push stands, asked for one that is no longer waiting; see [PoreloClient.reviewOpen].
  Future<PushEnd> pushEnd(String projectFile, String name, {String? repository});

  /// Pending work at a project's gate as a git bundle, for a person to merge on their own computer.
  Future<({List<int> bundle, int bytes})> pendingBundle(
    String project,
    String name, {
    String? repository,
    String? branch,
  });

  /// Clears pending work once the upstream's [branch] holds it.
  Future<({bool landed, String commit, String detail, String? endUnkept})> landed(
    String project,
    String name, {
    String? repository,
    required String branch,
  });

  /// Allows what [repository]'s `porelo.yml` sets in `default`, and only the text [hash] names.
  Future<SettingsAllowed> allowSettings(String repository, String hash);

  /// Brings the host's approved `main` of [project]'s [repositories] to the central forge, stage by stage, ending on
  /// what was pushed or on a [CentralPushRefusal]; [FeatureNotSupported] from a machine without it.
  Stream<CentralPushProgress> pushToCentral(String project, {List<String>? repositories});

  /// The pull requests open on the forge of the host that carries [project], then each change; it ends only on an
  /// error, [MissingHostForgeToken] and [HostPullRequestsRefused] among them.
  Stream<PullRequestsSeen> watchPullRequests(String project);
}

/// What tasks may reach, and the connections a person is asked about.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class ControlsReach {
  /// What a project's work may reach, and what is asked for and deliberately not given.
  ///
  /// With [repository], what that repository adds as well — grants a repository declares are added
  /// to the project's, never in place of them.
  /// [agent] names whose grants to include; absent leaves that choice to the machine.
  Future<(List<EgressHost>, List<String>, List<RemovedSetting>)> egressOf(
    String projectFile, {
    String? repository,
    String? agent,
  });

  /// The destination sets installed on this machine, and where they were found.
  Future<(List<EgressSet>, List<String>)> egressSets();

  /// Changes what a project's work may reach, or says what the change would do.
  ///
  /// **Nothing here reaches a running task**: a container's ruleset is built when it starts.
  Future<EgressChange> changeEgress(
    String projectFile, {
    List<String>? addSets,
    List<String>? removeSets,
    List<String>? addDomains,
    List<String>? removeDomains,
    bool? dryRun,
    String? repository,
  });

  /// Lets a **running** task reach names it could not reach before.
  ///
  /// The counterpart to [changeEgress], which reaches the next task and not this one. [scope] is
  /// required and has no default: this run, or this run and the project file.
  Future<Widened> widenTask(String task, List<String> domains, {required Scope scope, bool? dryRun});

  /// Takes names back from a running task, and optionally from its project file.
  Future<Narrowed> narrowTask(String task, List<String> domains, {required Scope scope, bool? dryRun});

  /// Turns enforcement on or off on a task that is already running.
  Future<ClearanceSet> setClearance(String task, String mode, {bool? dryRun});

  /// Blocked connections from every task on this machine, as they happen.
  ///
  /// Streaming only, and one subscription covers tasks started after the call.
  Stream<Prompt> prompts();

  /// Answers one blocked connection.
  ///
  /// A task that is not running has no watcher to tell, and that is refused with `NoClearance`
  /// rather than accepted and dropped. Answers null when the machine took it, else the machine's reason it did not.
  Future<String?> decide(Prompt prompt, {required bool allow});

  /// Every destination declared on the machine, the one in force for each name first.
  Future<List<Destination>> destinations();

  /// Declares a destination in the user's own directory; with [dryRun] only says what would be.
  Future<({Destination destination, bool written})> writeDestination({
    required String name,
    required String upstream,
    String? label,
    String? authHeader,
    String? authPrefix,
    String? authQuery,
    bool dryRun = false,
  });

  /// Removes the user's own declaration of a destination.
  Future<({bool removed, String file})> removeDestination(String name);
}

/// Backups, upstream sync and clearing of what Porelo built.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class KeepsMirrors {
  /// What backups have been taken of a project's mirror. Newest first.
  Future<List<Backup>> backups(String project, {String? repository});

  /// Asks the upstream how far behind a project's mirror is, now.
  Future<Synced> syncUpstream(String project, {String? repository});

  /// Restores a mirror from a backup, or says what restoring would take.
  Future<Restored> restoreBackup(String project, String bundle, {bool? dryRun, bool? force, String? repository});

  /// Removes a backup, or says what removing it would take.
  Future<BackupDeleted> deleteBackup(String project, String bundle, {bool? dryRun});

  /// Removes what Porelo built for a project, or says what it would remove.
  ///
  /// **Never the project file, the checkout or the upstream**: those are the operator's, and
  /// `Deletion.keeps` names them so a confirmation can say so.
  Future<Deletion> removeProject(String project, {bool? dryRun, bool? force});

  /// What nothing on the machine owns any more; with [apply] it is removed.
  Future<Leftovers> prune({bool apply = false});

  /// Clears this machine of [project], or of everything with none; a dry run says what would go.
  Future<Cleared> clear({String? project, bool? dryRun, bool? force});
}

/// Messages held for a person, the conversations of a project and a task's peers.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class Converses {
  /// Every message waiting for a person, or in one task's mailbox.
  Future<List<HeldMessage>> messagesHeld({String? task});

  /// One such message, in full.
  Future<HeldMessageRead> readHeld(String task, String id);

  /// Releases or refuses one; delivers a refused one after all, or keeps it refused.
  Future<MessageRelease> release(String task, String id, {bool refuse = false, String? reason});

  /// What happens to messages from now on.
  Stream<TalkEvent> talk();

  /// The room of [conversation] in [project] and everybody in it.
  Future<RoomMembers> roomMembers(String project, String conversation);

  /// The port the person's own Matrix client reaches this machine's homeserver at.
  Future<MatrixPort> matrixPort();

  /// Has [person] invited into [conversation] of [project].
  Future<MessagesJoined> joinMessages(String project, String conversation, String person);

  /// Who has joined [conversation] of [project]; not somebody whom only a task's start invited.
  Future<List<MessageMember>> messageMembers(String project, String conversation);

  /// The peers a task may address, by its project's name.
  Future<List<TalkPeer>> peers(String task, String project);

  /// Holds or releases a peer, or changes its mode.
  Future<TalkPeer> moderate(String task, String project, String name, {bool? held, String? mode});
}

/// What a person authorizes before work can use it.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class GrantsAuthorizations {
  /// Grants the authorization vault entry [name] names, once, streaming until it is settled.
  Stream<AuthorizeProgress> authorize(String name);

  /// What a person has to authorize before work can use it: what is open, then what changes.
  Stream<AuthorizationNeeded> authorizations();
}

/// The repositories worked on in the Default project.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class KeepsDefaultRepositories {
  /// The repositories worked on in the Default project, in `default`.
  Future<List<DefaultRepository>> defaultRepositories();

  /// Adds the repository at the address [upstream], or the checkout at the path [checkout] on the machine, to
  /// `default`, under [name] where one is given, and answers its entry, also where it is there already.
  Future<DefaultRepository> addToDefault({String? upstream, String? checkout, String? name});

  /// Takes [name] out of `default`; its mirror stays, and the key the machine forgot is answered.
  Future<({bool removed, List<MachineDeployKey> keys})> removeFromDefault(String name);

  /// Takes [name], which a project of the organization names now, out of `default` on the person's word: refused with
  /// `DefaultRepositoryInUse` while a task of `default` works on it. A Porelo without it takes it out as
  /// [removeFromDefault] does.
  Future<({bool removed, List<MachineDeployKey> keys})> leaveDefault(String name);
}

/// What a task prints, shows and used.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class ReadsTaskOutput {
  /// Which logs a task has, asked rather than assumed.
  ///
  /// An empty list is a normal answer: a task whose state directory is gone has none.
  Future<List<Log>> logsOf(String task);

  /// Follows one of a task's logs as it is written, a batch of lines per reply.
  ///
  /// The name comes from [logsOf] unchanged: it is a file in the task's state directory, never a
  /// path, and `Tail` refuses anything else. [last] and [formatted] are asked for only where the
  /// machine's `Tail` takes them; an older one reads from the start, raw.
  Stream<LogChunk> tailLog(String task, String log, {int? last, bool formatted = false});

  /// The [lines] of a log that lie just before byte position [before], which a [tailLog] chunk or an earlier
  /// page gave, in the log [of] names; `NoSuchLog` refuses a log a new run replaced.
  Future<LogPage> logBefore(
    String task,
    String log, {
    required String of,
    required int before,
    required int lines,
    bool formatted = false,
  });

  /// What [task]'s terminal session shows now; [FeatureNotSupported] from a Porelo without `Screen`.
  Future<Screen> screen(String task, {required int last, bool escapes = false});

  /// A page of [task]'s terminal session's earlier output, the [lines] before the byte position [before];
  /// in the recording [of] names; the daemon's own refusal otherwise.
  Future<ScreenPage> screenBefore(
    String task, {
    required String of,
    required int before,
    required int lines,
    bool escapes = false,
  });

  /// What [task] used so far; [FeatureNotSupported] from a Porelo without `Usage`.
  Future<Usage> usage(String task);

  /// What [task]'s image was built with; [FeatureNotSupported] from a Porelo without `ImageSettings`.
  Future<ImageSettings> imageSettings(String task);
}

/// A project file as this machine understands it.
///
/// A role of [FleetBackend], apart so a consumer or a stand-in that needs only this says so by taking only this.
abstract interface class ChecksProjectFiles {
  /// The keys a project file may hold, as this machine's Porelo knows them.
  Future<ProjectFileSchema> projectFileSchema();

  /// Checks a draft `project.yml` against this machine.
  Future<ProjectFileCheck> checkProjectFile(String text);
}

/// A machine that can carry a credential to another, porelo to porelo: the value is sealed to the receiving host's
/// key and only ciphertext passes through the window.
///
/// Apart from [FleetBackend] so a stand-in that cannot carry says so by not being one.
abstract interface class CarriesCredentials {
  /// A one-use key on this machine to seal a credential to.
  Future<CredentialReceiver> credentialReceiver();

  /// Seals one credential of this machine to [key].
  Future<SealedCredential> sealCredential({
    required String key,
    String? name,
    String? agent,
    String? provider,
    String? configDirectory,
  });

  /// Opens what was sealed to this machine's key and stores it.
  Future<ReceivedCredential> receiveCredential({
    required String sealed,
    required String name,
    required String kind,
    required bool replace,
  });
}

/// A machine whose vault keeps hosts' identities: the person's own, on this computer. Each call fails as its own
/// [HostIdentityFailure], and only [HostIdentityUnknown] says the vault keeps none.
abstract interface class KeepsHostIdentities {
  /// Keeps [identity] for [host]; [replace] only at the person's word.
  Future<void> hostIdentityKeep(String host, HostIdentity identity, {bool replace = false});

  /// The whole identity kept for [host], only for the moment it is handed to the host's setup.
  Future<HostIdentity> hostIdentityRead(String host);

  /// What is kept for [host], without any private half.
  Future<HostIdentityPublic> hostIdentityPublic(String host);

  /// The hosts whose identity is kept.
  Future<List<String>> hostIdentities();
}

/// The Porelo on the person's own computer, which signs a merge of another machine's work with their key and pushes it
/// with the credential it holds.
///
/// A role of its own, so a stand-in that signs nothing is one the window shows the way with git for.
abstract interface class MakesSignedMerges {
  /// See [PoreloClient.signedMergePrepare].
  Future<PreparedMerge> signedMergePrepare(
    String project,
    String name, {
    required String commit,
    required List<int> bundle,
    required String address,
  });

  /// See [PoreloClient.signedMergeMake].
  Future<({String merge, String branch})> signedMergeMake(PreparedMerge prepared, {required String fingerprint});
}

/// What a machine says of the holds on its unattended starts after a restart, and the person's Go on.
///
/// A role of its own, so a stand-in that has no holds says nothing of them and a machine reads as not holding.
abstract interface class ReadsHolds {
  /// What the machine said of its holds, each time a List or Watch answered; never an answer made up.
  Stream<HostHolds> get holdsSeen;

  /// Lets the hold [kind]/[id] go as the person's Go on; answers the tasks put on the come-back list. Throws a
  /// [LiftRefused] where the machine refused it.
  Future<List<String>> liftStartsHold(String kind, String id);
}

/// A machine that lists the starts under way beside its tasks.
abstract interface class ReadsStarts {
  /// The starts the same answer listed that gave [tasks], a list [FleetBackend.tasks] or [FleetBackend.watch] gave;
  /// null where the machine says nothing of its starts. Of one answer, so a start is never gone before its task is there.
  List<RunningStart>? startsWith(List<Task> tasks);

  /// Ends the start [id], whoever began it.
  Future<StartStopped> stopStart(String id);
}

/// A machine whose stock of task keys the person certifies ahead, for a plan.
///
/// A role of its own, so a stand-in without a stock is one where certifying is not offered.
abstract interface class CertifiesStock {
  /// See [PoreloClient.keyStock].
  Future<KeyStockAnswer> keyStock(
    String project,
    String purpose,
    int count,
    DateTime until, {
    required StockRelease release,
  });

  /// See [PoreloClient.certifyStock].
  Future<int> certifyStock(String project, String purpose, List<String> certificates);

  /// Whether the machine's vault reads open now.
  Future<bool> vaultReadable();
}

/// A machine's backend that carries credentials too: this computer's, where a carry reads its sources and seals, and
/// whose vault keeps hosts' identities.
abstract interface class CarryingBackend implements FleetBackend, CarriesCredentials, KeepsHostIdentities {}

/// Says anew what the machine offers and protects.
///
/// A role of its own, so a stand-in whose answer never changes needs none.
abstract interface class ReadsCapabilities {
  /// See [PoreloClient.capabilities].
  Future<ContractCapabilities> capabilities();
}

/// Says what the machine last said it offers, for what asks a backend and not a watched machine.
///
/// A role of its own, so a stand-in that offers everything needs none.
abstract interface class SaysWhatItOffers {
  /// What it last said it offers and protects; null while it never said.
  ContractCapabilities? get offered;
}

/// Whether [backend]'s machine offers the function of the contract named [contract]; true while nothing is known, so
/// nothing is taken for missing before the machine said so.
bool offeredBy(Object? backend, String contract) => switch (backend) {
  final SaysWhatItOffers says => says.offered?.offers(contract) ?? true,
  _ => true,
};

/// A real Porelo daemon, local or forwarded.
class PoreloBackend
    implements
        CarryingBackend,
        MakesSignedMerges,
        ReadsHolds,
        ReadsStarts,
        CertifiesStock,
        ReadsCapabilities,
        SaysWhatItOffers,
        GivesFilesOut {
  /// Constructor taking where the daemon is.
  PoreloBackend(this.backend, {this.certify = certifyHere, this.asksToCertify = true, this.machine});

  /// The machine it is, whose factors its calls' bounds follow; this computer's for null.
  final String? machine;

  /// Whether a start asks the person's computer for its certificate: on a machine not its own only,
  /// as the daemon's contract has it. This computer's own daemon starts as the command line does.
  final bool asksToCertify;

  /// The socket and its name.
  final Backend backend;

  /// Has this computer's agent certify what a host asked; stands in for it in tests.
  final Future<String> Function(StartCertify asked, {String? project, String? task}) certify;

  PoreloClient? _client;

  @override
  String get label => backend.label;

  @override
  Future<ServiceInfo> open() async {
    final client = await PoreloClient.connect(backend, machine: machine);
    _client = client;
    return client.info;
  }

  @override
  Future<ContractCapabilities> capabilities() => _opened().capabilities();

  @override
  ContractCapabilities? get offered => _client?.offered;

  final _holds = StreamController<HostHolds>.broadcast(sync: true);

  @override
  Stream<HostHolds> get holdsSeen => _holds.stream;

  final _startsWith = Expando<List<RunningStart>>();

  @override
  List<RunningStart>? startsWith(List<Task> tasks) => _startsWith[tasks];

  @override
  Future<StartStopped> stopStart(String id) => _opened().stopStart(id);

  @override
  Future<List<String>> liftStartsHold(String kind, String id) => _opened().liftStartsHold(kind, id);

  @override
  Future<KeyStockAnswer> keyStock(
    String project,
    String purpose,
    int count,
    DateTime until, {
    required StockRelease release,
  }) => _opened().keyStock(project, purpose, count, until, release: release);

  @override
  Future<int> certifyStock(String project, String purpose, List<String> certificates) =>
      _opened().certifyStock(project, purpose, certificates);

  @override
  Future<bool> vaultReadable() async => (await credentials()).readable;

  @override
  Future<List<Task>> tasks() async {
    final (tasks, holds, starts) = await _opened().listing();
    _holds.add(holds);
    _startsWith[tasks] = starts;
    return tasks;
  }

  @override
  Future<AgentsOnTheMachine> agentsOn() => _opened().agents();

  @override
  Future<OfferedModels> modelsOn(String provider, {String? agent}) => _opened().models(provider, agent: agent);

  @override
  Future<List<Project>> projects() => _opened().projects();

  @override
  Future<TakenProject> takeProject(String project) => _opened().takeProject(project);

  @override
  Stream<List<Task>> watch() => _opened().watchListing().map((listing) {
    _holds.add(listing.$2);
    _startsWith[listing.$1] = listing.$3;
    return listing.$1;
  });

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
  }) => _followed(
    () => _opened().start(
      task: task,
      project: project,
      agent: agent,
      dryRun: dryRun,
      mode: mode,
      prompt: prompt,
      model: model,
      maxTurns: maxTurns,
      minutes: minutes,
      repository: repository,
      credentials: credentials,
      now: now,
      from: from,
      sources: sources,
      checkout: newCheckout,
      noGate: noGate ? true : null,
      online: online ? true : null,
      readOnly: readOnly ? true : null,
      allRepositories: allRepositories ? true : null,
      conversation: conversation,
      hostDirectory: hostFolder,
      hostDirectoryAccepted: insecureAccepted ? true : null,
      runtimeNoticeShown: runtimeNoticeShown,
      certify: asksToCertify && !dryRun,
    ),
    project: project,
    task: () => task,
    dryRun: dryRun,
    from: from,
  );

  /// Follows the replies of a start to its end: what it prints and its steps as they come, the certificates it asks
  /// for, and a refusal in its final reply as the error it is. [task] says the task's name as it stands, and is told
  /// as [StartNamed] where the machine [namesItself].
  Stream<StartEvent> _followed(
    Stream<StartProgress> Function() started, {
    String? project,
    String? Function()? task,
    bool dryRun = false,
    bool namesItself = false,
    String? from,
  }) async* {
    // Keep final output too, so a refusal returned without intermediate replies retains its words.
    var exitCode = 0;
    var printedLast = '';
    String? reason;
    StartAction? action;
    // Said only once the start went through: the machine settles the branch before what can still stop it.
    StartProgress? base;
    String? nameNote;
    final replies = started().transform(startRefusalsSaid);
    final certifying = _Certifying();
    String? named;
    await for (final progress in replies) {
      if (namesItself && task?.call() != named) yield StartNamed(named = task!()!);
      final asked = progress.certify;
      // A dry run starts nothing and asked for nothing: whatever a host sends, nothing is signed for it.
      if (asked != null && !dryRun) {
        yield StartLine(await _certified(asked, certifying, project: project, task: task?.call()));
      }
      final line = progress.line;
      if (line != null) yield StartLine(line);
      for (final line in progress.output) {
        yield StartLine(line);
      }
      final step = progress.step;
      if (step != null) yield step;
      for (final step in progress.steps) {
        yield step;
      }
      if (progress.exitCode != null) {
        exitCode = progress.exitCode!;
        printedLast = progress.output.join('\n');
      }
      if (progress.reason != null) reason = progress.reason;
      if (progress.action != null) action = progress.action;
      if (progress.baseBranch != null) base = progress;
      if (progress.isResult) nameNote = progress.nameNote;
    }
    // The machine's later lines say only that it stopped: why it stopped is said last.
    if (certifying.refused case final words?) yield StartLine(words);
    // A refusal is an ordinary final reply, and must not read as a start that worked.
    if (action != null && action.isKnown && !action.starts) throw StartRefused(action);
    if (exitCode != 0) {
      throw OperationFailed(
        exitCode,
        notCertified: certifying.refused != null && !certifying.signed,
        reason: reason,
        said: printedLast,
        // Of all starts a review's alone is named by the machine.
        ofAReview: namesItself,
      );
    }
    if (base case StartProgress(baseBranch: final branch?) when certifying.refused == null) {
      yield StartLine(
        action == StartAction.resume || action == StartAction.rerun
            ? resumedFromWords(branch)
            : startedFromWords(branch, base.baseSource, sent: from),
      );
    }
    if (nameNote case final note?) yield StartLine(_nameNoteShown(note));
  }

  /// Answers what a host asked to have certified, and says what was done. A refusal is answered to
  /// the host too, so its wait ends now and not in five minutes.
  Future<String> _certified(StartCertify asked, _Certifying certifying, {String? project, String? task}) async {
    final principal = printableForAPerson(asked.principal);
    Future<String> refuse(String words) async {
      certifying.refused = words;
      await _opened().certifyStart(asked.start, refused: words);
      return words;
    }

    // One start, one key: a host asking again gets nothing more signed.
    if (certifying.signed) return refuse('The host asked to certify more than once for one start.');
    final String certificate;
    try {
      // A start named no project in Default, whose principal holds that word: a host names no other for it.
      certificate = await certify(asked, project: project ?? defaultProject, task: task);
    } on CertifyRefused catch (refused) {
      return refuse(refused.words);
    } on Exception catch (failed) {
      // A file not written, a program not there or past its limit: the host still waits for a word.
      return refuse('This computer could not certify $principal: $failed');
    }
    certifying.signed = true;
    await _opened().certifyStart(asked.start, certificate: certificate);
    return 'Certified $principal until ${asked.validBefore.toUtc().toIso8601String()} by your agent on this computer.';
  }

  @override
  Future<Stopped> stopTask(String task) => _opened().stop(task);

  @override
  Future<bool> closeView(String task) => _opened().closeView(task);

  @override
  Future<List<AgentSignIn>> agentSignIns() => _opened().agentSignIns();

  @override
  Future<SignInStarted> agentSignInStart(String agent, {bool? force, bool? remote, Future<void>? abandoned}) =>
      _opened().agentSignInStart(agent, force: force, remote: remote, abandoned: abandoned);

  @override
  Stream<SignInWaited> agentSignInWait(String agent) => _opened().agentSignInWait(agent);

  @override
  Future<List<ProviderModel>> providerModels(String project, {String? repository}) =>
      _opened().providerModels(project, repository: repository);

  @override
  Future<Removed> removeTask(String task, {bool? rescue, bool? force}) =>
      _opened().remove(task, rescue: rescue, force: force);

  @override
  Stream<StartEvent> startReview({
    required String checkout,
    required String url,
    String? agent,
    String? text,
    bool online = false,
  }) {
    String? task;
    Stream<StartProgress> replies() => _opened()
        .startReview(checkout: checkout, url: url, agent: agent, text: text, certify: asksToCertify, online: online)
        .map((said) {
          task = said.task;
          return said.progress;
        });
    return _followed(replies, project: defaultProject, task: () => task, namesItself: true);
  }

  @override
  Future<StartProgress> startAgain({
    required String project,
    required String task,
    String? repository,
    bool noGate = false,
    bool readOnly = false,
    bool allRepositories = false,
  }) => _startAnswered(
    _opened().start(
      project: project,
      task: task,
      repository: repository,
      noGate: noGate ? true : null,
      readOnly: readOnly ? true : null,
      allRepositories: allRepositories ? true : null,
      certify: asksToCertify,
    ),
    project: project,
    task: task,
  );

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
  }) {
    // A role over every repository still names the one its work is about, which Porelo refuses beside them all.
    final only = parts.allRepositories ? null : repository;
    return _startRunning(
      project: project,
      repository: only,
      callerKey: callerKey,
      onEvent: onEvent,
      () => _startWith(
        parts,
        task: task,
        project: project,
        repository: only,
        agent: agent,
        model: model,
        mode: mode,
        prompt: prompt,
        callerKey: callerKey,
        result: result,
        given: given.isEmpty ? null : given,
      ),
    );
  }

  /// Start with [parts] as they are: a kind of workspace and the tasks read only where they are named, the rights
  /// and the project's services always, so neither is left to the machine's default.
  Stream<StartProgress> _startWith(
    StartParts parts, {
    required String project,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    String? task,
    String? repository,
    String? callerKey,
    String? result,
    Map<String, String>? given,
  }) => _opened().start(
    task: task,
    project: project,
    repository: repository,
    agent: agent,
    model: model,
    mode: mode,
    prompt: prompt,
    callerKey: callerKey,
    result: result,
    given: given,
    now: true,
    certify: asksToCertify,
    readOnly: parts.readOnly ? true : null,
    allRepositories: parts.allRepositories ? true : null,
    noGate: parts.noGate ? true : null,
    place: parts.place,
    rights: parts.rights,
    // Absent and empty both mean none to the machine, so one that takes no such list is asked for none.
    readLanded: parts.readLanded.isEmpty ? null : parts.readLanded,
    projectServices: parts.projectServices,
  );

  /// Follows a start whose prompt the agent runs on, answering once Start says its agent runs (the step `AGENT` in
  /// state `STARTED`) with the container the step names, or else the one the machine newly lists for [project] (and
  /// [repository] where one is named, and [callerKey] where the start gave one): Start's final reply comes only when the agent's run ends. The run goes on when
  /// this stops reading it. A start that ends or is refused before its agent runs answers as [_startAnswered] does.
  Future<StartProgress> _startRunning(
    Stream<StartProgress> Function() start, {
    required String project,
    String? repository,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
  }) async {
    // What stood before, so a task the start made is told from it; where the list cannot be read, only a step that
    // names its container answers early.
    Set<(String, String?)>? before;
    try {
      before = {for (final task in await tasks()) (task.name, task.run)};
    } on Exception {
      before = null;
    }
    return _startAnswered(
      start(),
      project: project,
      onEvent: onEvent,
      agentRuns: (named) async {
        if (named != null) return named;
        final stood = before;
        if (stood == null) return null;
        final made = [
          for (final task in await tasks())
            if (task.project == project &&
                (repository == null || task.repository == repository) &&
                !stood.contains((task.name, task.run)))
              task,
        ];
        // Another start of the same project may list its task first: the key tells the two apart, where the machine
        // lists keys at all; one that lists none pairs the only new task, as before.
        final keyed = callerKey != null && made.any((task) => task.callerKey.isNotEmpty);
        final ours = keyed ? made.where((task) => task.callerKey == callerKey).toList() : made;
        return ours.length == 1 ? ours.single.name : null;
      },
    );
  }

  @override
  Future<TaskResult> taskResult(String task) => _opened().result(task);

  @override
  Future<TaskReports> taskReports(String task, {int? after}) => _opened().reports(task, after: after);

  @override
  Stream<ShownChange> shown(String task) => _opened().shown(task);

  @override
  Future<Uint8List> shownContent(String task, ShownDraft draft) => _opened().shownContent(task, draft);

  /// Why a started task took another name than the one the person may look for, in the machine's words, kept to one
  /// short line.
  static String _nameNoteShown(String note) => oneLineShown(note, most: 300);

  /// Follows a start to its final reply, certifying what it asks, and answers that reply with what it printed.
  ///
  /// [agentRuns], where given, is asked for the container once Start says the agent runs, with the one the step names;
  /// the start answers with it at once, and with Start's final reply where it finds none.
  Future<StartProgress> _startAnswered(
    Stream<StartProgress> start, {
    required String project,
    String? task,
    Future<String?> Function(String? named)? agentRuns,
    void Function(StartEvent event)? onEvent,
  }) async {
    var last = const StartProgress();
    final printed = <String>[];
    final certifying = _Certifying();
    final replies = start.transform(startRefusalsSaid);
    await for (final progress in replies) {
      final asked = progress.certify;
      if (asked != null) {
        final words = await _certified(asked, certifying, project: project, task: task);
        printed.add(words);
        onEvent?.call(StartLine(words));
      }
      final line = progress.line;
      if (line != null) printed.add(line);
      // Told as they come, as a start from the start form shows them.
      if (onEvent != null) {
        if (line != null) onEvent(StartLine(line));
        for (final each in progress.output) {
          onEvent(StartLine(each));
        }
        if (progress.step case final step?) onEvent(step);
        progress.steps.forEach(onEvent);
      }
      last = progress;
      if ((agentRuns, progress.step) case (final runs?, StartStep(step: 'AGENT', state: 'STARTED', :final container))) {
        if (await runs(container) case final made?) {
          return StartProgress(container: made, exitCode: 0, action: StartAction.create, output: printed);
        }
      }
    }
    if ((last.nameNote, last.exitCode, last.action) case (final note?, 0, final action)
        when action == null || !action.isKnown || action.starts) {
      onEvent?.call(StartLine(_nameNoteShown(note)));
    }
    // The final reply carries only a code. What was printed before it is why, and dropping it left
    // "failed with exit code 70" where the machine had said which agent it wanted.
    if (certifying.refused case final words?) return last.withOutput(<String>[...printed, ...last.output, words]);
    return last.output.isEmpty ? last.withOutput(printed) : last;
  }

  @override
  Future<Labelled> labelTask(String task, {String? label}) => _opened().label(task, label: label);

  @override
  Future<HandInPart> handIn(
    String task, {
    required String name,
    required int bytes,
    required String sha256,
    required int offset,
    required List<int> part,
  }) => _opened().handIn(task, name: name, bytes: bytes, sha256: sha256, offset: offset, part: part);

  @override
  Future<HandedFile> takeBack(String task, String name) => _opened().takeBack(task, name);

  @override
  Future<List<HandInEvent>> handIns(String task) => _opened().handIns(task);

  @override
  Future<FolderListing> filesOf(String task, {String? path, bool hidden = false, int? from, Future<void>? left}) =>
      _opened().filesOf(task, path: path, hidden: hidden, from: from, left: left);

  @override
  Future<FilePart> takeOut(
    String task, {
    required String path,
    required bool accepted,
    required int offset,
    String? copy,
  }) => _opened().takeOut(task, path: path, accepted: accepted, offset: offset, copy: copy);

  @override
  Future<VaultState> credentials() => _opened().credentials();

  @override
  Future<Locked> lock() => _opened().lock();

  @override
  Future<Enrolled> enrollDevice({required String name, required String share, required KeyslotStorage storage}) =>
      _opened().enrollDevice(name: name, share: share, storage: storage);

  @override
  Future<List<Keyslot>> keyslots() => _opened().keyslots();

  @override
  Future<Revoked> revokeKeyslot(String id) => _opened().revokeKeyslot(id);

  @override
  Future<UnlockedWithShare> unlockWithShare({required String share, int? minutes}) =>
      _opened().unlockWithShare(share: share, minutes: minutes);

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
  }) => _opened().canStart(
    project: project,
    agent: agent,
    task: task,
    repository: repository,
    credentials: credentials,
    sources: sources,
    checkout: newCheckout,
    noGate: noGate ? true : null,
    online: online ? true : null,
    from: from,
    reviewOf: reviewOf,
    abandoned: abandoned,
  );

  @override
  Future<Readiness> canStartTrial({
    required String project,
    String? repository,
    required RunPlace place,
    Future<void>? abandoned,
  }) => _opened().canStart(project: project, repository: repository, place: place, noAgent: true, abandoned: abandoned);

  @override
  SourcesApi get sources => _opened().sources;

  @override
  Future<Panicked> panic({bool? dryRun}) => _opened().panic(dryRun: dryRun);

  @override
  Future<ClearanceSet> setClearance(String task, String mode, {bool? dryRun}) =>
      _opened().setClearance(task, mode, dryRun: dryRun);

  @override
  Future<Narrowed> narrowTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) =>
      _opened().narrowTask(task, domains, scope: scope, dryRun: dryRun);

  @override
  Future<List<Backup>> backups(String project, {String? repository}) =>
      _opened().backups(project, repository: repository);

  @override
  Future<HeldWork> workHeld(String task) => _opened().workHeld(task);

  @override
  Future<Synced> syncUpstream(String project, {String? repository}) =>
      _opened().syncUpstream(project, repository: repository);

  @override
  @override
  Future<TaskRefreshed> refreshTask(String task) => _opened().refreshTask(task);

  @override
  Future<Restored> restoreBackup(String project, String bundle, {bool? dryRun, bool? force, String? repository}) =>
      _opened().restoreBackup(project, bundle, dryRun: dryRun, force: force, repository: repository);

  @override
  Future<BackupDeleted> deleteBackup(String project, String bundle, {bool? dryRun}) =>
      _opened().deleteBackup(project, bundle, dryRun: dryRun);

  @override
  Stream<PrepareProgress> prepare(String project, {String? agent, String? rebuild, bool? dryRun}) =>
      _opened().prepare(project, agent: agent, rebuild: rebuild, dryRun: dryRun);

  @override
  Future<Health> doctor() => _opened().doctor();

  @override
  Future<Installation> installation() => _opened().installation();

  @override
  Future<Providers> providers() => _opened().providers();

  @override
  Future<Imported> importCredential({String? agent, String? provider, String? configDirectory}) =>
      _opened().importCredential(agent: agent, provider: provider, configDirectory: configDirectory);

  @override
  Future<List<ImportableCredential>> importableCredentials() => _opened().importableCredentials();

  @override
  Future<CredentialReceiver> credentialReceiver() => _opened().credentialReceiver();

  @override
  Future<void> hostIdentityKeep(String host, HostIdentity identity, {bool replace = false}) =>
      _identityClient().hostIdentityKeep(host, identity, replace: replace);

  @override
  Future<HostIdentity> hostIdentityRead(String host) => _identityClient().hostIdentityRead(host);

  @override
  Future<HostIdentityPublic> hostIdentityPublic(String host) => _identityClient().hostIdentityPublic(host);

  @override
  Future<List<String>> hostIdentities() => _identityClient().hostIdentities();

  /// The client, where it is open; else what it is is said as this computer's Porelo not reached, never as no identity.
  PoreloClient _identityClient() {
    try {
      return _opened();
    } on Disconnected catch (ex) {
      throw HostIdentityUnreached(ex.message);
    } on StateError {
      throw const HostIdentityUnreached('the connection is not open yet');
    }
  }

  @override
  Future<SealedCredential> sealCredential({
    required String key,
    String? name,
    String? agent,
    String? provider,
    String? configDirectory,
  }) => _opened().sealCredential(
    key: key,
    name: name,
    agent: agent,
    provider: provider,
    configDirectory: configDirectory,
  );

  @override
  Future<ReceivedCredential> receiveCredential({
    required String sealed,
    required String name,
    required String kind,
    required bool replace,
  }) => _opened().receiveCredential(sealed: sealed, name: name, kind: kind, replace: replace);

  @override
  Future<String> node() => _opened().node();

  @override
  Future<String> limitsLine() => _opened().limitsLine();

  @override
  Future<AccountSettings> accountSettings() => _opened().accountSettings();

  @override
  Future<Leftovers> prune({bool apply = false}) => _opened().prune(apply: apply);

  @override
  Future<Deletion> removeProject(String project, {bool? dryRun, bool? force}) =>
      _opened().removeProject(project, dryRun: dryRun, force: force);

  @override
  Future<Cleared> clear({String? project, bool? dryRun, bool? force}) =>
      _opened().clear(project: project, dryRun: dryRun, force: force);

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
  }) => _opened().credentialDeclare(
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

  @override
  Future<CredentialForgotten> credentialForget(String id) => _opened().credentialForget(id);

  @override
  Future<void> credentialRemove(String name) => _opened().credentialRemove(name);

  @override
  Future<CredentialChecked> credentialCheck(CredentialNeed need) => _opened().credentialCheck(need);

  @override
  Future<List<AdapterInfo>> adapters() => _opened().adapters();

  @override
  Future<List<SshKey>> sshKeys() => _opened().sshKeys();

  @override
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint) => _opened().trustHostKey(host, fingerprint);

  @override
  Future<SettingsAllowed> allowSettings(String repository, String hash) => _opened().allowSettings(repository, hash);

  @override
  Stream<Prompt> prompts() => _opened().prompts();

  @override
  Future<List<HeldMessage>> messagesHeld({String? task}) => _opened().held(task: task);

  @override
  Future<HeldMessageRead> readHeld(String task, String id) => _opened().readHeld(task, id);

  @override
  Future<MessageRelease> release(String task, String id, {bool refuse = false, String? reason}) =>
      _opened().release(task, id, refuse: refuse, reason: reason);

  @override
  Stream<TalkEvent> talk() => _opened().talk();

  @override
  Stream<AuthorizeProgress> authorize(String name) => _opened().authorize(name);

  @override
  Stream<AuthorizationNeeded> authorizations() => _opened().authorizations();

  @override
  Stream<PullRequestsSeen> watchPullRequests(String project) => _opened().watchPullRequests(project);

  @override
  Stream<CentralPushProgress> pushToCentral(String project, {List<String>? repositories}) =>
      _opened().pushToCentral(project, repositories: repositories);

  @override
  Future<RoomMembers> roomMembers(String project, String conversation) => _opened().roomMembers(project, conversation);

  @override
  Future<MatrixPort> matrixPort() => _opened().matrixPort();

  @override
  Future<MessagesJoined> joinMessages(String project, String conversation, String person) =>
      _opened().joinMessages(project, conversation, person);

  @override
  Future<List<MessageMember>> messageMembers(String project, String conversation) =>
      _opened().messageMembers(project, conversation);

  @override
  Future<List<DefaultRepository>> defaultRepositories() => _opened().defaultRepositories();

  @override
  Future<DefaultRepository> addToDefault({String? upstream, String? checkout, String? name}) =>
      _opened().addToDefault(upstream: upstream, checkout: checkout, name: name);

  @override
  Future<({bool removed, List<MachineDeployKey> keys})> removeFromDefault(String name) =>
      _opened().removeFromDefault(name);

  @override
  Future<({bool removed, List<MachineDeployKey> keys})> leaveDefault(String name) => _opened().leaveDefault(name);

  @override
  Future<({List<int> bundle, int bytes})> pendingBundle(
    String project,
    String name, {
    String? repository,
    String? branch,
  }) => _opened().pendingBundle(project, name, repository: repository, branch: branch);

  @override
  Future<PreparedMerge> signedMergePrepare(
    String project,
    String name, {
    required String commit,
    required List<int> bundle,
    required String address,
  }) => _opened().signedMergePrepare(project, name, commit: commit, bundle: bundle, address: address);

  @override
  Future<({String merge, String branch})> signedMergeMake(PreparedMerge prepared, {required String fingerprint}) =>
      _opened().signedMergeMake(prepared, fingerprint: fingerprint);

  @override
  Future<({bool landed, String commit, String detail, String? endUnkept})> landed(
    String project,
    String name, {
    String? repository,
    required String branch,
  }) => _opened().landed(project, name, repository: repository, branch: branch);

  @override
  Future<ProjectFileSchema> projectFileSchema() => _opened().projectFileSchema();

  @override
  Future<ProjectFileCheck> checkProjectFile(String text) => _opened().checkProjectFile(text);

  @override
  Future<List<Destination>> destinations() => _opened().destinations();

  @override
  Future<({Destination destination, bool written})> writeDestination({
    required String name,
    required String upstream,
    String? label,
    String? authHeader,
    String? authPrefix,
    String? authQuery,
    bool dryRun = false,
  }) => _opened().writeDestination(
    name: name,
    upstream: upstream,
    label: label,
    authHeader: authHeader,
    authPrefix: authPrefix,
    authQuery: authQuery,
    dryRun: dryRun,
  );

  @override
  Future<({bool removed, String file})> removeDestination(String name) => _opened().removeDestination(name);

  @override
  Future<List<TalkPeer>> peers(String task, String project) => _opened().peers(task, project);

  @override
  Future<TalkPeer> moderate(String task, String project, String name, {bool? held, String? mode}) =>
      _opened().moderate(task, project, name, held: held, mode: mode);

  @override
  Future<String> tell(String task, String text) => _opened().tell(task, text);

  @override
  Future<String?> decide(Prompt prompt, {required bool allow}) async => _opened().decide(prompt, allow: allow);

  @override
  Future<(List<EgressHost>, List<String>, List<RemovedSetting>)> egressOf(
    String projectFile, {
    String? repository,
    String? agent,
  }) => _opened().egress(projectFile, repository: repository, agent: agent);

  @override
  Future<(List<EgressSet>, List<String>)> egressSets() => _opened().sets();

  @override
  Future<EgressChange> changeEgress(
    String projectFile, {
    List<String>? addSets,
    List<String>? removeSets,
    List<String>? addDomains,
    List<String>? removeDomains,
    bool? dryRun,
    String? repository,
  }) => _opened().setEgress(
    projectFile,
    addSets: addSets,
    removeSets: removeSets,
    addDomains: addDomains,
    removeDomains: removeDomains,
    dryRun: dryRun,
    repository: repository,
  );

  @override
  Future<Widened> widenTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) =>
      _opened().widenTask(task, domains, scope: scope, dryRun: dryRun);

  @override
  Future<GateState> gateOf(String projectFile, {String? repository}) =>
      _opened().gate(projectFile, repository: repository);

  @override
  Future<PushReview> reviewOf(
    String projectFile,
    String name, {
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  }) => _opened().review(
    projectFile,
    name,
    against: against,
    repository: repository,
    ignoreLineEndings: ignoreLineEndings,
  );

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
  }) => _opened().reviewPage(
    projectFile,
    name,
    repository: repository,
    commit: commit,
    against: against,
    ignoreLineEndings: ignoreLineEndings,
    part: part,
    from: from,
  );

  @override
  Future<ReviewSummary> reviewSummaryOf(
    String projectFile,
    String name, {
    required String repository,
    required String commit,
  }) => _opened().reviewSummary(projectFile, name, repository: repository, commit: commit);

  @override
  Future<ForwardedPush> approve(
    String projectFile,
    String name,
    String? branch, {
    String? repository,
    String? commit,
  }) => _opened().approve(projectFile, name, branch, repository: repository, commit: commit);

  @override
  Future<TriedPush> credentialTryPush(
    String project, {
    String? repository,
    required String refspec,
    required String source,
    required String id,
  }) => _opened().credentialTryPush(project, repository: repository, refspec: refspec, source: source, id: id);

  @override
  Future<({bool? told, String? endUnkept})> reject(
    String projectFile,
    String name, {
    required String reviewed,
    String? repository,
    String? reason,
  }) => _opened().reject(projectFile, name, reviewed: reviewed, repository: repository, reason: reason);

  @override
  Future<PushEnd> pushEnd(String projectFile, String name, {String? repository}) =>
      _opened().reviewOpen(projectFile, RunPlace(gatePush: (repository: repository, name: name)));

  @override
  Future<List<Log>> logsOf(String task) => _opened().logsOf(task);

  @override
  Stream<LogChunk> tailLog(String task, String log, {int? last, bool formatted = false}) async* {
    yield* _opened().tailLog(task, log, last: last, formatted: formatted);
  }

  @override
  Future<LogPage> logBefore(
    String task,
    String log, {
    required String of,
    required int before,
    required int lines,
    bool formatted = false,
  }) => _opened().logBefore(task, log, of: of, before: before, lines: lines, formatted: formatted);

  @override
  Future<Screen> screen(String task, {required int last, bool escapes = false}) =>
      _opened().screen(task, last: last, escapes: escapes);

  @override
  Future<ScreenPage> screenBefore(
    String task, {
    required String of,
    required int before,
    required int lines,
    bool escapes = false,
  }) => _opened().screenBefore(task, of: of, before: before, lines: lines, escapes: escapes);

  @override
  Future<Usage> usage(String task) => _opened().usage(task);

  @override
  Future<ImageSettings> imageSettings(String task) => _opened().imageSettings(task);

  @override
  Future<FirstStart> firstStart(String checkout) => _opened().firstStart(checkout);

  @override
  Future<String> confirmFirstStart(String checkout, String hash) => _opened().confirmFirstStart(checkout, hash);

  PoreloClient _opened() {
    final client = _client;
    // As its backend says: where it cannot be reached, every call ends at once as a lost connection.
    if (client != null) return client;
    if (backend.notReachable case final why?) {
      throw Disconnected(why, reason: DisconnectionReason.setupRefused);
    }
    throw StateError('open() has not answered yet');
  }
}

/// A build, as lines, so it runs through the same machinery a launch does.
///
/// **An extension rather than a member**, so every backend gets it and no fake has to reimplement
/// shaping that is not the backend's job.
extension BuildingAnEnvironment on FleetBackend {
  /// The same build, as lines.
  ///
  /// **The stream erroring is how a failure reaches an operation**, which is what puts the failed
  /// step in the record and keeps it readable afterwards. Nothing else has to know what an outcome
  /// means.
  Stream<String> buildEnvironment(String project, {String? agent, String? rebuild}) async* {
    var failed = '';
    await for (final progress in prepare(project, agent: agent, rebuild: rebuild)) {
      final line = progress.line;
      if (line != null) yield line;
      if (progress.isResult && !progress.built) {
        failed = progress.detail.isEmpty ? progress.outcome! : progress.detail;
      }
    }
    if (failed.isNotEmpty) throw PreparationFailed(failed);
  }
}

/// A build that did not produce an image.
///
/// **It carries the step rather than a code.** A build fails at a line of a Containerfile, and the
/// one thing somebody needs is which line — an exit code would send them to the output to find out
/// what this already knows.
class PreparationFailed implements Exception {
  /// Constructor taking what the daemon said, naming the step.
  const PreparationFailed(this.step);

  /// The step that failed, in the daemon's own words.
  final String step;

  @override
  String toString() => step;
}

/// A `Start` the machine refused, by name.
class StartRefused implements Exception {
  /// Constructor taking the refusal.
  const StartRefused(this.action);

  /// What Start answered instead of starting.
  final StartAction action;

  @override
  String toString() => switch (action) {
    StartAction.running => 'It is already running, so nothing was started.',
    StartAction.needsVault => 'The vault is locked. Unlock it, then start again.',
    StartAction.supersededName => 'It is from before one container per task, and can only be removed.',
    StartAction.notReady => 'This project is not ready to start work.',
    StartAction.predatesRestart =>
      'It was started before this machine restarted, so it cannot be started again. '
          'Copy its workspace out, then remove it.',
    _ => 'Refused: ${action.label}.',
  };
}

/// Turns `Start`'s named refusals into exceptions that say them in words ([startRefusalSaid]): `NoSuchDestination`,
/// `EarlierWorkWaits`, `UpstreamUnreadable` and `SignInNeeded`. Any other error passes as it came.
final StreamTransformer<StartProgress, StartProgress> startRefusalsSaid =
    StreamTransformer<StartProgress, StartProgress>.fromHandlers(
      handleError: (error, stack, sink) => sink.addError(startRefusalSaid(error), stack),
    );

/// Start refused because the task's earlier work still waits at the gate, before anything was
/// created. Said in words, naming that work: it is decided at the gate, and then the task starts.
class EarlierWorkWaits implements Exception {
  /// Constructor taking the task and the work that waits, as the machine named them.
  const EarlierWorkWaits(this.task, {this.commit = '', this.subject = ''});

  /// The task that was not started.
  final String task;

  /// The waiting work's commit, in full; empty when the machine did not name it.
  final String commit;

  /// The waiting work's subject line; empty when the machine did not name it.
  final String subject;

  @override
  String toString() => words();

  /// What it says, the task called [shown], or by its own name where nothing else is known.
  String words([String? shown]) {
    final short = commit.length > 7 ? commit.substring(0, 7) : commit;
    final work = <String>[if (short.isNotEmpty) short, if (subject.isNotEmpty) '"$subject"'].join(' ');
    return '${shown ?? (task.isEmpty ? 'It' : taskNameShown([task]))} was not started: its earlier work '
        '${work.isEmpty ? '' : '$work '}still waits at the gate. Forward it or drop it there, then '
        'start again.';
  }
}

/// Start refused a repository whose upstream it could not read, with no mirror yet to start from,
/// before anything was created. Said as the cause, what the machine tried, and the command that
/// fixes it.
class UpstreamUnreadable implements Exception {
  /// Constructor taking the cause, what was tried and the fix, as the machine named them.
  const UpstreamUnreadable(this.cause, {this.detail = '', this.fix = ''});

  /// `KEY_REFUSED`, `NOT_FOUND`, `UNREACHABLE` or `UNREADABLE`, or `UNKNOWN_HOST_KEY` for a host
  /// whose key changed since it was trusted; a cause this build does not know is said by the rest.
  final String cause;

  /// What was tried, in the machine's own words; empty when it said nothing.
  final String detail;

  /// The command that helps, or empty.
  final String fix;

  /// The cause in words.
  String get why => switch (cause) {
    'KEY_REFUSED' => 'The repository’s server refused what this machine offered for it.',
    'NOT_FOUND' => 'The server has no such repository, or none this credential may read.',
    'UNREACHABLE' => 'Nothing answered from the repository’s server.',
    'UNKNOWN_HOST_KEY' =>
      'The repository’s server offers another key than the one this machine remembers. That is what '
          'somebody in between looks like: find out why before going on.',
    _ => 'The repository could not be read.',
  };

  @override
  String toString() {
    final tried = detail.trim().isEmpty ? '' : ' ${detail.trim()}${detail.trim().endsWith('.') ? '' : '.'}';
    final then = fix.trim().isEmpty ? '' : " Run '${fix.trim()}', then start again.";
    return '$why Nothing was started.$tried$then';
  }
}

/// Start refused a credential for a destination the machine does not declare, before anything
/// existed. Said in words: nothing was created, so there is nothing to clear up or read.
class NoSuchDestination implements Exception {
  /// Constructor taking the credential, as the machine named it.
  const NoSuchDestination(this.credential);

  /// The vault entry whose destination nobody declared: measured, the error's `name` is the entry,
  /// not the destination. Empty when the machine did not name it.
  final String credential;

  @override
  String toString() => credential.isEmpty
      ? 'A credential is for a destination this machine does not declare. Nothing was started.'
      : 'The credential $credential is for a destination this machine does not declare. Nothing was '
            'started; add the destination under Destinations, or give the entry for another.';
}

/// A launch that ran and came back with something other than zero.
///
/// Not a fault in the client and not a lost backend: the operation ran, and it failed. It gets
/// said in the same place a success would have been said.
class OperationFailed implements Exception {
  /// Constructor taking what the launch returned.
  const OperationFailed(
    this.exitCode, {
    this.notCertified = false,
    this.reason,
    this.said = '',
    this.ofAReview = false,
    this.inANamedChat = false,
  });

  /// What the launch returned. Never zero.
  final int exitCode;

  /// Whether this computer refused to certify the start, so the host stopped before any agent ran.
  final bool notCertified;

  /// The machine's word for why the start ended without a task, from its final reply; null where it named none.
  final String? reason;

  /// What the machine printed with its final reply, a line each; empty where it printed nothing.
  final String said;

  /// Whether it was to start the review of a pull request.
  final bool ofAReview;

  /// Whether the person named the chat the task was to talk in.
  final bool inANamedChat;

  /// The same of a start whose chat the person named.
  OperationFailed ofANamedChat() => OperationFailed(
    exitCode,
    notCertified: notCertified,
    reason: reason,
    said: said,
    ofAReview: ofAReview,
    inANamedChat: true,
  );

  /// Whether there is a log worth offering.
  ///
  /// Two of the bands are not failed runs at all. `69` means the run was **refused before
  /// anything was created**, so there is nothing to read — offering a log view there opens an
  /// empty window on a file that was never written.
  bool get leftALog => exitCode != 69;

  /// Whether the run was stopped by its own time limit rather than by going wrong.
  ///
  /// The log is kept, deliberately, and what it managed to do is usually the interesting part.
  bool get ranOutOfTime => exitCode == 124;

  /// Whether nothing ran, as opposed to something running badly.
  ///
  /// Nothing was created either: no container, no workspace, nothing to clear up. More than one
  /// thing answers `69` — no agent installed, and an unattended run whose credential could not be
  /// read — so **the reason is in the output and is never guessed at here.** `Start` has no
  /// outcome vocabulary, which is the gap this band is standing in for.
  bool get nothingRan => exitCode == 69;

  /// What it says to a person, with where the [output] stands on the page that says it.
  String words({String output = 'above'}) => notCertified
      ? 'It was not certified, so no agent ran. What to do is in the output $output.'
      : switch ((startReasonWords(reason, ofAReview: ofAReview, inANamedChat: inANamedChat), exitCode)) {
          (final cause?, _) => '$cause (exit code $exitCode). What it said is in the output $output.',
          (_, final code) => switch (code) {
            // Four bands, not two. Reading every non-zero code as "it failed" throws away the two
            // that are not failures of the work at all.
            124 =>
              'It ran out of the time it was given and was stopped. What it managed to do is '
                  'in the log.',
            // Not "no agent is installed": more than one refusal answers 69, and the daemon prints
            // which. Naming one of them here would be wrong exactly when it was believed.
            69 =>
              'Nothing ran, and nothing was created. It was refused before it began; '
                  'what was refused is in the output $output.',
            _ => 'It ended with code $exitCode. What it said is in the output $output.',
          },
        };

  @override
  String toString() => words();
}

/// What one start has done about being certified.
class _Certifying {
  /// Whether its one certificate was signed.
  bool signed = false;

  /// Why it was refused, to be said last.
  String? refused;
}
