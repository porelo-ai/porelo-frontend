import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'protection.dart';
import 'task_sources.dart';
import 'wire.dart';
import 'work_target.dart';

/// Where the daemon confirms a waiting push went.
class ForwardedPush {
  /// The incoming push name returned by Approve, not a retained ref or a commit.
  final String forwarded;

  /// The destination branch confirmed by the daemon.
  final String branch;

  /// The pull request the forge opened or reused, when returned.
  final String? pullRequest;

  /// The machine's sentence for a person when the push's end could not be kept in its task's record; null where the
  /// end was kept or there was nothing to keep.
  final String? endUnkept;

  /// What each repository of a task on several got; null where the answer names none.
  final List<SourcePush>? sources;

  /// The changed files that lie in no repository's directory, which no repository got.
  final List<String> outsideSources;

  /// Constructor taking only what the answer carries.
  const ForwardedPush({
    required this.forwarded,
    required this.branch,
    this.pullRequest,
    this.endUnkept,
    this.sources,
    this.outsideSources = const <String>[],
  });

  /// Reads Approve's answer without deriving a ref from its incoming name.
  factory ForwardedPush.from(contract.ApproveAnswer said) => ForwardedPush(
    forwarded: said.forwarded,
    branch: said.branch,
    pullRequest: said.pullRequest,
    endUnkept: endUnkeptOf(said.endUnkept),
    sources: switch (said.sources) {
      final sources? => List.unmodifiable(sources.map(SourcePush.from)),
      null => null,
    },
    outsideSources: said.outsideSources ?? const <String>[],
  );
}

/// The `endUnkept` sentence of an Approve, Reject or Landed reply; null where it is absent or blank.
String? endUnkeptOf(String? said) => said == null || said.trim().isEmpty ? null : said;

/// A pull request open on the forge of the host that carries a project, as the machine reads it with the person's
/// forge token: the one thing it asks of a person is their approval and merge, on that forge.
class HostPullRequest {
  /// The repository's name in the project's file, as `Repository.name`; never the forge's own name for it.
  final String repository;

  /// Its number on the forge; only a positive one names a pull request.
  final int number;

  /// Its title, outside text shown as plain text.
  final String title;

  /// The head commit, a full commit id.
  final String head;

  /// Who wrote [head], `name <email>` as git has it; null where the machine does not say.
  final String? author;

  /// Who committed [head], as [author].
  final String? committer;

  /// [head]'s `Assisted-by` and `Co-Authored-By` trailer lines, unfolded; null where the machine does not say, which
  /// is not *none*.
  final List<String>? trailers;

  /// `open`, `merged` or `closed`, or a later word shown as it comes.
  final String state;

  /// Constructor taking every field.
  const HostPullRequest({
    required this.repository,
    required this.number,
    required this.title,
    required this.head,
    required this.state,
    this.author,
    this.committer,
    this.trailers,
  });

  /// Reads one from a reply.
  factory HostPullRequest.from(contract.HostPullRequest said) => HostPullRequest(
    repository: said.repository,
    number: said.number,
    title: said.title,
    head: said.head,
    author: wireOptional(said.author),
    committer: wireOptional(said.committer),
    trailers: said.trailers,
    state: said.state,
  );

  /// What tells it apart within its project: its repository and its number.
  String get key => '$repository#$number';
}

/// One repository of a project whose pull requests its host's forge would not give this round, while the others'
/// were read: its earlier rows are kept by the machine, neither open nor ended, until it answers again.
class HostPullRequestRefusal {
  /// The repository's name in the project's file, as [HostPullRequest.repository].
  final String repository;

  /// Why, as the machine names it: `forge-access` (the forge answered 403 or 404), `forge` (any other status),
  /// `not-carried` (the host no longer carries it), or a later word kept as said.
  final String reason;

  /// The forge's HTTP status; null where the forge was not asked.
  final int? status;

  /// The path the forge was asked, as `/api/v1/repos/<copy>/pulls`; null where none was.
  final String? path;

  /// The machine's own words about it, shown as they come; empty where it gave none.
  final String message;

  /// Constructor taking every field.
  const HostPullRequestRefusal({
    required this.repository,
    required this.reason,
    this.status,
    this.path,
    this.message = '',
  });

  /// Reads one from a reply; null where it names no repository, which says nothing about any.
  static HostPullRequestRefusal? from(contract.HostPullRequestRefusal said) {
    final repository = wireOptional(said.repository);
    if (repository == null) return null;
    return HostPullRequestRefusal(
      repository: repository,
      reason: said.reason,
      status: said.status,
      path: wireOptional(said.path),
      message: said.message,
    );
  }
}

/// What one reading of a host forge's pull requests answered: the whole list open now, those seen to end, and the
/// repositories whose pull requests could not be read this round.
class PullRequestsSeen {
  /// Every pull request open now, the whole list, but for those of a [refused] repository.
  final List<HostPullRequest> open;

  /// Those confirmed merged or closed since the last answer, each once.
  final List<HostPullRequest> ended;

  /// The repositories the forge refused this round, each once; empty where none was, and from a Porelo older than
  /// the field.
  final List<HostPullRequestRefusal> refused;

  /// Constructor taking every field.
  const PullRequestsSeen({required this.open, required this.ended, this.refused = const <HostPullRequestRefusal>[]});

  /// Reads one from a reply.
  factory PullRequestsSeen.from(
    List<contract.HostPullRequest> open,
    List<contract.HostPullRequest> ended, [
    List<contract.HostPullRequestRefusal>? refused,
  ]) => PullRequestsSeen(
    open: open.map(HostPullRequest.from).toList(),
    ended: ended.map(HostPullRequest.from).toList(),
    refused: <HostPullRequestRefusal>[
      for (final each in refused ?? const <contract.HostPullRequestRefusal>[]) ?HostPullRequestRefusal.from(each),
    ],
  );
}

/// The ref a waiting push named [name] stands at: a rescue, named `<task>-rescued`, at `refs/porelo/rescued/<task>`,
/// every other at `refs/porelo/incoming/<name>`. No task's own name ends in `-rescued`: Porelo refuses one.
String waitingRef(String name) => name.endsWith(_rescued) && name.length > _rescued.length
    ? 'refs/porelo/rescued/${name.substring(0, name.length - _rescued.length)}'
    : 'refs/porelo/incoming/$name';

const _rescued = '-rescued';

/// A push waiting at the gate for a decision.
class PendingPush {
  /// The name gate decisions take; [waitingRef] gives the ref it stands at.
  final String name;

  /// Commit at the tip.
  final String commit;

  /// First line of its message.
  final String subject;

  /// How long it has been waiting, as words.
  final String waiting;

  /// When it arrived, ISO-8601.
  final String at;

  /// Which of the project's repositories it waits in, or empty where the gate was asked about none.
  ///
  /// Not in the reply: the gate is asked one repository at a time, and this is which one it was.
  final String repository;

  /// The `git fetch` that brings it into the person's own clone over their ssh, as the machine
  /// names it, or empty from a machine that does not. Reading only: the work is not reviewed.
  final String fetch;

  /// Who wrote the head commit, `name <email>` as git has it; null where the machine does not say.
  final String? author;

  /// Who committed the head commit, as [author].
  final String? committer;

  /// The head commit's trailer lines, unfolded, as git reads them; null where the machine does not
  /// say, which is not *none*.
  final List<String>? trailers;

  /// The head commit's whole message; null where the machine does not say.
  final String? message;

  /// How far the push's source is trusted, `E0`, `E1`, `I1` or `A` (or `unknown`); null where the machine does not
  /// say, which is read as unknown, never as trusted.
  final String? sourceLevel;

  /// The push's highest risk class, `C0` to `C3`; null where the machine does not say, read as unknown.
  final String? riskClass;

  /// Where the work goes once approved; null only in an offline project, where it goes nowhere.
  final WorkTarget? target;

  /// How the task that pushed it was protected.
  final RecordedProtection protection;

  /// Constructor taking every field.
  const PendingPush({
    required this.name,
    required this.commit,
    required this.subject,
    required this.waiting,
    required this.at,
    this.repository = '',
    this.fetch = '',
    this.author,
    this.committer,
    this.trailers,
    this.message,
    this.sourceLevel,
    this.riskClass,
    this.target,
    this.protection = const RecordedProtection(),
  });

  /// [fetch], with the host the machine named for itself replaced by [login] (`user@host`), the
  /// one this computer reaches it by; as the machine named it where [login] is null or the fetch
  /// is not an `ssh://` address. A POSIX shell uses [sshConfig] for that Host alias, when supplied.
  String fetchFrom(String? login, {String? sshConfig}) {
    if (login == null || login.isEmpty) return fetch;
    final at = RegExp(r'ssh://[^/\s]+');
    if (!fetch.contains(at)) return fetch;
    final reached = fetch.replaceFirst(at, 'ssh://$login');
    if (sshConfig == null || sshConfig.isEmpty) return reached;
    final ssh = 'ssh -F ${quoteForAShell(sshConfig)}';
    return 'GIT_SSH_COMMAND=${quoteForAShell(ssh)} $reached';
  }

  /// The same push, waiting in [repository].
  PendingPush inRepository(String repository) => PendingPush(
    name: name,
    commit: commit,
    subject: subject,
    waiting: waiting,
    at: at,
    repository: repository,
    fetch: fetch,
    author: author,
    committer: committer,
    trailers: trailers,
    message: message,
    sourceLevel: sourceLevel,
    riskClass: riskClass,
    target: target,
    protection: protection,
  );

  /// What tells it apart: the same ref name can wait in two repositories. A colon is not allowed
  /// in a ref name, so it cannot be part of one.
  String get id => repository.isEmpty ? name : '$repository:$name';

  /// Reads one from a reply.
  factory PendingPush.from(contract.PendingPush said) => PendingPush(
    name: said.name,
    commit: said.commit,
    subject: said.subject,
    waiting: said.waiting,
    at: said.at,
    fetch: said.fetch,
    author: said.author,
    committer: said.committer,
    trailers: said.trailers,
    message: _message(said.message),
    target: readOrNull(said.target, WorkTarget.from),
    protection: RecordedProtection(weaker: said.weaker, runtime: said.runtime, lacks: said.lacks),
  );
}

/// How the gate's record of one push ends, as `ReviewOpen` answers it; only what a rejection says is read.
class PushEnd {
  /// Constructor taking every field.
  const PushEnd({this.decision, this.rejectedBy, this.decisionSince});

  /// OPEN, RETURNED, REJECTED, LANDED, APPROVED, MERGED or CLOSED; null where the machine does not say.
  final String? decision;

  /// The task that rejected the push, by name; null where the owner account did, where the decision is another,
  /// and where the machine does not say.
  final String? rejectedBy;

  /// When the decision began, UTC, RFC 3339, as the machine wrote it; null where it does not say.
  final String? decisionSince;

  /// Reads one from a reply.
  factory PushEnd.from(contract.ReviewOpenAnswer said) =>
      PushEnd(decision: said.decision, rejectedBy: said.rejectedBy, decisionSince: said.decisionSince);
}

/// A commit's whole message, or null where the machine gives none this can read: an empty one is
/// git's answer the machine could not match to the commit, never a message without a co-author.
String? _message(String? value) => value == null || value.isEmpty ? null : value;

/// One commit of a pending push, with who made it, as `Review` lists them, newest first.
class ReviewCommit {
  /// In full.
  final String commit;

  /// First line of its message.
  final String subject;

  /// Who wrote it, `name <email>` as git has it; null where the answer holds none this can read.
  final String? author;

  /// Who committed it, as [author].
  final String? committer;

  /// Its trailer lines, unfolded, as git reads them; empty where it has none, null where the answer
  /// holds none this can read.
  final List<String>? trailers;

  /// Its whole message; null where the answer holds none this can read.
  final String? message;

  /// Constructor taking every field.
  const ReviewCommit({
    required this.commit,
    required this.subject,
    this.author,
    this.committer,
    this.trailers,
    this.message,
  });

  /// Reads one from a reply.
  factory ReviewCommit.from(contract.ReviewCommit said) => ReviewCommit(
    commit: said.commit,
    subject: said.subject,
    author: said.author,
    committer: said.committer,
    trailers: said.trailers,
    message: _message(said.message),
  );
}

/// What `ReviewSummary` answers about one waiting push at one commit: how many findings and review threads are open,
/// and how far each check run got. Comments themselves are read and answered elsewhere, never here.
class ReviewSummary {
  /// Constructor taking every field.
  const ReviewSummary({required this.openFindings, required this.openThreads, required this.runs});

  /// Reads the answer; one without both counts, or with a run that is no object, is refused, never read as zero.
  factory ReviewSummary.from(contract.ReviewSummaryAnswer said) {
    if (said.openFindings < 0 || said.openThreads < 0) {
      throw const FormatException('ReviewSummary names no counts of open findings and threads');
    }
    return ReviewSummary(
      openFindings: said.openFindings,
      openThreads: said.openThreads,
      runs: said.runs.map(ReviewRun.from).toList(),
    );
  }

  /// The findings still open, as the daemon counts them.
  final int openFindings;

  /// The review threads still open, as the daemon counts them.
  final int openThreads;

  /// Each check run on the push, in the daemon's order; empty where none ran.
  final List<ReviewRun> runs;

  /// How many runs are not complete.
  int get notComplete => runs.where((run) => !run.complete).length;
}

/// One check run in a [ReviewSummary].
class ReviewRun {
  /// Constructor taking every field.
  const ReviewRun({required this.name, required this.completeness, required this.findings});

  /// Reads one run; one without a name, completeness or count of findings is refused.
  factory ReviewRun.from(contract.ReviewRun said) => said.findings < 0
      ? throw const FormatException('ReviewSummary names a run without its name, completeness or findings')
      : ReviewRun(name: said.name, completeness: said.completeness, findings: said.findings);

  /// The run's name.
  final String name;

  /// How far it got, in the daemon's word (`complete`, `partial`, `failed`, `unknown`, or one this build does not
  /// know), kept as said.
  final String completeness;

  /// How many findings it reported so far.
  final int findings;

  /// Whether it finished: only `complete` is; every other word, known or not, is not.
  bool get complete => completeness == 'complete';
}

/// What `Review` answers about one waiting push.
///
/// Where [paged] is present, [files], [commits], [log] or [diff] holds only its first page, and
/// `ReviewPage` gives the rest for [commit].
class PushReview {
  /// Constructor taking every field; what is not given is what an older machine leaves out.
  const PushReview({
    this.diff = '',
    this.log = '',
    this.files = const <ReviewFile>[],
    this.asked,
    this.commits,
    this.commit,
    this.cut,
    this.paged,
    this.outsideSources = const <String>[],
    this.protection = const RecordedProtection(),
  });

  /// How the task that pushed it was protected.
  final RecordedProtection protection;

  /// The unified diff, in the order of [files].
  final String diff;

  /// The commit log over the same range.
  final String log;

  /// What the push changes, ranked; empty from a Porelo older than the ranked review.
  final List<ReviewFile> files;

  /// What the task that pushed was asked: null where the machine does not say, empty where the task
  /// was started without an instruction.
  final String? asked;

  /// The commits, newest first, with who made each; null where the machine does not list them.
  final List<ReviewCommit>? commits;

  /// The full commit this review is of, which `Approve` takes; null where the machine does not name it.
  final String? commit;

  /// Where the diff was cut to fit one answer; null where it was not.
  final ReviewCut? cut;

  /// How much of each part there is, where a part holds only its first page; null where all of it is here.
  final ReviewPaged? paged;

  /// The changed files of a checkout Porelo made that lie in no repository's directory, which no repository gets.
  final List<String> outsideSources;
}

/// Where a `Review`'s diff was cut to fit one answer: it ends at a file boundary, and the files in
/// [omitted] have no patch in it.
class ReviewCut {
  /// Constructor taking every field.
  const ReviewCut({required this.shownFiles, required this.omittedFiles, required this.omitted, required this.command});

  /// How many files' patches are in the diff.
  final int shownFiles;

  /// How many files' patches are not.
  final int omittedFiles;

  /// The paths of the files left out, in the diff's order.
  final List<String> omitted;

  /// The command that prints the whole review on the machine, as arguments.
  final List<String> command;

  /// Reads one from a reply; a field that is missing or of another kind makes the whole answer unread.
  factory ReviewCut.from(contract.ReviewCut said) => ReviewCut(
    shownFiles: said.shownFiles,
    omittedFiles: said.omittedFiles,
    omitted: said.omitted,
    command: said.command,
  );
}

/// How much of a `Review` there is where a part of it holds only its first page.
///
/// Sizes are entries for files and commits, UTF-8 bytes for log and diff. A next is where that
/// part's next page starts, as `ReviewPage.from` takes it, and null where `Review` holds all of it.
class ReviewPaged {
  /// Constructor taking every field.
  const ReviewPaged({
    required this.files,
    required this.commits,
    required this.logBytes,
    required this.diffBytes,
    required this.base,
    this.filesNext,
    this.commitsNext,
    this.logNext,
    this.diffNext,
  });

  /// How many files the push changes.
  final int files;

  /// How many commits it holds.
  final int commits;

  /// How many bytes its log has.
  final int logBytes;

  /// How many bytes its diff has.
  final int diffBytes;

  /// Where the next page of files starts; null where `Review` holds them all.
  final int? filesNext;

  /// Where the next page of commits starts; null where `Review` holds them all.
  final int? commitsNext;

  /// Where the next page of the log starts; null where `Review` holds all of it.
  final int? logNext;

  /// Where the next page of the diff starts; null where `Review` holds all of it.
  final int? diffNext;

  /// The full base commit `Review` read against, "" for the whole history: what `ReviewPage.against` takes.
  final String base;

  /// Reads one from a reply. A negative size or next, or a next at or past its
  /// size is refused as a [FormatException]: a position the machine did not mean is never sent back.
  factory ReviewPaged.from(contract.ReviewPaged said) {
    int size(String part, int size) =>
        size < 0 ? throw FormatException('Review.paged names no size of its $part') : size;
    int? next(String part, int? next, int size) => next != null && (next < 0 || next >= size)
        ? throw FormatException('Review.paged names a next page of $part that is not within it')
        : next;

    return ReviewPaged(
      files: size('files', said.files),
      commits: size('commits', said.commits),
      logBytes: size('log', said.logBytes),
      diffBytes: size('diff', said.diffBytes),
      base: said.base,
      filesNext: next('files', said.filesNext, said.files),
      commitsNext: next('commits', said.commitsNext, said.commits),
      logNext: next('log', said.logNext, said.logBytes),
      diffNext: next('diff', said.diffNext, said.diffBytes),
    );
  }
}

/// One page of a `ReviewPage` answer: the part asked for, and where its next page starts, null where
/// this page ends it.
typedef ReviewPage = ({List<ReviewFile>? files, List<ReviewCommit>? commits, String? text, int? next});

/// What the gate has waiting for a project.
class GateState {
  /// Path to the bare mirror the agent pushes into.
  final String mirror;

  /// `offline`, `gatekeeping` or `online`.
  final String mode;

  /// Where the mirror was seeded from, or empty.
  final String seededFrom;

  /// What is waiting.
  final List<PendingPush> pending;

  /// Constructor taking every field.
  const GateState({required this.mirror, required this.mode, required this.seededFrom, required this.pending});

  /// Reads one from a reply.
  factory GateState.from(contract.PendingAnswer said) => GateState(
    mirror: said.mirror,
    mode: said.mode,
    seededFrom: said.seededFrom,
    pending: said.pending.map(PendingPush.from).toList(),
  );
}

/// A forward the machine did not make because of the ssh key it would push with, in parts the
/// interface words itself. Nothing in it is the forge's raw answer.
class PushRefused {
  /// `NO_CREDENTIAL`, `KEY_UNAVAILABLE` or `PUSH_REFUSED`. Not an enum: a value added later renders.
  final String outcome;

  /// The upstream address the push was for.
  final String address;

  /// Where the key it used lives — `AGENT`, `FILE`, `VAULT` — or empty where none was declared.
  final String source;

  /// The declared key: a fingerprint or public key for the agent, a path for a file; empty where none.
  final String id;

  /// The `SHA256:` fingerprint of the key used, empty where none was, or the machine's words where it
  /// could not tell.
  final String fingerprint;

  /// What the forge called the key: `DEPLOY_KEY`, or `UNKNOWN` where it did not say.
  final String forge;

  /// What only a terminal on the machine can do next, as arguments; empty where nothing.
  final List<String> command;

  /// The machine's own sentence, kept for an outcome this interface does not know.
  final String message;

  /// Constructor taking every field.
  const PushRefused({
    required this.outcome,
    this.address = '',
    this.source = '',
    this.id = '',
    this.fingerprint = '',
    this.forge = '',
    this.command = const <String>[],
    this.message = '',
  });

  /// Reads one from the refusal's parameters.
  factory PushRefused.from(Map<String, dynamic> parameters) {
    String text(String key) => switch (parameters[key]) {
      final String said => said,
      _ => '',
    };
    return PushRefused(
      outcome: text('outcome'),
      address: text('address'),
      source: text('source'),
      id: text('id'),
      fingerprint: text('fingerprint'),
      forge: text('forge'),
      command: switch (parameters['command']) {
        final List<dynamic> words => words.whereType<String>().toList(),
        _ => const <String>[],
      },
      message: text('message'),
    );
  }
}

/// What one key alone answered when a push was tried with it and nothing written.
class TriedPush {
  /// Whether the forge would take the push with that key.
  final bool accepted;

  /// The fingerprint of the key that was tried.
  final String fingerprint;

  /// The machine's sentence on what the forge answered.
  final String message;

  /// Constructor taking every field.
  const TriedPush({required this.accepted, this.fingerprint = '', this.message = ''});

  /// Reads one from a reply.
  factory TriedPush.from(contract.CredentialTryPushAnswer said) =>
      TriedPush(accepted: said.accepted, fingerprint: said.fingerprint, message: said.message);
}

/// One file a push changes, ranked by the machine for the review.
///
/// **The rank and its reason are the machine's**, from a list fixed in Porelo: nothing here
/// re-ranks, re-classifies or extends it.
class ReviewFile {
  /// Its path.
  final String path;

  /// A, M, D or T.
  final String status;

  /// Lines added.
  final int added;

  /// Lines removed; -1 for a binary file.
  final int removed;

  /// DANGEROUS, ORDINARY, GENERATED or REFORMATTING, as a plain string: one this build has not heard
  /// of is shown as the machine said it.
  final String rank;

  /// Why it is ranked so, in the machine's words, e.g. which kind of dangerous file it is.
  final String reason;

  /// Lines added when changes at line ends are left out (git's `--ignore-space-at-eol`, which also
  /// leaves out spaces there); -1 for a binary file, null where the machine does not count them.
  final int? addedIgnoringLineEndings;

  /// Lines removed when changes at line ends are left out; as [addedIgnoringLineEndings].
  final int? removedIgnoringLineEndings;

  /// Constructor taking every field.
  const ReviewFile({
    required this.path,
    required this.status,
    required this.added,
    required this.removed,
    required this.rank,
    required this.reason,
    this.addedIgnoringLineEndings,
    this.removedIgnoringLineEndings,
  });

  /// Reads one from a reply.
  factory ReviewFile.from(contract.ReviewFile said) => ReviewFile(
    path: said.path,
    status: said.status,
    added: said.added,
    removed: said.removed,
    rank: said.rank,
    reason: said.reason,
    addedIgnoringLineEndings: said.addedIgnoringLineEndings,
    removedIgnoringLineEndings: said.removedIgnoringLineEndings,
  );

  /// Whether most of what it changes is at line ends: both counts are there for a text file, and
  /// leaving line ends out takes away more than half of the lines git counts.
  bool get mostlyLineEndings {
    final added = addedIgnoringLineEndings;
    final removed = removedIgnoringLineEndings;
    if (added == null || removed == null || added < 0 || removed < 0 || this.added < 0 || this.removed < 0) {
      return false;
    }
    final raw = this.added + this.removed;
    return raw > 0 && (added + removed) * 2 < raw;
  }

  /// Whether it is dangerous by kind: named first, however small its change.
  bool get dangerous => rank == 'DANGEROUS';

  /// Whether it is the volume that is almost never a finding: generated, or reformatting only.
  bool get volume => rank == 'GENERATED' || rank == 'REFORMATTING';
}

/// One reply of `PushToCentral`, which brings a host's approved `main` of a project to its central forge: a
/// repository and the stage it reached (`reading`, `pushing`, `pushed`, `up-to-date`, or a later one), or, last, what
/// reached central ([pushed]) and what central had already ([upToDate]).
class CentralPushProgress {
  /// Constructor taking what the reply said.
  const CentralPushProgress({this.repository, this.stage, this.pushed, this.upToDate});

  /// Reads one from a reply.
  factory CentralPushProgress.from(contract.PushToCentralAnswer said) => CentralPushProgress(
    repository: wireOptional(said.repository),
    stage: wireOptional(said.stage),
    pushed: said.pushed,
    upToDate: said.upToDate,
  );

  /// The forge repository this stage is of; null in the final reply.
  final String? repository;

  /// The stage it reached; null in the final reply.
  final String? stage;

  /// The repositories confirmed pushed; null in a reply of a stage.
  final List<String>? pushed;

  /// The repositories confirmed already at central; null in a reply of a stage.
  final List<String>? upToDate;

  /// Whether this is the final reply, naming what was pushed and what was up to date.
  bool get isFinal => pushed != null || upToDate != null;
}
