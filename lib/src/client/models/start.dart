import 'credentials.dart';
import 'start_sources.dart';
import 'tasks.dart';
import 'wire.dart';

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
  factory StartCertify.from(Map<String, dynamic> map) {
    final certifiers = map['certifiers'];
    return StartCertify(
      start: map['start'] is String ? map['start'] as String : '',
      key: map['key'] is String ? map['key'] as String : '',
      principal: map['principal'] is String ? map['principal'] as String : '',
      keyId: map['key_id'] is String ? map['key_id'] as String : '',
      validBefore:
          DateTime.tryParse(map['valid_before'] is String ? map['valid_before'] as String : '') ?? DateTime.utc(1970),
      certifiers: certifiers is List ? certifiers.whereType<String>().toList(growable: false) : const <String>[],
    );
  }
}

/// One line of the start's detailed output.
final class StartLine extends StartEvent {
  /// Constructor retaining the line verbatim.
  const StartLine(this.line);

  /// What the daemon printed.
  final String line;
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

  /// Reads each field without assuming the peer sent its declared type.
  factory StartStep.from(Map<String, dynamic> map) => StartStep(
    step: wireString(map, 'step'),
    state: wireString(map, 'state'),
    text: wireString(map, 'text'),
    waitingOn: wireString(map, 'waitingOn'),
    cause: wireString(map, 'cause'),
    container: map['container'] is String && (map['container'] as String).isNotEmpty
        ? map['container'] as String
        : null,
    directory: wireString(map, 'directory'),
  );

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

  /// A terminal in the container, driven by hand.
  static const shell = Mode('SHELL');

  /// The agent's own session, attached, with a person working through it.
  static const agent = Mode('AGENT');

  /// Started with a prompt and left to run. Nobody is expected to be watching.
  static const unattended = Mode('UNATTENDED');

  /// The values this build knows.
  static const known = <Mode>[shell, agent, unattended];

  /// Whether this build knows what it means.
  bool get recognized => known.any((value) => value.name == name);

  /// Words for a person.
  String get label => switch (name) {
    'SHELL' => 'a shell, driven by hand',
    'AGENT' => 'an agent session, worked through',
    'UNATTENDED' => 'unattended, against a prompt',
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

  /// Whether it is the task's own pull request, the one its pushes opened.
  final bool ownPullRequest;

  /// The commit the gate push is at, where the machine says it, as a trial pinned to it is; null where it does not.
  final String? gatePushCommit;

  /// Constructor taking every part; exactly one is meant to be set.
  const RunPlace({this.gatePush, this.pullRequest, this.ownPullRequest = false, this.gatePushCommit});

  /// Reads one from a reply; null where not exactly one part can be read, since a place guessed is worse than none.
  static RunPlace? from(Map<String, dynamic> map) {
    final push = map['gatePush'];
    final gatePush = push is Map<String, dynamic> && push['name'] is String && (push['name'] as String).isNotEmpty
        ? (
            repository: push['repository'] is String && (push['repository'] as String).isNotEmpty
                ? push['repository'] as String
                : null,
            name: push['name'] as String,
          )
        : null;
    final pullRequest = map['pullRequest'] is String && (map['pullRequest'] as String).isNotEmpty
        ? map['pullRequest'] as String
        : null;
    final own = map['ownPullRequest'] == true;
    final set = [gatePush != null, pullRequest != null, own].where((each) => each).length;
    if (set != 1) return null;
    final commit = gatePush != null && push is Map<String, dynamic> && push['commit'] is String
        ? push['commit'] as String
        : '';
    return RunPlace(
      gatePush: gatePush,
      pullRequest: pullRequest,
      ownPullRequest: own,
      gatePushCommit: commit.isEmpty ? null : commit,
    );
  }

  /// The place in words, after "at": a pull request by its repository and number where its address ends in them, so
  /// two of the same number on different repositories are told apart.
  String get words {
    if (gatePush case final push?) {
      return 'the gate push ${push.repository == null ? push.name : '${push.repository}/${push.name}'}';
    }
    if (pullRequest case final address?) {
      final match = RegExp(r'^https://[^/]+/(.+)/pull/(\d+)/?$').firstMatch(address);
      return match == null ? 'pull request $address' : 'pull request ${match.group(1)}#${match.group(2)}';
    }
    return 'its own pull request';
  }

  /// As `Start` takes it.
  Map<String, dynamic> toWire() => <String, dynamic>{
    if (gatePush case final push?)
      'gatePush': <String, dynamic>{'repository': ?push.repository, 'name': push.name, 'commit': ?gatePushCommit},
    'pullRequest': ?pullRequest,
    if (ownPullRequest) 'ownPullRequest': true,
  };

  @override
  bool operator ==(Object other) =>
      other is RunPlace &&
      other.gatePush == gatePush &&
      other.pullRequest == pullRequest &&
      other.ownPullRequest == ownPullRequest &&
      other.gatePushCommit == gatePushCommit;

  @override
  int get hashCode => Object.hash(gatePush, pullRequest, ownPullRequest, gatePushCommit);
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
  final Map<String, Object?>? place;

  /// The tasks whose landed work it reads.
  final List<String> readLanded;
}

/// What a first start in a checkout on this computer is to do. Asking changes nothing.
class FirstStart {
  /// Nothing is configured and something was recognized: [file] would be written.
  static const askNew = 'ASK_NEW';

  /// The checkout holds a `project.yml` this machine has not approved.
  static const askUnknownFile = 'ASK_UNKNOWN_FILE';

  /// This machine approved what the checkout holds: nothing to ask.
  static const known = 'KNOWN';

  /// A repository of an organization's project: no question.
  static const notDefault = 'NOT_DEFAULT';

  /// One of the words above, or `NO_PLUGIN` or `NOTHING_RECOGNIZED`.
  final String outcome;

  /// Why a file there cannot be taken, what is wrong and what to write; empty where nothing stands against it, or
  /// from a Porelo that does not say.
  final String refusal;

  /// What the plugins say of this checkout, in any outcome: one that failed or was refused, or a lookup that did not
  /// answer. Changes nothing a yes writes.
  final List<String> notes;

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
    this.refusal = '',
    this.notes = const <String>[],
    this.found = const <Finding>[],
    this.hosts = const <String>[],
    this.marked = const <String>[],
    this.file = '',
    this.fileName = '',
    this.project = '',
    this.hash = '',
  });

  /// Whether it asks a person.
  bool get asks => outcome == askNew || outcome == askUnknownFile;

  /// Reads one from a reply.
  factory FirstStart.from(Map<String, dynamic> map) {
    List<String> words(Object? list) => list is List ? list.whereType<String>().toList() : const <String>[];
    final found = map['found'];
    return FirstStart(
      outcome: map['outcome'] as String? ?? '',
      refusal: map['refusal'] as String? ?? '',
      notes: words(map['notes']),
      found: found is List
          ? <Finding>[
              for (final each in found.whereType<Map<Object?, Object?>>()) Finding.from(each.cast<String, dynamic>()),
            ]
          : const <Finding>[],
      hosts: words(map['hosts']),
      marked: words(map['marked']),
      file: map['file'] as String? ?? '',
      fileName: map['fileName'] as String? ?? '',
      project: map['project'] as String? ?? '',
      hash: map['hash'] as String? ?? '',
    );
  }
}

/// Something wrong with one answer to the project questions.
class Problem {
  /// Which answer, named as the call named it.
  final String field;

  /// What is wrong with it.
  final String what;

  /// Whether it stops the project being created.
  ///
  /// **A non-fatal one is worth showing and not worth blocking on** — a base image that is not on
  /// the machine yet will simply be pulled, and refusing there would turn a note into a wall.
  final bool fatal;

  /// Constructor taking every field.
  const Problem({required this.field, required this.what, required this.fatal});

  /// Reads one from a reply.
  factory Problem.from(Map<String, dynamic> map) =>
      Problem(field: wireString(map, 'field'), what: wireString(map, 'what'), fatal: map['fatal'] == true);
}

/// What creating a project did, or would do.
class Created {
  /// `CREATED`, `PREVIEWED`, `ALREADY_EXISTS`, `INVALID` or `FAILED`.
  final String outcome;

  /// The file that was written, or would be.
  final String file;

  /// The file as it would be written, for review.
  ///
  /// **Filled even on a refusal**, because seeing what was rejected is most of understanding why.
  final String content;

  /// What is wrong with the answers.
  final List<Problem> problems;

  /// Why, in words, for an outcome that needs one.
  final String detail;

  /// Constructor taking every field.
  const Created({
    required this.outcome,
    required this.file,
    required this.content,
    required this.problems,
    required this.detail,
  });

  /// Reads one from a reply.
  factory Created.from(Map<String, dynamic> map) => Created(
    outcome: wireString(map, 'outcome'),
    file: wireString(map, 'file'),
    content: wireString(map, 'content'),
    problems: wireList(map, 'problems').map(Problem.from).toList(),
    detail: wireString(map, 'detail'),
  );

  /// Whether a project file now exists.
  bool get written => outcome == 'CREATED';

  /// Whether this is a review of what would be written.
  bool get previewed => outcome == 'PREVIEWED';

  /// Whether anything stops it being created.
  bool get blocked => problems.any((problem) => problem.fatal);

  /// What is wrong and does not block, which is worth showing beside what does.
  List<Problem> get warnings => problems.where((problem) => !problem.fatal).toList();

  /// What is wrong and blocks.
  List<Problem> get refusals => problems.where((problem) => problem.fatal).toList();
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

  /// The chosen repository's upstream refused what this machine offered: no key it accepts, or a
  /// token it does not. Read only where no mirror holds the repository yet; `detail` names what was
  /// offered and ends with the command that fixes it.
  static const upstreamKeyRefused = StartOutcome('UPSTREAM_KEY_REFUSED');

  /// The upstream's host answered and has no such repository, or none the credential may read.
  static const upstreamNotFound = StartOutcome('UPSTREAM_NOT_FOUND');

  /// Nothing answered from the upstream's host within ten seconds.
  static const upstreamUnreachable = StartOutcome('UPSTREAM_UNREACHABLE');

  /// The upstream could not be read for another cause; `detail` carries git's own last line.
  static const upstreamUnreadable = StartOutcome('UPSTREAM_UNREADABLE');

  /// A repository of the start cannot take part; `sources` says which and why.
  static const sourcesRefused = StartOutcome('SOURCES_REFUSED');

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

  /// Those of [wire] that name a service and an instance in plain words; one with a word that is no plain text is
  /// dropped, never shown raw.
  static List<ProjectService> allIn(Object? wire) => <ProjectService>[
    if (wire is List<dynamic>)
      for (final each in wire) ?_of(each),
  ];

  static ProjectService? _of(Object? each) {
    if (each is! Map<String, dynamic>) return null;
    final instance = each['instance'];
    if (instance is! Map<String, dynamic>) return null;
    final words = <Object?>[each['service'], instance['adapter'], instance['address'], instance['path'] ?? ''];
    if (words.any((word) => word is! String || word != MissingCredential.plainWord(word))) return null;
    final at = CredentialInstance.from(instance);
    final service = each['service'] as String;
    return service.isEmpty || at.adapter.isEmpty || at.address.isEmpty
        ? null
        : ProjectService(service: service, instance: at);
  }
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
  /// named none, or one with a word that is no plain text (see [CredentialNeed.fromWire]).
  final CredentialNeed? need;

  /// What to run on the machine to make it, as arguments, reading nothing on standard input; empty where the
  /// machine named none, or one this window would not run (see [plainWords]).
  final List<String> storeCommand;

  /// What it takes once [storeCommand] ran: `ask-again` (whether work can start is answered anew) or `restart`
  /// (a task follows its builds only from its next start), or one this build does not know, shown as it comes.
  final String afterStore;

  /// Reads one from a reply.
  factory MissingCredential.from(Map<String, dynamic> map) => MissingCredential(
    purpose: wireString(map, 'for'),
    need: CredentialNeed.fromWire(map['need']),
    storeCommand: plainWords(map['storeCommand']),
    afterStore: wireString(map, 'afterStore'),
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

  /// **The key that was actually looked for**, not the one that ought to apply.
  ///
  /// A vault written before the provider-keyed change answers under the agent's own name, so the
  /// name to show is the one the daemon looked up. Naming the other would tell somebody a key is
  /// missing from a vault that has it.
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
  /// `NAME_REFUSED` or `NO_FOLDER_HERE`, or one this build does not know; empty otherwise.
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
        );

  /// Reads one from a reply.
  factory Readiness.from(Map<String, dynamic> map) => Readiness(
    ready: map['ready'] == true,
    outcome: StartOutcome(wireString(map, 'outcome')),
    agent: wireString(map, 'agent'),
    provider: wireString(map, 'provider'),
    credential: wireString(map, 'credential'),
    detail: wireString(map, 'detail'),
    storeCommand: wireStrings(map, 'storeCommand'),
    importCommand: wireStrings(map, 'importCommand'),
    loginCommand: wireStrings(map, 'loginCommand'),
    agentSource: wireString(map, 'agentSource'),
    agentFoundIn: wireString(map, 'agentFoundIn'),
    signedIn: wireStrings(map, 'signedIn'),
    host: wireString(map, 'host'),
    hostKeys: map['hostKeys'] is List
        ? (map['hostKeys'] as List).whereType<Map<String, dynamic>>().map(HostKey.from).toList()
        : const <HostKey>[],
    settingsToAllow: map['settingsToAllow'] is List
        ? (map['settingsToAllow'] as List).whereType<Map<String, dynamic>>().map(SettingToAllow.from).toList()
        : const <SettingToAllow>[],
    settingsHash: wireString(map, 'settingsHash'),
    file: wireString(map, 'file'),
    commit: wireString(map, 'commit'),
    missing: wireList(map, 'missing').map(MissingCredential.from).toList(),
    sources: SourceCheck.allOf(map['sources']),
    checkoutReason: wireString(map, 'checkoutReason'),
  );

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
    'UPSTREAM_UNREACHABLE' => 'Nothing answered from the repository’s server within ten seconds.',
    'UPSTREAM_UNREADABLE' => 'The repository could not be read.',
    'SEVERAL_AGENTS' => 'More than one agent is installed. Choose which to run.',
    'UNKNOWN_PROVIDER' => '$provider is not a provider this machine knows.',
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
    // Added after this build shipped: the daemon's own words rather than silence.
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
  factory SettingToAllow.from(Map<String, dynamic> map) => SettingToAllow(
    key: wireString(map, 'key'),
    value: wireString(map, 'value'),
    was: wireString(map, 'was'),
    removed: map['removed'] == true,
  );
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
  factory SettingsAllowed.from(Map<String, dynamic> map) =>
      SettingsAllowed(outcome: wireString(map, 'outcome'), detail: wireString(map, 'detail'));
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
  static List<ProviderModel> allIn(Map<String, dynamic> reply) => <ProviderModel>[
    for (final each in wireList(reply, 'models'))
      if (wireString(each, 'provider').isNotEmpty)
        ProviderModel(
          provider: wireString(each, 'provider'),
          model: wireString(each, 'model'),
          label: wireString(each, 'label'),
          from: wireString(each, 'from'),
        ),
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
  factory ResolvedLimits.from(Map<String, dynamic> map) => ResolvedLimits(
    memory: wireString(map, 'memory'),
    cpus: wireString(map, 'cpus'),
    pids: wireInt(map, 'pids'),
    memoryFrom: wireString(map, 'memoryFrom'),
    cpusFrom: wireString(map, 'cpusFrom'),
    pidsFrom: wireString(map, 'pidsFrom'),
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

/// The issue a task works on, as its tracker names it (`owner/repo#123`), and its phase in the project's own
/// workflow, both as its order gives them.
typedef TrackedWork = ({String issue, String phase});
