import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;

import 'credentials.dart';
import 'runtime_notice.dart';
import 'start_sources.dart';
import 'task_names.dart';
import 'tasks.dart';
import 'wire.dart';
import 'work_target.dart';

/// A line or step produced while starting a task.
sealed class StartEvent {
  const StartEvent();
}

/// What a host asks this computer to certify before a start goes on.
final class StartCertify {
  /// Constructor taking every field.
  const StartCertify({
    required this.start,
    required this.key,
    required this.principal,
    required this.keyId,
    required this.validBefore,
    required this.certifiers,
  });

  /// Which start waits for the answer, as `Certify` names it.
  final String start;

  /// The public key the task's certificate is for.
  final String key;

  /// The one principal asked, `task:<project>:<task>`.
  final String principal;

  /// The identity the certificate carries.
  final String keyId;

  /// When the certificate ends; a word that does not read is the distant past, which is refused.
  final DateTime validBefore;

  /// The public keys of the project's members, of which the agent's first signs.
  final List<String> certifiers;

  /// Reads one from a reply.
  factory StartCertify.from(contract.CertificateAsk said) => StartCertify(
    start: said.start,
    key: said.key,
    principal: said.principal,
    keyId: said.key_id,
    validBefore: DateTime.tryParse(said.valid_before) ?? DateTime.utc(1970),
    certifiers: said.certifiers,
  );
}

/// One line of the start's detailed output.
final class StartLine extends StartEvent {
  /// Constructor retaining the line verbatim.
  const StartLine(this.line);

  /// What the daemon printed.
  final String line;
}

/// The task the machine starts, where it names it itself.
final class StartNamed extends StartEvent {
  /// Constructor taking its name.
  const StartNamed(this.task);

  /// The task, as its project names it.
  final String task;
}

/// A start step, in the daemon's own words, including values added by newer daemons.
final class StartStep extends StartEvent {
  /// Constructor taking the fields exactly as served.
  const StartStep({
    required this.step,
    required this.state,
    required this.text,
    required this.waitingOn,
    required this.cause,
    this.container,
    this.directory = '',
  });

  /// The step's identity; unknown names remain usable identities.
  ///
  /// `AGENT` in state `STARTED` says the task stands and its agent runs.
  final String step;

  /// Its state, including names this build does not know.
  final String state;

  /// The daemon's description of this step.
  final String text;

  /// What a waiting step depends on.
  final String waitingOn;

  /// The dependency's last error line when this step failed.
  final String cause;

  /// The task's container, from the step after the container was made on; null before, or from a machine that does
  /// not say.
  final String? container;

  /// On `CHECKOUT`, the directory whose repository is fetched and added; empty otherwise.
  final String directory;

  /// What tells this step from the others of its start: one for each directory where the step names one.
  String get identity => directory.isEmpty ? step : '$step $directory';

  /// Reads one from a reply.
  factory StartStep.from(contract.StartStep said) => StartStep(
    step: said.step,
    state: said.state,
    text: said.text,
    waitingOn: said.waitingOn,
    cause: said.cause,
    container: switch (said.container) {
      '' => null,
      final container => container,
    },
    directory: said.directory ?? '',
  );

  /// Reads one from an operation's record, each field without assuming its type.
  factory StartStep.fromStored(Map<String, dynamic> stored) {
    String text(String key) => stored[key] is String ? stored[key] as String : '';
    return StartStep(
      step: text('step'),
      state: text('state'),
      text: text('text'),
      waitingOn: text('waitingOn'),
      cause: text('cause'),
      directory: text('directory'),
    );
  }

  /// The fields kept with the operation's record.
  Map<String, Object?> toStored() => <String, Object?>{
    'step': step,
    'state': state,
    'text': text,
    'waitingOn': waitingOn,
    'cause': cause,
    if (directory.isNotEmpty) 'directory': directory,
  };
}

/// What `Start` would do to one task, answered before anybody presses it.
///
/// Not an enum, by the rule [Outcome] states: the contract says this set will grow.
class StartAction {
  /// The name exactly as the backend sent it; empty from a daemon too old to say.
  final String name;

  /// Constructor with the wire value.
  const StartAction(this.name);

  /// Nothing exists under this name, and Start creates it.
  static const create = StartAction('CREATE');

  /// It is stopped, and Start brings it back with its workspace.
  static const resume = StartAction('RESUME');

  /// It is already running, and Start refuses.
  static const running = StartAction('RUNNING');

  /// It would come back, but the vault holding its gate token is locked.
  static const needsVault = StartAction('NEEDS_VAULT');

  /// Its name is from before one container per task, so it only removes.
  static const supersededName = StartAction('SUPERSEDED_NAME');

  /// Something not specific to this task is in the way; `startDetail` says what.
  static const notReady = StartAction('NOT_READY');

  /// It was started before this machine restarted: its sockets went with the restart, so it cannot
  /// come back. `startDetail` says how to copy its workspace out before removing it.
  static const predatesRestart = StartAction('PREDATES_RESTART');

  /// Its container was up and its agent's run had ended: Start ran the agent again in it, continuing its session.
  /// Said only in Start's reply, never as a task's own action.
  static const rerun = StartAction('RERUN');

  /// Every value this build was written against.
  static const known = <StartAction>[
    create,
    resume,
    running,
    needsVault,
    supersededName,
    notReady,
    predatesRestart,
    rerun,
  ];

  /// Whether this build knows what this value means.
  bool get isKnown => known.contains(this);

  /// Whether the daemon said anything at all.
  bool get said => name.isNotEmpty;

  /// Whether Start would do something rather than refuse.
  bool get starts => this == create || this == resume || this == rerun;

  /// The value as a phrase, for a person.
  String get label => name.toLowerCase().replaceAll('_', ' ');

  @override
  bool operator ==(Object other) => other is StartAction && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// How somebody is meant to be involved in a task.
class Mode {
  /// Constructor taking the name as the contract spells it.
  const Mode(this.name);

  /// The value as it came.
  final String name;

  /// A terminal in the container, with no agent started in it.
  static const shell = Mode('SHELL');

  /// The agent's own session, attached, with a person working through it.
  static const agent = Mode('AGENT');

  /// Started with a prompt and left to run. Nobody is expected to be watching.
  static const unattended = Mode('UNATTENDED');

  /// The values this build knows.
  static const known = <Mode>[shell, agent, unattended];

  /// Whether this build knows what it means.
  bool get recognized => known.any((value) => value.name == name);

  /// How the person is involved, in words, with [agent] as the agent is called.
  String wordsWith(String agent) => switch (name) {
    'SHELL' => 'You work in a shell, no agent',
    'AGENT' => 'You work with $agent in its console',
    'UNATTENDED' => 'Unattended, against a prompt',
    '' => 'not recorded',
    _ => name.toLowerCase().replaceAll('_', ' '),
  };

  @override
  bool operator ==(Object other) => other is Mode && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// Where a run works, as the machine says it: exactly one of a push at its gate, a pull request, or the task's own
/// pull request.
class RunPlace {
  /// The push at the gate, by its repository (null for the task's own) and its name.
  final ({String? repository, String name})? gatePush;

  /// A pull request's https address.
  final String? pullRequest;

  /// The number of [pullRequest], as its forge's adapter answered it; null where the machine does not say it.
  final int? pullRequestNumber;

  /// Whether it is the task's own pull request, the one its pushes opened.
  final bool ownPullRequest;

  /// The commit the gate push is at, where the machine says it, as a trial pinned to it is; null where it does not.
  final String? gatePushCommit;

  /// Constructor taking every part; exactly one is meant to be set.
  const RunPlace({
    this.gatePush,
    this.pullRequest,
    this.pullRequestNumber,
    this.ownPullRequest = false,
    this.gatePushCommit,
  });

  /// Reads one from a reply, with the [number] its pull request has; null where not exactly one part can be read, since
  /// a place guessed is worse than none.
  static RunPlace? from(contract.Place said, {int? number}) {
    final push = switch (said.gatePush) {
      final push? when push.name.isNotEmpty => push,
      _ => null,
    };
    final pullRequest = switch (said.pullRequest) {
      '' => null,
      final address => address,
    };
    final own = said.ownPullRequest == true;
    final set = [push != null, pullRequest != null, own].where((each) => each).length;
    if (set != 1) return null;
    final repository = push?.repository ?? '';
    final commit = push?.commit ?? '';
    return RunPlace(
      gatePush: push == null ? null : (repository: repository.isEmpty ? null : repository, name: push.name),
      pullRequest: pullRequest,
      pullRequestNumber: pullRequest == null ? null : number,
      ownPullRequest: own,
      gatePushCommit: commit.isEmpty ? null : commit,
    );
  }

  /// The place in words, after "at": a pull request by its repository and number, so two of the same number on
  /// different repositories are told apart, or by its address where the machine did not say the number.
  String get words => wordsCalling((task) => taskNameShown([task]));

  /// [words], the task a gate push is named after called as [called] says.
  String wordsCalling(String Function(String task) called) {
    if (gatePush case final push?) {
      final name = called(push.name);
      return 'the gate push ${push.repository == null ? name : '${push.repository}/$name'}';
    }
    if (pullRequest case final address?) {
      final repository = _repositoryOf(address, pullRequestNumber);
      return repository == null ? 'pull request $address' : 'pull request $repository#$pullRequestNumber';
    }
    return 'its own pull request';
  }

  /// What stands before the forge's own word for its pull requests and [number] in [address]; null where it does not
  /// end in that number or names no repository.
  static String? _repositoryOf(String address, int? number) {
    if (number == null) return null;
    final segments = <String>[...?Uri.tryParse(address)?.pathSegments.where((each) => each.isNotEmpty)];
    if (segments.length < 4 || segments.removeLast() != '$number') return null;
    segments.removeLast();
    // A forge that sets its pages apart from its repositories does it by a segment "-".
    if (segments.last == '-') segments.removeLast();
    return segments.length < 2 ? null : segments.join('/');
  }

  /// As `Start` takes it.
  contract.Place toWire() => contract.Place(
    gatePush: switch (gatePush) {
      final push? => contract.GatePush(repository: push.repository, name: push.name, commit: gatePushCommit),
      null => null,
    },
    pullRequest: pullRequest,
    ownPullRequest: ownPullRequest ? true : null,
  );

  @override
  bool operator ==(Object other) =>
      other is RunPlace &&
      other.gatePush == gatePush &&
      other.pullRequest == pullRequest &&
      other.pullRequestNumber == pullRequestNumber &&
      other.ownPullRequest == ownPullRequest &&
      other.gatePushCommit == gatePushCommit;

  @override
  int get hashCode => Object.hash(gatePush, pullRequest, pullRequestNumber, ownPullRequest, gatePushCommit);
}

/// The parts of a start an order names: its workspace, its equipment and its rights, handed to `Start` as they are.
/// **[rights] is never absent**: a start that left it out would take the machine's default set, so an order that
/// names no right at all is an empty list, which the machine keeps as a task holding no right.
class StartParts {
  /// Constructor taking every part; the rights and the project's services are always named.
  const StartParts({
    required this.rights,
    required this.projectServices,
    this.readOnly = false,
    this.allRepositories = false,
    this.noGate = false,
    this.place,
    this.readLanded = const <String>[],
  });

  /// The rights the task holds, in the machine's words, actions and judgments in one list.
  final List<String> rights;

  /// Whether it gets the project's services.
  final bool projectServices;

  /// Whether its one repository is read only, with no gate.
  final bool readOnly;

  /// Whether it reads every repository of the project, each read only, with no gate.
  final bool allRepositories;

  /// Whether it has no workspace and no gate.
  final bool noGate;

  /// Where it works, as `Start` takes it; another task's push or pull request makes its workspace that task's work.
  /// Null for its own.
  final contract.Place? place;

  /// The tasks whose landed work it reads.
  final List<String> readLanded;
}

/// A kind of project recognized by the machine.
class ProjectKind {
  /// Constructor retaining the machine's identity and name.
  const ProjectKind({required this.key, required this.name});

  /// Its open contract key.
  final String key;

  /// Its name for a person.
  final String name;

  /// Reads one from a reply.
  factory ProjectKind.from(contract.ProjectKind said) => ProjectKind(key: said.key, name: said.name);
}

/// One source's request for a tool version.
class FirstStartAsk {
  /// Constructor retaining the request, including an empty version.
  const FirstStartAsk({required this.value, required this.source});

  /// The version or range requested; empty when none is requested.
  final String value;

  /// Where it was requested.
  final String source;

  /// Reads one from a reply.
  factory FirstStartAsk.from(contract.FirstStartAsk said) => FirstStartAsk(value: said.value, source: said.source);
}

/// A tool and whether the machine can meet what the project asks of it.
class FirstStartTool {
  /// Constructor retaining every part of the machine's answer.
  const FirstStartTool({required this.key, required this.name, this.version, this.failure, required this.asks});

  /// Its open contract key.
  final String key;

  /// Its name for a person.
  final String name;

  /// The version the task gets, or null when none is known.
  final String? version;

  /// Why the request may not be met; null alone means success.
  final String? failure;

  /// What each source requests.
  final List<FirstStartAsk> asks;

  /// Reads one from a reply.
  factory FirstStartTool.from(contract.FirstStartTool said) => FirstStartTool(
    key: said.key,
    name: said.name,
    version: said.version,
    failure: said.failure,
    asks: said.asks.map(FirstStartAsk.from).toList(),
  );
}

/// What a first start in a checkout on this computer is to do. Asking changes nothing.
class FirstStart {
  /// Nothing is configured and something was recognized: [file] would be written.
  static const askNew = 'ASK_NEW';

  /// This machine approved what the checkout holds: nothing to ask.
  static const known = 'KNOWN';

  /// One of the words above, or `NO_PLUGIN` or `NOTHING_RECOGNIZED`.
  final String outcome;

  /// Remarks about this checkout; they change nothing a yes writes.
  final List<String> notes;

  /// The kinds of project recognized, in the machine's order.
  final List<ProjectKind> kinds;

  /// The tools requested, including those whose requests could not be met.
  final List<FirstStartTool> tools;

  /// Problems that belong to no tool.
  final List<String> failures;

  /// What was found, for a person to read before a yes.
  final List<Finding> found;

  /// The network access a yes opens.
  final List<String> hosts;

  /// Those of [hosts] only the checkout names, in no curated set; with any, a yes is not the default.
  final List<String> marked;

  /// The text a yes approves; for a file already there, each line printable, under a `--- <name> ---` line.
  final String file;

  /// Which file a yes writes or approves, `porelo.yml` or `project.yml`; empty from a Porelo older than the field,
  /// which writes `project.yml`.
  final String fileName;

  /// The project it would be or is.
  final String project;

  /// What a yes names, so that it holds only for the text shown.
  final String hash;

  /// The file a yes writes or approves, as a person reads its name.
  String get fileWords => fileName.isEmpty ? 'project.yml' : fileName;

  /// Constructor taking every field.
  const FirstStart({
    required this.outcome,
    this.notes = const <String>[],
    this.kinds = const <ProjectKind>[],
    this.tools = const <FirstStartTool>[],
    this.failures = const <String>[],
    this.found = const <Finding>[],
    this.hosts = const <String>[],
    this.marked = const <String>[],
    this.file = '',
    this.fileName = '',
    this.project = '',
    this.hash = '',
  });

  /// Everything that went wrong, for a person: what each tool says of itself, by its name, then the rest.
  List<String> get problems => [
    for (final tool in tools)
      if (tool.failure case final failure?)
        if (failure.isEmpty)
          '${tool.name.isEmpty ? tool.key : tool.name} could not be set up, and the machine gave no reason.'
        else
          tool.name.isEmpty || '$failure '.startsWith('${tool.name} ') ? failure : '${tool.name}: $failure',
    ...failures,
  ];

  /// Whether it asks a person.
  bool get asks => outcome == askNew;

  /// Reads one from a reply.
  factory FirstStart.from(contract.FirstStartAnswer said) => FirstStart(
    outcome: said.outcome,
    notes: said.notes,
    kinds: said.kinds.map(ProjectKind.from).toList(),
    tools: said.tools.map(FirstStartTool.from).toList(),
    failures: said.failures,
    found: said.found.map(Finding.from).toList(),
    hosts: said.hosts,
    marked: said.marked,
    file: said.file,
    fileName: said.fileName,
    project: said.project,
    hash: said.hash,
  );
}

/// Whether work can start, and what stands in the way.
///
/// **Not a Dart enum**, by the rule that already covers [Outcome]: a value added later must render
/// rather than throw.
class StartOutcome {
  /// Constructor taking the name as the contract spells it.
  const StartOutcome(this.name);

  /// The value as it came.
  final String name;

  /// Everything is in place.
  static const ready = StartOutcome('READY');

  /// Nothing is installed to run.
  static const noAgent = StartOutcome('NO_AGENT');

  /// The named agent is not installed here.
  static const unknownAgent = StartOutcome('UNKNOWN_AGENT');

  /// More than one is installed and none was named.
  static const severalAgents = StartOutcome('SEVERAL_AGENTS');

  /// The agent names no default provider, so one has to be chosen. **A provider, not a secret.**
  static const noProviderChosen = StartOutcome('NO_PROVIDER_CHOSEN');

  /// The named provider is not one this machine knows.
  static const unknownProvider = StartOutcome('UNKNOWN_PROVIDER');

  /// The provider does not speak what the agent expects.
  static const wrongDialect = StartOutcome('WRONG_DIALECT');

  /// Nothing recorded a project file, so there is nothing to start against.
  static const noProjectFile = StartOutcome('NO_PROJECT_FILE');

  /// The vault holds no credential under the name that was looked for. **Storing a secret.**
  static const credentialMissing = StartOutcome('CREDENTIAL_MISSING');

  /// There is a credential and it cannot be used as this provider needs it.
  static const credentialUnusable = StartOutcome('CREDENTIAL_UNUSABLE');

  /// The vault is shut, so nothing can say what it holds. **Unlocking, at the machine.**
  static const vaultLocked = StartOutcome('VAULT_LOCKED');

  /// The task name is not one a task can have. `detail` names the rule and, where one exists, a
  /// name that would do. **Retyping the name**, nothing else.
  static const badTaskName = StartOutcome('BAD_TASK_NAME');

  /// No repository was named, and Porelo never picks one. **The start dialog's required
  /// choice**, the way [severalAgents] is the agent's; `detail` names what there is.
  static const noRepositoryChosen = StartOutcome('NO_REPOSITORY_CHOSEN');

  /// A repository was named that the project does not have. `detail` lists what it has.
  static const unknownRepository = StartOutcome('UNKNOWN_REPOSITORY');

  /// A credential the project or the run names is for a destination nobody declared here, or the
  /// run points one of the project's elsewhere. `credential` names it, `detail` says which named it.
  static const unknownDestination = StartOutcome('UNKNOWN_DESTINATION');

  /// An entry a person grants in a browser has no grant yet. `credential` names it, `detail` gives
  /// the command that grants it. **Granting, once**: not storing a secret, not unlocking.
  static const authorizationNeeded = StartOutcome('AUTHORIZATION_NEEDED');

  /// The task cannot be online; `detail` says why. Also for a guarded start whose checkout sets its class in its files.
  static const onlineRefused = StartOutcome('ONLINE_REFUSED');

  /// No credential of the person's answers what the task needs at its forge.
  static const forgeCredentialMissing = StartOutcome('FORGE_CREDENTIAL_MISSING');

  /// An online start, and the person's ssh agent holds no key to sign with.
  static const signingKeyMissing = StartOutcome('SIGNING_KEY_MISSING');

  /// The chosen repository's upstream refused what this machine offered: no key it accepts, or a
  /// token it does not. Read only where no mirror holds the repository yet; `detail` names what was
  /// offered and ends with the command that fixes it.
  static const upstreamKeyRefused = StartOutcome('UPSTREAM_KEY_REFUSED');

  /// The upstream's host answered and has no such repository, or none the credential may read.
  static const upstreamNotFound = StartOutcome('UPSTREAM_NOT_FOUND');

  /// Nothing answered from the upstream's host.
  static const upstreamUnreachable = StartOutcome('UPSTREAM_UNREACHABLE');

  /// The upstream could not be read for another cause; `detail` carries git's own last line.
  static const upstreamUnreadable = StartOutcome('UPSTREAM_UNREADABLE');

  /// A repository of the start cannot take part; `sources` says which and why.
  static const sourcesRefused = StartOutcome('SOURCES_REFUSED');

  /// The project has services of the host, which a task without a gate cannot reach.
  static const hostServicesNeedAGate = StartOutcome('HOST_SERVICES_NEED_A_GATE');

  /// The new checkout cannot be made where it was asked for; `checkoutReason` says why.
  static const checkoutRefused = StartOutcome('CHECKOUT_REFUSED');

  /// In `default`, the repository's `porelo.yml` sets what this machine has not allowed; `settingsToAllow` lists
  /// only what changed, and `settingsHash` is what an allowance of exactly that names.
  static const settingsNotAllowed = StartOutcome('SETTINGS_NOT_ALLOWED');

  /// In a project of an organization, a commit changed `porelo.yml` with nobody's signature who may sign it; `file`
  /// and `commit` name it. Nothing here allows it.
  static const settingsUnsigned = StartOutcome('SETTINGS_UNSIGNED');

  /// The machine's host settings are there and say no kind of installation that can be read, so whether it is a
  /// host cannot be said; `detail` names the file and why. Nothing starts until it is read again.
  static const hostUnread = StartOutcome('HOST_UNREAD');

  /// Too little of the memory the person may use on this machine is free for one more task; `detail` gives the figures.
  /// `Start` refuses it in every mode. **Stopping a task**, then asking again.
  static const memoryShort = StartOutcome('MEMORY_SHORT');

  /// The runtime the project asks for cannot run a task on this machine; `detail` says why and names the command that
  /// mends it. `Start` refuses it in every mode.
  static const runtimeUnavailable = StartOutcome('RUNTIME_UNAVAILABLE');

  /// The values this build knows.
  static const known = <StartOutcome>[
    ready,
    badTaskName,
    noAgent,
    unknownAgent,
    severalAgents,
    noProviderChosen,
    unknownProvider,
    wrongDialect,
    noProjectFile,
    credentialMissing,
    credentialUnusable,
    vaultLocked,
    noRepositoryChosen,
    unknownRepository,
    unknownDestination,
    authorizationNeeded,
    upstreamKeyRefused,
    upstreamNotFound,
    upstreamUnreachable,
    upstreamUnreadable,
    settingsNotAllowed,
    settingsUnsigned,
    hostUnread,
    memoryShort,
    runtimeUnavailable,
  ];

  /// Whether this build knows what it means.
  bool get recognized => known.any((value) => value.name == name);

  /// Whether the repository's upstream could not be read: a refusal that can be fixed and asked
  /// about again, whose `detail` ends with the command that fixes it.
  bool get upstreamCannotBeRead => const <StartOutcome>[
    upstreamKeyRefused,
    upstreamNotFound,
    upstreamUnreachable,
    upstreamUnreadable,
  ].contains(this);

  /// Whether this is answered at the machine rather than here.
  ///
  /// A daemon has no terminal to take a passphrase at, so unlocking is not something this
  /// interface can offer — and saying *"this happens at the machine"* is a different sentence from
  /// *"this cannot be done"*.
  bool get answeredAtTheMachine => name == 'VAULT_LOCKED';

  @override
  bool operator ==(Object other) => other is StartOutcome && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// One service a project file names, with the instance serving it: `Projects`' `services`.
class ProjectService {
  /// Constructor taking both.
  const ProjectService({required this.service, required this.instance});

  /// The service: `git`, `review`, `build`, or a newer one as it comes.
  final String service;

  /// The instance serving it: its adapter and address.
  final CredentialInstance instance;
}

/// A credential a machine's vault lacks for something beside the agent, and what to run **on that machine** to
/// make it: `CanStart`'s `missing`, and a task's `buildsCredential`.
class MissingCredential {
  /// Constructor taking every field.
  const MissingCredential({
    required this.purpose,
    this.need,
    this.storeCommand = const <String>[],
    this.afterStore = '',
  });

  /// What it is for, the wire's `for`: `builds`, or one this build does not know, shown as it comes.
  final String purpose;

  /// What is needed: the service, its instance and the holder, as a credential is found by; null where the machine
  /// named none, or one with a word that is no plain text (see [CredentialNeed.from]).
  final CredentialNeed? need;

  /// What to run on the machine to make it, as arguments, reading nothing on standard input; empty where the
  /// machine named none, or one this window would not run (see [plainWords]).
  final List<String> storeCommand;

  /// What it takes once [storeCommand] ran: `ask-again` (whether work can start is answered anew) or `restart`
  /// (a task follows its builds only from its next start), or one this build does not know, shown as it comes.
  final String afterStore;

  /// Reads one from a reply.
  factory MissingCredential.from(contract.MissingCredential said) => MissingCredential(
    purpose: said.for_,
    need: CredentialNeed.from(said.need),
    storeCommand: plainWords(said.storeCommand),
    afterStore: said.afterStore,
  );

  static final _unsafe = RegExp('[\\x00-\\x1f\\x7f-\\x9f\\u2028\\u2029]');

  /// [words] as a command's arguments, or empty where it is no list, is empty, or holds a word that is no text, is
  /// empty, or holds a control or line separator: such a command is never offered to run or copy.
  static List<String> plainWords(Object? words) => switch (words) {
    final List<dynamic> all when all.isNotEmpty && all.every(_plain) => all.cast<String>().toList(),
    _ => const <String>[],
  };

  /// [word] without blanks around it, or empty where it is no text or holds a control or line separator.
  static String plainWord(Object? word) => word is String && !_unsafe.hasMatch(word) ? word.trim() : '';

  static bool _plain(Object? word) => word is String && word.isNotEmpty && !_unsafe.hasMatch(word);
}

/// Whether a run can start, asked before anything is created.
///
/// The rule it answers lives on the daemon and is not restated here: which credential a run needs
/// turns on the agent's declaration, the installed providers, the run's own override **and what
/// the vault already holds** — an older vault answers under the agent's name rather than the
/// provider's. A client holds one of the four.
class Readiness {
  /// Whether work can start.
  ///
  /// Never disagrees with [outcome]: `READY` is the only value that sets it.
  final bool ready;

  /// What stands in the way, or `READY`.
  final StartOutcome outcome;

  /// The agent that would run.
  final String agent;

  /// The provider that would be used.
  final String provider;

  /// The name the credential was looked for under, as the machine says it.
  final String credential;

  /// Prose for a person. **Never parsed.**
  final String detail;

  /// With `CREDENTIAL_MISSING`, what to run on the machine to store it, as arguments; empty otherwise
  /// and from a Porelo older than the field.
  final List<String> storeCommand;

  /// With `CREDENTIAL_MISSING` for an agent found signed in by a route the import can take, what to run on
  /// the machine to copy what it holds into the vault, as arguments; offered before [storeCommand].
  final List<String> importCommand;

  /// With `CREDENTIAL_MISSING`, the agent's own sign-in into the vault (`porelo vault login`), as arguments; offered
  /// first, before [importCommand]. Empty where it cannot run on this machine, as for a provider granted by
  /// `vault authorize`, and from a Porelo older than the field.
  final List<String> loginCommand;

  /// Where the agent was named: `FLAG`, `PROJECT`, `SIGNED_IN` or `ONLY_ONE`, and an unknown one as it
  /// comes. Empty when none was settled, and **from a Porelo older than the field, which is no choice of
  /// the machine's to rely on**.
  final String agentSource;

  /// Where the agent's sign-in was found, a path on the machine, or empty.
  final String agentFoundIn;

  /// With `SEVERAL_AGENTS`, the agents found signed in, to put first.
  final List<String> signedIn;

  /// With `UNKNOWN_HOST_KEY` and `HOST_KEY_CHANGED`, the repository's host the machine has never met
  /// (or met with another key); empty otherwise.
  final String host;

  /// The keys that host offers now, with those outcomes.
  final List<HostKey> hostKeys;

  /// With `SETTINGS_NOT_ALLOWED`, what the repository's `porelo.yml` sets that this machine has not allowed: only
  /// what is new, changed or removed since the last allowance.
  final List<SettingToAllow> settingsToAllow;

  /// With `SETTINGS_NOT_ALLOWED`, what an allowance names, so that it holds only for [settingsToAllow] as shown.
  final String settingsHash;

  /// With `SETTINGS_UNSIGNED`, the file whose change nobody who may sign it signed.
  final String file;

  /// With `SETTINGS_UNSIGNED`, the commit that changed it.
  final String commit;

  /// Credentials the machine's vault lacks for something beside the agent; **they hold no start back**. Empty
  /// where none is missing, off a host, with a shut vault, and from a Porelo older than the field.
  final List<MissingCredential> missing;

  /// One check for each repository the start would work on, in the order they were asked about; empty for a start on
  /// one repository alone, and **where the question never got that far, which is no check passed**.
  final List<SourceCheck> sources;

  /// With `CHECKOUT_REFUSED`, why, as the machine's word: `FOLDER_MISSING`, `NOT_WRITABLE`, `NAME_TAKEN`,
  /// or `NAME_REFUSED`, or one this build does not know; empty otherwise.
  final String checkoutReason;

  /// Whether the machine says work can start on exactly [asked]: a check passed for each of them, in their order.
  bool readyFor(List<ChosenSource> asked) =>
      ready &&
      sources.length == asked.length &&
      sources.every((each) => each.ready) &&
      <int>[
        for (var at = 0; at < asked.length; at++)
          if (sources[at].directory != asked[at].takes) at,
      ].isEmpty;

  /// Where the task's work would go, as soon as the repository is settled, whatever the outcome; null before, where
  /// there is no gate, and in an offline project.
  final WorkTarget? target;

  /// With `FORGE_CREDENTIAL_MISSING`, the forge that is asked and the one command to run on the machine; null otherwise,
  /// or where the machine did not say.
  final ({String address, List<String> command})? missingForgeCredential;

  /// With `SIGNING_KEY_MISSING`, what to run on the machine to add a key, as arguments; empty otherwise.
  final List<String> addKeyCommand;

  /// What is still to be said before the first task under a weaker runtime starts there; null where nothing is.
  final RuntimeNotice? runtimeNotice;

  /// The one command the machine names for what is missing at the forge or for signing; empty where it names none.
  List<String> get commandThatHelps => missingForgeCredential?.command ?? addKeyCommand;

  /// Constructor taking every field.
  const Readiness({
    required this.ready,
    required this.outcome,
    required this.agent,
    required this.provider,
    required this.credential,
    required this.detail,
    this.storeCommand = const <String>[],
    this.importCommand = const <String>[],
    this.loginCommand = const <String>[],
    this.agentSource = '',
    this.agentFoundIn = '',
    this.signedIn = const <String>[],
    this.host = '',
    this.hostKeys = const <HostKey>[],
    this.settingsToAllow = const <SettingToAllow>[],
    this.settingsHash = '',
    this.file = '',
    this.commit = '',
    this.missing = const <MissingCredential>[],
    this.sources = const <SourceCheck>[],
    this.checkoutReason = '',
    this.target,
    this.missingForgeCredential,
    this.addKeyCommand = const <String>[],
    this.runtimeNotice,
  });

  /// The same answer, naming [chosen] where the machine named no agent: a refusal about an agent
  /// said without its name reads " is not installed on this machine.".
  Readiness naming(String? chosen) => agent.isNotEmpty || chosen == null || chosen.isEmpty
      ? this
      : Readiness(
          ready: ready,
          outcome: outcome,
          agent: chosen,
          provider: provider,
          credential: credential,
          detail: detail,
          storeCommand: storeCommand,
          importCommand: importCommand,
          loginCommand: loginCommand,
          agentSource: agentSource,
          agentFoundIn: agentFoundIn,
          signedIn: signedIn,
          host: host,
          hostKeys: hostKeys,
          settingsToAllow: settingsToAllow,
          settingsHash: settingsHash,
          file: file,
          commit: commit,
          missing: missing,
          sources: sources,
          checkoutReason: checkoutReason,
          target: target,
          missingForgeCredential: missingForgeCredential,
          addKeyCommand: addKeyCommand,
          runtimeNotice: runtimeNotice,
        );

  /// Reads one from a reply.
  factory Readiness.from(contract.CanStartAnswer said) => Readiness(
    ready: said.ready,
    outcome: StartOutcome(said.outcome),
    agent: said.agent,
    provider: said.provider,
    credential: said.credential,
    detail: said.detail,
    storeCommand: said.storeCommand,
    importCommand: said.importCommand,
    loginCommand: said.loginCommand,
    agentSource: said.agentSource,
    agentFoundIn: said.agentFoundIn,
    signedIn: said.signedIn,
    host: said.host,
    hostKeys: said.hostKeys.map(HostKey.from).toList(),
    settingsToAllow: said.settingsToAllow.map(SettingToAllow.from).toList(),
    settingsHash: said.settingsHash,
    file: said.file,
    commit: said.commit,
    missing: said.missing.map(MissingCredential.from).toList(),
    sources: List.unmodifiable(said.sources.map(SourceCheck.from)),
    checkoutReason: said.checkoutReason ?? '',
    target: readOrNull(said.target, WorkTarget.from),
    missingForgeCredential: readOrNull(
      said.missingForgeCredential,
      (missing) => (address: missing.address, command: missing.command),
    ),
    addKeyCommand: said.addKeyCommand,
    runtimeNotice: switch (said.runtimeNotice) {
      final notice? => RuntimeNotice.from(notice),
      null => null,
    },
  );

  /// The forge a credential is missing for, with nothing of its address but where it leads; empty where that cannot be
  /// told from a credential in it.
  String get _missingFor {
    final at = Uri.tryParse(missingForgeCredential?.address ?? '');
    if (at == null || at.host.isEmpty || at.path.contains('@')) return '';
    return '${Uri(scheme: at.scheme, host: at.host, port: at.hasPort ? at.port : null, path: at.path)}';
  }

  /// What to do about it, in one line, or empty when there is nothing to do.
  ///
  /// **Three of these are different actions**, and confusing them sends somebody to the wrong
  /// place: choosing a provider is not storing a secret, and neither is unlocking a vault.
  String get whatToDo => switch (outcome.name) {
    'READY' => '',
    'NO_PROVIDER_CHOSEN' => 'This agent names no default provider. Choose one — this is a provider, not a secret.',
    'CREDENTIAL_MISSING' =>
      credential.isEmpty
          ? 'The vault holds no credential for this.'
          : 'The vault holds no credential called $credential. Store one and try again.',
    'CREDENTIAL_UNUSABLE' =>
      'There is a credential called $credential and it cannot be used the way this provider '
          'needs it.',
    'VAULT_LOCKED' =>
      'The vault is shut, so nothing here can say what it holds. Unlock it at the machine: '
          'a daemon has no terminal to take a passphrase at.',
    'NO_AGENT' => 'Nothing is installed here to run work with.',
    'UNKNOWN_AGENT' => '$agent is not installed on this machine.',
    'UNKNOWN_HOST_KEY' =>
      'This machine has never met ${host.isEmpty ? 'the repository’s server' : host}, so '
          'it cannot fetch from there yet. Trust its key first.',
    'HOST_KEY_CHANGED' =>
      '${host.isEmpty ? 'The repository’s server' : host} offers another key than the one '
          'this machine remembers. That is what somebody in between looks like: find out why before going on.',
    'UPSTREAM_KEY_REFUSED' => 'The repository’s server refused what this machine offered for it.',
    'UPSTREAM_NOT_FOUND' => 'The server has no such repository, or none this credential may read.',
    'UPSTREAM_UNREACHABLE' => 'Nothing answered from the repository’s server.',
    'UPSTREAM_UNREADABLE' => 'The repository could not be read.',
    'SEVERAL_AGENTS' => 'More than one agent is installed. Choose which to run.',
    // Without one named, as for a start without an agent, the machine's own words below say which it is.
    'UNKNOWN_PROVIDER' when provider.isNotEmpty => '$provider is not a provider this machine knows.',
    'WRONG_DIALECT' => '$provider does not speak what $agent expects.',
    'NO_PROJECT_FILE' => 'No project file is recorded, and starting takes one.',
    'BAD_TASK_NAME' => detail.isEmpty ? 'This is not a name a task can have.' : detail,
    'NO_REPOSITORY_CHOSEN' => 'Choose which repository the work starts in.',
    'UNKNOWN_REPOSITORY' => detail.isEmpty ? 'The project has no repository of that name.' : detail,
    'AUTHORIZATION_NEEDED' =>
      'Nobody has granted $credential yet. It is granted once, in a browser, and later tasks use it.',
    'UNKNOWN_DESTINATION' =>
      detail.isEmpty ? '$credential is for a destination this machine does not declare.' : detail,
    'SETTINGS_NOT_ALLOWED' =>
      'The repository\'s porelo.yml sets what this machine has not allowed yet. Read it, and allow it to start.',
    'SETTINGS_UNSIGNED' =>
      '${file.isEmpty ? 'porelo.yml' : file} was changed${commit.isEmpty ? '' : ' in $commit'} without the signature '
          'of a project admin or a developer of this repository, so nothing starts with it. It is signed in the '
          'repository, not here.',
    'HOST_UNREAD' =>
      'Whether this machine is a host cannot be read, so nothing starts here'
          '${detail.isEmpty ? '.' : ': $detail'}',
    'FORGE_CREDENTIAL_MISSING' =>
      'The machine holds no credential for ${_missingFor.isEmpty ? 'the forge the work goes to' : _missingFor}. '
          'Give it one, then ask again.',
    'SIGNING_KEY_MISSING' => 'Your SSH agent on this machine holds no Ed25519 key, and online work is signed with one. Add one, then ask again.',
    'MEMORY_SHORT' =>
      'Too little of your memory on this machine is free for one more task. Stop a task, then try again.',
    // The daemon's own words rather than silence: a runtime that cannot run says there what mends it, and so does what
    // was added after this build shipped.
    _ => detail.isEmpty ? 'This cannot start, and nothing said why.' : detail,
  };
}

/// One setting a repository's `porelo.yml` sets that this machine has not allowed, as the machine words it.
class SettingToAllow {
  /// Where in the file, as a dotted path: `egress.domains`.
  final String key;

  /// What it is to be, as text to show; empty when it is removed.
  final String value;

  /// What it was when last allowed, as text to show; empty when it is new.
  final String was;

  /// Whether the repository takes it away.
  final bool removed;

  /// Constructor taking every field.
  const SettingToAllow({required this.key, this.value = '', this.was = '', this.removed = false});

  /// Reads one from a reply.
  factory SettingToAllow.from(contract.SettingToAllow said) =>
      SettingToAllow(key: said.key, value: said.value, was: said.was, removed: said.removed);
}

/// What a machine said to an allowance of a repository's settings.
class SettingsAllowed {
  /// `ALLOWED`, `CHANGED` when the file moved since it was shown, or one added later, as it came.
  final String outcome;

  /// The machine's own words. Never parsed.
  final String detail;

  /// Constructor taking every field.
  const SettingsAllowed({required this.outcome, this.detail = ''});

  /// Whether the settings shown are allowed now; nothing else is.
  bool get allowed => outcome == 'ALLOWED';

  /// Reads one from a reply.
  factory SettingsAllowed.from(contract.AllowSettingsAnswer said) => SettingsAllowed(outcome: said.outcome);
}

/// One provider's model, as a start on a project that names none settles it, as `ProviderModels` answers it.
class ProviderModel {
  /// The provider, by the name `Providers` reports.
  final String provider;

  /// The model's id, as `Start` takes it (`claude-opus-5-5`); `""` where nothing names one and the agent runs its
  /// own default.
  final String model;

  /// What a person is shown for it, as the file that named it gives it (`Opus 5.5`); empty where it gives none.
  final String label;

  /// Where it is named: `repository`, `project`, or `agent` where nothing names one, kept as said.
  final String from;

  /// Constructor taking every field.
  const ProviderModel({required this.provider, required this.model, this.label = '', this.from = ''});

  /// What to call it for a person: its label, else its id, else the agent's own default.
  String get shown => label.isNotEmpty ? label : (model.isNotEmpty ? model : 'the agent’s own default');

  /// Every one a reply lists under `models`, leaving out one without a provider.
  static List<ProviderModel> allIn(contract.ProviderModelsAnswer said) => <ProviderModel>[
    for (final each in said.models)
      if (each.provider.isNotEmpty)
        ProviderModel(provider: each.provider, model: each.model, label: each.label, from: each.from),
  ];

  /// The one for [provider] in [models], or null: **never another provider's**.
  static ProviderModel? forProvider(List<ProviderModel> models, String provider) =>
      provider.isEmpty ? null : models.where((each) => each.provider == provider).firstOrNull;
}

/// What a task on one repository may consume, and which block each key came from.
///
/// **A repository's limits replace the project's key by key**, so the part worth saying is which
/// key a repository replaced. `"project"` covers both a value the project file wrote and Porelo's own
/// default, which nothing can tell apart — so it is never worded as somebody having set it.
class ResolvedLimits {
  /// Memory limit, or empty for none.
  final String memory;

  /// CPU limit, or empty for none.
  final String cpus;

  /// Process limit. Always set.
  final int pids;

  /// `repository` or `project`, for each key.
  final String memoryFrom;

  /// See [memoryFrom].
  final String cpusFrom;

  /// See [memoryFrom].
  final String pidsFrom;

  /// Constructor taking every field.
  const ResolvedLimits({
    this.memory = '',
    this.cpus = '',
    this.pids = 0,
    this.memoryFrom = '',
    this.cpusFrom = '',
    this.pidsFrom = '',
  });

  /// Reads one from a reply.
  factory ResolvedLimits.from(contract.ResolvedLimits said) => ResolvedLimits(
    memory: said.memory,
    cpus: said.cpus,
    pids: said.pids,
    memoryFrom: said.memoryFrom,
    cpusFrom: said.cpusFrom,
    pidsFrom: said.pidsFrom,
  );

  /// All three in one line, the ones the repository replaced marked as its own.
  String get words {
    String one(String what, String value, String from) =>
        '$what ${value.isEmpty ? 'no limit' : value}${from == 'repository' ? ' (its own)' : ''}';
    return <String>[
      one('memory', memory, memoryFrom),
      one('cpus', cpus, cpusFrom),
      one('processes', '$pids', pidsFrom),
    ].join(' · ');
  }

  /// Whether the repository replaced any of the project's keys.
  bool get anyOfItsOwn => memoryFrom == 'repository' || cpusFrom == 'repository' || pidsFrom == 'repository';
}
