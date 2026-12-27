import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;

import 'start.dart';
import 'subtrees.dart';
import 'tasks.dart';
import 'wire.dart';

/// The project every machine has, which Porelo keeps itself and nobody configures: work on a
/// repository without writing a project first goes there.
const String defaultProject = 'default';

/// A repository worked on in [defaultProject]: added by its address, and worked on with Porelo's own
/// fixed settings until a project names it.
class DefaultRepository {
  /// What its tasks name it by.
  final String name;

  /// Where approved work goes: for a [source] of `CHECKOUT` the checkout's path, else the address.
  final String upstream;

  /// Where its history comes from and its approved work goes: `CHECKOUT` or `REMOTE`; null from a
  /// machine older than one source per repository, which is not the same as either.
  final String? source;

  /// The checkout's `origin` where it was added from one, shown only and never reached; else the
  /// address. Null from an older machine.
  final String? remote;

  /// Where it is checked out on the machine, where it was added from one, or empty.
  final String checkout;

  /// Constructor taking every field.
  const DefaultRepository({
    required this.name,
    required this.upstream,
    required this.checkout,
    this.source,
    this.remote,
  });

  /// Where its work comes from and goes, in one line; the address alone from an older machine.
  String get comesFromAndGoes => switch (source) {
    'CHECKOUT' =>
      'From the checkout $upstream, and back into it as porelo/<task>; '
          '${(remote ?? '').isEmpty ? 'it has no remote' : 'its remote $remote is yours to pull and push'}',
    'REMOTE' => 'From ${(remote ?? '').isEmpty ? upstream : remote}, and back there',
    _ => upstream,
  };

  /// Reads one from a reply.
  factory DefaultRepository.from(contract.DefaultRepository said) => DefaultRepository(
    name: said.name,
    upstream: said.upstream,
    checkout: said.checkout,
    source: said.source,
    remote: said.remote,
  );
}

/// A machine's deploy key for one repository of a project: **only the public half**; the secret half
/// stays in the machine's vault.
class MachineDeployKey {
  /// Its credential id in the machine's vault.
  final String credential;

  /// The repository it is for.
  final String repository;

  /// The upstream it is declared for.
  final String upstream;

  /// `ssh-ed25519 AAAA… porelo@<host>`: what the forge is given.
  final String publicKey;

  /// `SHA256:…`.
  final String fingerprint;

  /// What the forge should call it: `porelo <machine> <project>/<repository>`.
  final String title;

  /// Whether the forge is to give it write access: false for the project's own repository, which a
  /// machine reads and never writes; true for a work repository.
  final bool writeAccess;

  /// Whether it was made just now, rather than the one the machine had.
  final bool made;

  /// Constructor taking every field.
  const MachineDeployKey({
    required this.credential,
    required this.repository,
    required this.upstream,
    required this.publicKey,
    required this.fingerprint,
    required this.title,
    required this.writeAccess,
    required this.made,
  });

  /// Reads one from a reply.
  factory MachineDeployKey.from(contract.MachineDeployKey said) => MachineDeployKey(
    credential: said.credential,
    repository: said.repository,
    upstream: said.upstream,
    publicKey: said.publicKey,
    fingerprint: said.fingerprint,
    title: said.title,
    writeAccess: said.writeAccess,
    made: said.made,
  );
}

/// A machine's message key: what a project's `machine-signers` names it by.
class MachineKey {
  /// `porelo@<host>`.
  final String principal;

  /// `ssh-ed25519 AAAA…`.
  final String key;

  /// The `machine-signers` line: principal and key.
  final String line;

  /// `SHA256:…`.
  final String fingerprint;

  /// Constructor taking every field.
  const MachineKey({required this.principal, required this.key, required this.line, required this.fingerprint});

  /// Reads one from a reply.
  factory MachineKey.from(contract.MachineKey said) =>
      MachineKey(principal: said.principal, key: said.key, line: said.line, fingerprint: said.fingerprint);
}

/// The keys a project file may hold in each section, as one machine's Porelo knows them.
class ProjectFileSchema {
  /// Section to its keys: `""` is the top level; `mail.peers.<peer>` and `repositories.<repository>`
  /// stand for each named one.
  final Map<String, List<String>> sections;

  /// What Porelo does not check: the project's own names, and each transport's settings.
  final List<String> open;

  /// Every key described: what it means, its type, its values and default, and whether it is
  /// required. Empty from a Porelo that does not describe them.
  final List<ProjectFileKey> keys;

  /// Constructor taking every field.
  const ProjectFileSchema({required this.sections, required this.open, this.keys = const <ProjectFileKey>[]});

  /// Reads one from a reply.
  factory ProjectFileSchema.from(contract.ProjectFileSchemaAnswer said) =>
      ProjectFileSchema(keys: said.keys.map(ProjectFileKey.from).toList(), sections: said.sections, open: said.open);
}

/// One key a project file may hold, as the machine's Porelo describes it.
class ProjectFileKey {
  /// Where it sits: `""` for the top level, `mail.peers.<peer>` for each named one.
  final String section;

  /// The key's own name within [section].
  final String name;

  /// What it means, in one sentence: Porelo's words, never written a second time here.
  final String describe;

  /// `string`, `boolean`, `integer`, `list` or `map`.
  final String type;

  /// The values it takes where they are a fixed set; empty otherwise.
  final List<String> values;

  /// What it is when the file does not say, spelt as the file would; empty for nothing.
  final String defaultValue;

  /// Whether a project file without it is refused.
  final bool required;

  /// Constructor taking every field.
  const ProjectFileKey({
    required this.section,
    required this.name,
    required this.describe,
    required this.type,
    required this.values,
    required this.defaultValue,
    required this.required,
  });

  /// Reads one from a reply.
  factory ProjectFileKey.from(contract.ProjectFileKey said) => ProjectFileKey(
    section: said.section,
    name: said.name,
    describe: said.describe,
    type: said.type,
    values: said.values,
    defaultValue: said.default_,
    required: said.required,
  );
}

/// What one machine says of a draft `project.yml`, before a person commits it.
class ProjectFileCheck {
  /// What Porelo refuses anywhere: **blocks the commit**.
  final List<String> refused;

  /// What this machine's follow would refuse: an egress set it does not have.
  final List<String> refusedHere;

  /// What only this machine lacks, or a key a later Porelo may know: warns, never blocks.
  final List<String> warnings;

  /// Constructor taking every list.
  const ProjectFileCheck({required this.refused, required this.refusedHere, required this.warnings});

  /// Reads one from a reply.
  factory ProjectFileCheck.from(contract.CheckProjectFileAnswer said) =>
      ProjectFileCheck(refused: said.refused, refusedHere: said.refusedHere, warnings: said.warnings);
}

/// One project on the machine.
///
/// Assembled by the daemon from the gate mirrors, the tasks that exist and the project files task
/// starts have recorded — not stored, and not registered. A project appears the first time
/// somebody runs a task with it.
class Project {
  /// Project name, as its file declares it.
  final String name;

  /// Whether the machine carries it for this person, who has not taken it here yet: it has no [file] until
  /// `TakeProject`. False from a daemon that does not say.
  final bool carried;

  /// offline, guarded or online. Empty when no task has recorded one.
  final String securityClass;

  /// Absolute path of its `project.yml` **on the daemon's machine**.
  ///
  /// **Not what a method takes**: every method that acts on a project takes its
  /// [name]. This says where the verified file is, and never offer a file picker for it — over a
  /// forwarded socket there is no filesystem on that machine to pick from.
  ///
  /// **Empty is a project without one**: what needs the file is not offered, which is what [canBeActedOn]
  /// says, and work starts in it only where [canStartWork] says so.
  final String file;

  /// The gate's mirror for it. Empty when it has never used the gate.
  final String mirror;

  /// How many pushes are waiting for review in that mirror. The same number `Pending` returns.
  final int pending;

  /// How many of its tasks exist right now, running or stopped.
  final int tasks;

  /// How many of those are up.
  ///
  /// Given rather than inferred, and a project with none is the ordinary case — between tasks, or
  /// after one was stopped and can still be resumed, which keeps its workspace. **`Projects`
  /// lists every project, not only the busy ones**; filtering to a busy view is this end's job
  /// and must never be assumed of the other.
  final int running;

  /// Whether a task can start here without building an image first.
  ///
  /// One call on the daemon's side for the whole list, not one per project — `Projects` is asked
  /// again after every task start and every approval, so a subprocess per project would have made
  /// ordinary use of this interface expensive for reasons nothing on screen could explain.
  final bool prepared;

  /// What [prepared] cannot say: `ABSENT`, `READY`, `STALE` or `UNKNOWN`.
  ///
  /// **`STALE` is the state this field exists for.** An image is there and was built before the
  /// project file changed under it, so work would start in something the file no longer describes
  /// and nothing would mention it. A bool could only ever say whether something was there.
  ///
  /// **`UNKNOWN` is not stale.** It is an image that does not record what it was built from —
  /// built by an older Porelo, or belonging to a project whose file has moved. Nothing knows either
  /// way, and drawing it as stale sends somebody rebuilding for no reason, which is how a word
  /// stops being read.
  ///
  /// Only the base image and the image snippet decide it. Egress, limits and the upstream change
  /// what a task may *do* rather than what it is built *from*.
  ///
  /// Empty from a daemon older than the field, which is an absence to render rather than a fourth
  /// meaning to invent.
  final String preparedState;

  /// Whether work started here would run in something the project file no longer describes.
  bool get environmentIsStale => preparedState == 'STALE';

  /// What to say about the environment, or empty when there is nothing worth saying.
  ///
  /// **Nothing for `READY`, and nothing for a daemon that did not say.** A row that commented on
  /// every project would bury the one that matters.
  String get environmentWords => switch (preparedState) {
    'ABSENT' => 'no environment yet — the first task here builds one, which takes minutes',
    'STALE' =>
      'built before the project file changed: work would run in something the file '
          'no longer describes',
    'UNKNOWN' =>
      'nothing records what this image was built from, so whether it matches the '
          'project file cannot be said',
    _ => '',
  };

  /// How many commits its mirror is behind the upstream.
  ///
  /// **Meaningless unless [behindReason] is `MEASURED`.** Zero means "up to date" only then; the
  /// other reasons all report zero and mean something else entirely.
  final int behind;

  /// When [behind] was measured, RFC 3339. Empty when it never was.
  ///
  /// **Not optional to show.** A number with no age has to be drawn as though it were current,
  /// and the only thing worse than a stale answer is a stale answer that looks fresh. It is
  /// measured on the daemon's own timer, never on the listing path.
  final String behindMeasured;

  /// Why [behind] says what it says: `MEASURED`, `NEVER_CHECKED`, `NO_UPSTREAM`, `OFFLINE` or
  /// `FAILED`.
  ///
  /// A string rather than an enum, by the rule that already covers [Outcome]: a value added later
  /// must render rather than throw. **There is no `VAULT_LOCKED`** — the gate fetches with the
  /// machine's own git credentials and the vault is not in that path at all.
  final String behindReason;

  /// Prose for a person, only when [behindReason] is `FAILED`. Never parsed.
  final String behindDetail;

  /// The repositories work can start in, by name: the project's own first, in the order to offer
  /// them. **Empty is not one repository**: it means the daemon could not read the
  /// project file — or is older than repositories per project and says nothing — and a start then names none.
  final List<String> repositories;

  /// What the daemon says about each of [repositories], in the same order. A Porelo that answered
  /// names only fills in nothing but the name.
  final List<Repository> repositoryStates;

  /// What its `project.yml` names under `credentials:`: a vault entry's name to the destination
  /// or provider it is for. Every task of the project holds these, and a start cannot point one
  /// elsewhere.
  final Map<String, String> credentials;

  /// The latest task start or message event here, ISO-8601; empty when none, null when not reported.
  final String? lastUsed;

  /// Whether the machine said which credentials it names at all. False from one older than that,
  /// where an empty [credentials] means *not said*, not *none*.
  final bool credentialsAnswered;

  /// The host's word on it, as the machine, a host of it, reads the host's publication afresh on every call:
  /// `pending`, `carried`, `waiting-for-token`, `held`, `refused`, `cannot-say` where the publication cannot be read,
  /// or a word of a later Porelo. Null off a host, and from a Porelo that does not say.
  final String? hostState;

  /// Why it stands so, as the host explains it, shown as it comes; null where it gives no reason.
  final String? hostWhy;

  /// The repositories work starts in. A project that names others under `repositories:` is never
  /// worked in itself: its own repository holds its file, its planning and its issues, and a start
  /// there is refused. A project of one repository is that repository.
  List<String> get workRepositories {
    if (repositories.length < 2) return repositories;
    final own = ownRepository;
    return <String>[
      for (final each in repositories)
        if (each != own) each,
    ];
  }

  /// The project's own repository, or null where it has none: default never has one, and a machine
  /// that sent states marks it. Only names with no states at all leave the first to stand for it.
  String? get ownRepository {
    if (name == defaultProject) return null;
    if (repositoryStates.isEmpty) return repositories.firstOrNull;
    return repositoryStates.where((each) => each.own).firstOrNull?.name;
  }

  /// The repository [task] works in, as a start takes it: the project's own where the task says
  /// nothing, which is what saying nothing means — and so null where the machine names none. Default
  /// has no own one, so a task there saying nothing stays in its first.
  String? repositoryOf(Task task) => task.repository.isNotEmpty
      ? task.repository
      : ownRepository ?? (name == defaultProject ? repositories.firstOrNull : null);

  /// Whether a push waiting in [repository], empty where the machine named none, is in the repository [task] works in:
  /// one without a name stands for the project's own alone.
  bool waitsWhere(String repository, Task task) =>
      repositoryOf(task) == (repository.isEmpty ? ownRepository : repository);

  /// Constructor taking every field.
  const Project({
    required this.name,
    required this.securityClass,
    required this.file,
    required this.mirror,
    required this.pending,
    required this.tasks,
    required this.running,
    this.prepared = false,
    this.preparedState = '',
    this.behind = 0,
    this.behindMeasured = '',
    this.behindReason = '',
    this.behindDetail = '',
    this.repositories = const <String>[],
    this.repositoryStates = const <Repository>[],
    this.credentials = const <String, String>{},
    this.credentialsAnswered = false,
    this.services = const <ProjectService>[],
    this.lastUsed,
    this.carried = false,
    this.hostState,
    this.hostWhy,
  });

  /// A project of which nothing but its [name] is known.
  const Project.named(String name)
    : this(name: name, securityClass: '', file: '', mirror: '', pending: 0, tasks: 0, running: 0);

  /// The services the project file names, each with its instance, as the machine answered them; empty where it
  /// named none, and from a Porelo older than the member.
  final List<ProjectService> services;

  /// Reads one from a reply.
  factory Project.from(contract.Project said) => Project(
    name: said.name,
    securityClass: said.securityClass,
    file: said.file,
    carried: said.carried,
    mirror: said.mirror,
    pending: said.pending,
    tasks: said.tasks,
    running: said.running,
    prepared: said.prepared,
    preparedState: said.preparedState,
    behind: said.behind,
    behindMeasured: said.behindMeasured,
    behindReason: said.behindReason,
    behindDetail: said.behindDetail,
    repositories: <String>[for (final each in Repository.allIn(said)) each.name],
    repositoryStates: Repository.allIn(said),
    credentials: said.credentials,
    credentialsAnswered: true,
    lastUsed: said.lastUsed,
    hostState: Repository._said(said.hostState),
    hostWhy: Repository._said(said.hostWhy),
  );

  /// Whether this project is behind its upstream by an amount somebody can act on.
  ///
  /// False for every reason but `MEASURED`, because [behind] is zero in all of them and zero
  /// would otherwise read as *up to date*.
  bool get hasFallenBehind => behindReason == 'MEASURED' && behind > 0;

  /// What to say about how far behind it is, in one line.
  ///
  /// The age is part of the sentence rather than a detail underneath it: the number is only as
  /// good as when it was taken, and a reader who cannot see that has to assume it is current.
  String get behindWords => wireBehindWords(behindReason, behind, behindMeasured, behindDetail);

  /// Whether what needs its file can be done to it: its gate, its backups, what it may reach.
  ///
  /// Every method that acts on a project takes its **name**, and one with no file is refused there: a state to render,
  /// never an error. Whether work can start in it is [canStartWork].
  bool get canBeActedOn => file.isNotEmpty;

  /// Whether work can start in it as it stands: with its file here, or without one where the machine lists
  /// repositories for it. One the machine only carries is taken first, and one with neither is known only from what
  /// was left behind.
  bool get canStartWork => canBeActedOn || (!carried && repositories.isNotEmpty);
}

/// What a machine still keeps that nothing on it owns, or what it removed of it.
class Leftovers {
  /// Whether this says what was removed, not what would go.
  final bool applied;

  /// What goes, or went.
  final List<Leftover> removes;

  /// What stays, each with why.
  final List<Leftover> keeps;

  /// What could not be looked at, and why.
  final List<String> unchecked;

  /// Constructor taking every field.
  const Leftovers({
    required this.applied,
    this.removes = const <Leftover>[],
    this.keeps = const <Leftover>[],
    this.unchecked = const <String>[],
  });

  /// Reads one from a reply.
  factory Leftovers.from(contract.PruneAnswer said) => Leftovers(
    applied: said.applied,
    removes: said.removes.map(Leftover.from).toList(),
    keeps: said.keeps.map(Leftover.from).toList(),
    unchecked: said.unchecked,
  );
}

/// One thing nothing on a machine owns any more.
class Leftover {
  /// `PROJECT`, `TASK`, `IMAGE`, `BUILD`, `RECORD`, `VAULT` or `SOCKET`; a kind added later is shown as it came.
  final String kind;

  /// A project, a container, an image, a path or a vault entry.
  final String name;

  /// What it holds that nobody has looked at, or why it was not removed; empty for what goes.
  final String holds;

  /// Constructor taking every field.
  const Leftover({required this.kind, required this.name, this.holds = ''});

  /// Reads one from a reply.
  factory Leftover.from(contract.PrunedThing said) => Leftover(kind: said.kind, name: said.name, holds: said.holds);

  /// Its kind, for a person.
  String get label => switch (kind) {
    'PROJECT' => 'Project',
    'TASK' => 'Task',
    'IMAGE' => 'Image',
    'BUILD' => 'Build folder',
    'RECORD' => 'Record',
    'VAULT' => 'Vault entry',
    'SOCKET' => 'Socket',
    _ => kind.toLowerCase().replaceAll('_', ' '),
  };

  /// Whether [other] names the same thing.
  bool same(Leftover other) => kind == other.kind && name == other.name;
}

/// One thing a project deletion removes.
class Removal {
  /// `MIRROR`, `IMAGE`, `BUILD`, `REGISTRY`, `UPSTREAM_RECORD` or `TASK` — a string rather than a
  /// type, by the rule that covers every other value here: a kind added later must render.
  final String kind;

  /// The thing itself — a path, an image name, a container name — as a person would recognize it.
  final String what;

  /// Constructor taking both.
  const Removal({required this.kind, required this.what});

  /// Reads one from a reply.
  factory Removal.from(contract.Removal said) => Removal(kind: said.kind, what: said.what);

  /// Words for a person, unrecognized kinds included.
  String get label => switch (kind) {
    'MIRROR' => 'the mirror',
    'IMAGE' => 'the image',
    'BUILD' => 'the build directory',
    'REGISTRY' => 'its entry in the registry',
    'UPSTREAM_RECORD' => 'the recorded upstream distance',
    'TASK' => 'a task, with its container, state and logs',
    _ => kind.toLowerCase().replaceAll('_', ' '),
  };
}

/// What removing what Porelo built for a project did, or would do.
class DeleteOutcome {
  /// Constructor taking the name as the contract spells it.
  const DeleteOutcome(this.name);

  /// The value as it came.
  final String name;

  /// Everything Porelo built for it is gone.
  static const deleted = DeleteOutcome('DELETED');

  /// What would go, having removed nothing.
  static const previewed = DeleteOutcome('PREVIEWED');

  /// Refused: work reached the gate and nobody reviewed it.
  static const holdsWork = DeleteOutcome('HOLDS_WORK');

  /// Refused: tasks are still up.
  static const tasksRunning = DeleteOutcome('TASKS_RUNNING');

  /// Nothing there knows that project.
  static const noSuchProject = DeleteOutcome('NO_SUCH_PROJECT');

  /// Something could not be removed. [Deletion.detail] says what.
  static const failed = DeleteOutcome('FAILED');

  /// The values this build knows.
  static const known = <DeleteOutcome>[deleted, previewed, holdsWork, tasksRunning, noSuchProject, failed];

  /// Whether this build knows what it means.
  bool get recognized => known.any((value) => value.name == name);

  /// Whether it refused rather than deciding, and can be asked again with `force`.
  ///
  /// **Only these two.** `FAILED` is not one — something went wrong rather than being declined,
  /// and offering to force past it would be offering to repeat it.
  bool get canBeForced => name == 'HOLDS_WORK' || name == 'TASKS_RUNNING';

  /// Words for a person, unrecognized values included.
  String get label {
    final words = name.toLowerCase().split('_').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return name;
    words[0] = words.first[0].toUpperCase() + words.first.substring(1);
    return words.join(' ');
  }

  @override
  bool operator ==(Object other) => other is DeleteOutcome && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// What a deletion removed, or would remove — and what it left alone.
///
/// **`keeps` is the field that makes this safe to offer.** The project file is the operator's, in
/// their own directory, and so are their checkout and their real upstream: none is touched, and
/// naming them means a confirmation can say so without this end having to know which things are
/// Porelo's. Afterwards a task run in that directory builds all of it again.
class Deletion {
  /// What happened, or would have.
  final DeleteOutcome outcome;

  /// What goes, or went. Filled for a refusal too, so the cost can be shown beside the reason.
  final List<Removal> removes;

  /// What is deliberately not touched, named.
  final List<String> keeps;

  /// Refs nobody reviewed. Non-empty with `HOLDS_WORK`, and under `force` — it is what force
  /// destroys.
  final List<String> unreviewed;

  /// Tasks that are up. Non-empty with `TASKS_RUNNING`, and under `force`.
  final List<String> running;

  /// Why it was refused, or what went wrong. Empty otherwise.
  final String detail;

  /// Constructor taking every field.
  const Deletion({
    required this.outcome,
    required this.removes,
    required this.keeps,
    required this.unreviewed,
    required this.running,
    required this.detail,
    this.keys = const <MachineDeployKey>[],
    this.signer,
  });

  /// This machine's deploy keys for the project, forgotten with it: each is removed at the forge.
  final List<MachineDeployKey> keys;

  /// This machine's message key, whose line the project's `machine-signers` should lose; null from a
  /// machine that does not say.
  final MachineKey? signer;

  /// Reads one from a reply.
  factory Deletion.from(contract.RemoveProjectAnswer said) => Deletion(
    outcome: DeleteOutcome(said.outcome),
    removes: said.removes.map(Removal.from).toList(),
    keeps: said.keeps,
    unreviewed: said.unreviewed,
    running: said.running,
    detail: said.detail,
    keys: said.keys.map(MachineDeployKey.from).toList(),
    signer: MachineKey.from(said.signer),
  );

  /// How many tasks would go with it, which is the number people react to.
  int get tasks => removes.where((each) => each.kind == 'TASK').length;
}

/// One repository a project names, and how far it has got.
class Repository {
  /// Its name, which `Start`, the gate methods, `Backups`, `RestoreBackup` and `SyncUpstream` take.
  final String name;

  /// Whether it is the project's own: its file, its planning, its issues.
  final bool own;

  /// Where it is followed from, or empty.
  final String upstream;

  /// Path to its bare mirror.
  final String mirror;

  /// How many pushes wait at its gate.
  final int pending;

  /// How many commits its mirror is behind its upstream. **Meaningless unless [behindReason] is
  /// `MEASURED`**, exactly as on the project.
  final int behind;

  /// When [behind] was measured, RFC 3339. Empty when it never was.
  final String behindMeasured;

  /// Why [behind] says what it says, in the project's words for it.
  final String behindReason;

  /// Prose for a person, only when [behindReason] is `FAILED`. Never parsed.
  final String behindDetail;

  /// What a task on it may consume, or null from a Porelo that does not say.
  final ResolvedLimits? limits;

  /// The agent its `project.yml` names for it, `""` where it names none, and **null from a Porelo that
  /// does not say** — which is not "none named".
  final String? agent;

  /// The nickname its `project.yml` gives that agent, or empty.
  final String nickname;

  /// The name the machine composes for its agent (`Agent Pi`, or `Agent porelo-pi` without a
  /// nickname), shown verbatim; empty where it does not say.
  final String goesBy;

  /// Whether this machine, a host of the project, carries it; null on a machine that is no host of the project, and
  /// from a Porelo that does not say. A start in one it does not carry is refused.
  final bool? carriedHere;

  /// The project's tasks on it, running or stopped; null from a Porelo that does not say, which is not none.
  final int? tasks;

  /// How many of [tasks] are up; null from a Porelo that does not say, which is not none.
  final int? running;

  /// Commits the host forge's copy has that its central forge lacks, as the host last answered; null where no answer
  /// gave a number, **which is not 0**. Never rendered without [aheadMeasured].
  final int? ahead;

  /// When [ahead] was answered, RFC 3339; null with it.
  final String? aheadMeasured;

  /// How the host forge's copy stands against central, as the host last said: `up-to-date`, `ahead`, `moved-on`,
  /// `cannot-say`, `no-central`, or a word of a later Porelo, shown as it comes. Null off a host, before the host's
  /// first answer, and from a Porelo that does not say: **never up to date**.
  final String? central;

  /// Why [central] is `cannot-say`, one line, shown as it comes; null otherwise.
  final String? centralWhy;

  /// The host's word on it: the project's own while the project waits or cannot be read, else this repository's
  /// progress, `taken`, `waiting`, `not-carried`, `held` or `no-central`. Null off a host, and from a Porelo that does
  /// not say.
  final String? hostState;

  /// Why it stands so, as the host explains it, shown as it comes; null where it gives no reason.
  final String? hostWhy;

  /// Whether it is a checkout Porelo made for the project on this machine, which no project file names and no other
  /// machine offers; null where the machine does not say so.
  final bool? keptHere;

  /// The repositories the checkout holds as directories; null where the machine names none or sent a list this cannot
  /// read, **which is not a checkout without any**.
  final List<Subtree>? subtrees;

  /// Whether it is behind its upstream by an amount somebody can act on.
  bool get hasFallenBehind => behindReason == 'MEASURED' && behind > 0;

  /// How far behind it is, in the same words as a project's.
  String get behindWords => wireBehindWords(behindReason, behind, behindMeasured, behindDetail);

  /// Constructor taking every field.
  const Repository({
    required this.name,
    this.own = false,
    this.upstream = '',
    this.mirror = '',
    this.pending = 0,
    this.behind = 0,
    this.behindMeasured = '',
    this.behindReason = '',
    this.behindDetail = '',
    this.limits,
    this.agent,
    this.nickname = '',
    this.goesBy = '',
    this.carriedHere,
    this.tasks,
    this.running,
    this.ahead,
    this.aheadMeasured,
    this.central,
    this.centralWhy,
    this.hostState,
    this.hostWhy,
    this.keptHere,
    this.subtrees,
  });

  /// Reads one from a reply.
  factory Repository.from(contract.Repository said) => Repository(
    name: said.name,
    own: said.own,
    upstream: said.upstream,
    mirror: said.mirror,
    pending: said.pending,
    behind: said.behind,
    behindMeasured: said.behindMeasured,
    behindReason: said.behindReason,
    behindDetail: said.behindDetail,
    limits: ResolvedLimits.from(said.limits),
    agent: said.agent,
    nickname: said.nickname,
    goesBy: said.goesBy,
    carriedHere: said.carriedHere,
    tasks: _count(said.tasks),
    running: _count(said.running),
    ahead: _count(said.ahead),
    aheadMeasured: _said(said.aheadMeasured),
    central: _said(said.central),
    centralWhy: _said(said.centralWhy),
    hostState: _said(said.hostState),
    hostWhy: _said(said.hostWhy),
    keptHere: said.keptHere,
    subtrees: readOrNull(said.subtrees, (all) => List.unmodifiable(all.map(Subtree.from))),
  );

  /// A count that may be absent: null where it is, or is no whole number of none or more, never 0.
  static int? _count(int? value) => value == null || value < 0 ? null : value;

  /// A word that may be absent: null where it is, or is blank.
  static String? _said(String? value) => value == null || value.trim().isEmpty ? null : value;

  /// A project's repositories, **the project's own first**, from either shape Porelo has answered:
  /// names alone, as it first did, where the first name is the project's own, or an object each, as
  /// it does since, where `own` says so. One without a name is left out — nothing could be started
  /// in it or asked about it.
  static List<Repository> allIn(contract.Project project) {
    final all = project.repositories.map(Repository.from).where((each) => each.name.isNotEmpty).toList();
    return <Repository>[...all.where((each) => each.own), ...all.where((each) => !each.own)];
  }
}

/// A service a credential is for that is not a model provider: where it is, and where its key goes.
class Destination {
  /// Its name, which a credential is given for.
  final String name;

  /// What to call it.
  final String label;

  /// Where requests go, https.
  final String upstream;

  /// The header the key goes in, and the text before it.
  final String authHeader;

  /// The text before the key in [authHeader], such as `Bearer `.
  final String authPrefix;

  /// The URL parameter the key goes in instead, or empty for the header.
  final String authQuery;

  /// The file that declares it, on the machine.
  final String file;

  /// Whether a package installed it: it cannot be changed or removed here, only put in the place of.
  final bool packaged;

  /// Whether it is the one in force for its name.
  final bool inForce;

  /// Constructor taking every field.
  const Destination({
    required this.name,
    required this.label,
    required this.upstream,
    required this.authHeader,
    required this.authPrefix,
    required this.authQuery,
    required this.file,
    required this.packaged,
    required this.inForce,
  });

  /// Reads one from a reply.
  factory Destination.from(contract.Destination said) => Destination(
    name: said.name,
    label: said.label,
    upstream: said.upstream,
    authHeader: said.authHeader,
    authPrefix: said.authPrefix,
    authQuery: said.authQuery,
    file: said.file,
    packaged: said.packaged,
    inForce: said.inForce,
  );

  /// Where the key goes, in words.
  String get keyGoes => authQuery.isNotEmpty
      ? 'in the URL parameter $authQuery'
      : 'in the header $authHeader${authPrefix.isEmpty ? '' : ', after "$authPrefix"'}';
}

/// What `TakeProject` answered: the project's file here, or why it was not taken.
class TakenProject {
  /// Constructor taking every field.
  const TakenProject({this.file = '', this.reason = '', this.words = ''});

  /// Reads one from a reply.
  factory TakenProject.from(contract.TakeProjectAnswer said) =>
      TakenProject(file: said.file, reason: said.reason, words: said.words);

  /// Its `project.yml` on the machine, empty when refused.
  final String file;

  /// The refusal's stable reason, empty when it was taken.
  final String reason;

  /// The refusal in the machine's words, empty when it was taken.
  final String words;

  /// Whether the project now stands on the machine.
  bool get taken => file.isNotEmpty;
}

/// One thing `Clear` removed, would remove, could not, or leaves to a person.
class ClearedItem {
  /// Constructor taking every field.
  const ClearedItem({required this.kind, required this.what, required this.status, this.why = ''});

  /// What sort of thing it is, as the machine names it (`TASK`, `WORKSPACE`, `FOLLOW`, `HOMESERVER`…).
  final String kind;

  /// Which one, in the machine's words.
  final String what;

  /// `REMOVED`, `WOULD_REMOVE`, `NOT_REMOVED` or `FOR_A_PERSON`.
  final String status;

  /// Why, where it was not removed or is left to a person.
  final String why;

  /// Reads one from a reply.
  factory ClearedItem.from(contract.ClearedItem said) =>
      ClearedItem(kind: said.kind, what: said.what, status: said.status, why: said.why);
}

/// What `Clear` answered: what it did, or with a dry run would do, on the machine, and what only the
/// person's credentials remove at the forge.
class Cleared {
  /// Constructor taking every field.
  const Cleared({
    this.items = const <ClearedItem>[],
    this.keys = const <MachineDeployKey>[],
    this.signer = '',
    this.refused = false,
  });

  /// Each thing, in the order it was done.
  final List<ClearedItem> items;

  /// The machine's deploy keys for the projects cleared, to be removed at the forge.
  final List<MachineDeployKey> keys;

  /// The machine's `machine-signers` line, to be taken out of each project's file; empty for none.
  final String signer;

  /// Stopped before removing anything: unreviewed work, or a task running. `force` clears them too.
  final bool refused;

  /// Reads one from a reply.
  factory Cleared.from(contract.ClearAnswer said) => Cleared(
    items: said.items.map(ClearedItem.from).toList(),
    keys: said.keys.map(MachineDeployKey.from).toList(),
    signer: said.signer,
    refused: said.refused,
  );
}
