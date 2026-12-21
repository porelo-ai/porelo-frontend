import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'projects.dart';
import 'task_sources.dart';
import 'wire.dart';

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

  /// What each repository of a task on several got; null where the answer names none, and where [sourcesUnread].
  final List<SourcePush>? sources;

  /// Whether the answer names repositories in a shape that cannot be read whole.
  final bool sourcesUnread;

  /// The changed files that lie in no repository's directory, which no repository got.
  final List<String> outsideSources;

  /// Constructor taking only what the answer carries.
  const ForwardedPush({
    required this.forwarded,
    required this.branch,
    this.pullRequest,
    this.endUnkept,
    this.sources,
    this.sourcesUnread = false,
    this.outsideSources = const <String>[],
  });

  /// Reads Approve's answer without deriving a ref from its incoming name.
  factory ForwardedPush.from(Map<String, dynamic> map) => ForwardedPush(
    forwarded: wireString(map, 'forwarded'),
    branch: wireString(map, 'branch'),
    pullRequest: map['pullRequest'] is String ? map['pullRequest'] as String : null,
    endUnkept: endUnkeptOf(map),
    sources: SourcePush.listOf(map['sources']),
    sourcesUnread: map['sources'] != null && SourcePush.listOf(map['sources']) == null,
    outsideSources: outsideSourcesOf(map),
  );
}

/// The `endUnkept` sentence of an Approve, Reject or Landed reply; null where it is absent, blank or no string.
String? endUnkeptOf(Map<String, dynamic> reply) => switch (reply['endUnkept']) {
  final String said when said.trim().isNotEmpty => said,
  _ => null,
};

/// A pull request open on the forge of the host that carries a project, as the machine reads it with the person's
/// forge token: the one thing it asks of a person is their approval and merge, on that forge.
class HostPullRequest {
  /// The repository's name in the project's file, as [Repository.name]; never the forge's own name for it.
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
  factory HostPullRequest.from(Map<String, dynamic> map) => HostPullRequest(
    repository: wireString(map, 'repository'),
    number: wireInt(map, 'number'),
    title: wireString(map, 'title'),
    head: wireString(map, 'head'),
    author: wireOptional(map, 'author'),
    committer: wireOptional(map, 'committer'),
    trailers: _lines(map['trailers']),
    state: wireString(map, 'state'),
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
  static HostPullRequestRefusal? from(Map<String, dynamic> map) {
    final repository = wireOptional(map, 'repository');
    if (repository == null) return null;
    final status = map['status'];
    return HostPullRequestRefusal(
      repository: repository,
      reason: wireString(map, 'reason'),
      status: status is int ? status : null,
      path: wireOptional(map, 'path'),
      message: wireString(map, 'message'),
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
  factory PullRequestsSeen.from(Map<String, dynamic> map) => PullRequestsSeen(
    open: wireList(map, 'pullRequests').map(HostPullRequest.from).toList(),
    ended: wireList(map, 'ended').map(HostPullRequest.from).toList(),
    refused: <HostPullRequestRefusal>[for (final each in wireList(map, 'refused')) ?HostPullRequestRefusal.from(each)],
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
  );

  /// What tells it apart: the same ref name can wait in two repositories. A colon is not allowed
  /// in a ref name, so it cannot be part of one.
  String get id => repository.isEmpty ? name : '$repository:$name';

  /// Reads one from a reply.
  factory PendingPush.from(Map<String, dynamic> map) => PendingPush(
    name: wireString(map, 'name'),
    commit: wireString(map, 'commit'),
    subject: wireString(map, 'subject'),
    waiting: wireString(map, 'waiting'),
    at: wireString(map, 'at'),
    fetch: map['fetch'] is String ? map['fetch'] as String : '',
    author: map['author'] is String ? map['author'] as String : null,
    committer: map['committer'] is String ? map['committer'] as String : null,
    trailers: _lines(map['trailers']),
    message: _message(map['message']),
    sourceLevel: map['sourceLevel'] is String ? map['sourceLevel'] as String : null,
    riskClass: map['riskClass'] is String ? map['riskClass'] as String : null,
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

  /// Reads one from a reply, field by field; a field of another type reads as absent.
  factory PushEnd.from(Map<String, dynamic> map) {
    final decision = map['decision'];
    final by = map['rejectedBy'];
    final since = map['decisionSince'];
    return PushEnd(
      decision: decision is String ? decision : null,
      rejectedBy: by is String ? by : null,
      decisionSince: since is String ? since : null,
    );
  }
}

/// A commit's whole message, or null where the machine gives none this can read: an empty one is
/// git's answer the machine could not match to the commit, never a message without a co-author.
String? _message(Object? value) => value is String && value.isNotEmpty ? value : null;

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
  factory ReviewCommit.from(Map<String, dynamic> map) => ReviewCommit(
    commit: wireString(map, 'commit'),
    subject: wireString(map, 'subject'),
    author: map['author'] is String ? map['author'] as String : null,
    committer: map['committer'] is String ? map['committer'] as String : null,
    trailers: _lines(map['trailers']),
    message: _message(map['message']),
  );

  /// The commits `Review` lists, or null where it lists none this can read: from a machine older
  /// than the field, or one entry that is no commit, which never leaves a shorter list behind.
  static List<ReviewCommit>? allIn(Object? value) {
    if (value is! List || value.any((each) => each is! Map<String, dynamic>)) return null;
    return value.cast<Map<String, dynamic>>().map(ReviewCommit.from).toList();
  }
}

/// What `ReviewSummary` answers about one waiting push at one commit: how many findings and review threads are open,
/// and how far each check run got. Comments themselves are read and answered elsewhere, never here.
class ReviewSummary {
  /// Constructor taking every field.
  const ReviewSummary({required this.openFindings, required this.openThreads, required this.runs});

  /// Reads the answer; one without both counts, or with a run that is no object, is refused, never read as zero.
  factory ReviewSummary.from(Map<String, dynamic> map) {
    final findings = map['openFindings'];
    final threads = map['openThreads'];
    final runs = map['runs'];
    if (findings is! int || threads is! int || findings < 0 || threads < 0) {
      throw const FormatException('ReviewSummary names no counts of open findings and threads');
    }
    if (runs is! List || runs.any((run) => run is! Map<String, dynamic>)) {
      throw const FormatException('ReviewSummary names its runs in a form this window cannot read');
    }
    return ReviewSummary(
      openFindings: findings,
      openThreads: threads,
      runs: [for (final run in runs.cast<Map<String, dynamic>>()) ReviewRun.from(run)],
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
  factory ReviewRun.from(Map<String, dynamic> map) {
    final name = map['name'];
    final completeness = map['completeness'];
    final findings = map['findings'];
    if (name is! String || completeness is! String || findings is! int || findings < 0) {
      throw const FormatException('ReviewSummary names a run without its name, completeness or findings');
    }
    return ReviewRun(name: name, completeness: completeness, findings: findings);
  }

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
  });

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
  factory ReviewCut.from(Object? value) {
    if (value is! Map<String, dynamic>) throw const FormatException('Review.cut is not an object');
    final shown = value['shownFiles'];
    final omittedFiles = value['omittedFiles'];
    final omitted = _lines(value['omitted']);
    final command = _lines(value['command']);
    if (shown is! int || omittedFiles is! int || omitted == null || command == null) {
      throw const FormatException('Review.cut lacks a field');
    }
    return ReviewCut(shownFiles: shown, omittedFiles: omittedFiles, omitted: omitted, command: command);
  }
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

  /// Reads one from a reply. A size that is no whole number, a negative size or next, or a next at or
  /// past its size is refused as a [FormatException]: a position the machine did not mean is never sent back.
  factory ReviewPaged.from(Object? value) {
    if (value is! Map<String, dynamic>) throw const FormatException('Review.paged is not an object');
    int size(String key) {
      final size = value[key];
      if (size is! int || size < 0) throw FormatException('Review.paged.$key is not a size');
      return size;
    }

    int? next(String key, int size) {
      final next = value[key];
      if (next == null) return null;
      if (next is! int || next < 0 || next >= size) throw FormatException('Review.paged.$key is not within its part');
      return next;
    }

    final base = value['base'];
    if (base is! String) throw const FormatException('Review.paged.base is missing');
    final files = size('files');
    final commits = size('commits');
    final logBytes = size('logBytes');
    final diffBytes = size('diffBytes');
    return ReviewPaged(
      files: files,
      commits: commits,
      logBytes: logBytes,
      diffBytes: diffBytes,
      base: base,
      filesNext: next('filesNext', files),
      commitsNext: next('commitsNext', commits),
      logNext: next('logNext', logBytes),
      diffNext: next('diffNext', diffBytes),
    );
  }
}

/// One page of a `ReviewPage` answer: the part asked for, and where its next page starts, null where
/// this page ends it.
typedef ReviewPage = ({List<ReviewFile>? files, List<ReviewCommit>? commits, String? text, int? next});

/// Lines of text, or null where [value] is not a list of strings alone: one line that is not text
/// makes the whole list unread, so a trailer is never silently dropped from a check.
List<String>? _lines(Object? value) {
  if (value is! List || value.any((each) => each is! String)) return null;
  return value.cast<String>().toList();
}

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
  factory GateState.from(Map<String, dynamic> map) => GateState(
    mirror: wireString(map, 'mirror'),
    mode: wireString(map, 'mode'),
    seededFrom: wireString(map, 'seededFrom'),
    pending: wireList(map, 'pending').map(PendingPush.from).toList(),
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
  factory PushRefused.from(Map<String, dynamic> map) => PushRefused(
    outcome: wireString(map, 'outcome'),
    address: wireString(map, 'address'),
    source: wireString(map, 'source'),
    id: wireString(map, 'id'),
    fingerprint: wireString(map, 'fingerprint'),
    forge: wireString(map, 'forge'),
    command: wireStrings(map, 'command'),
    message: wireString(map, 'message'),
  );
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
  factory TriedPush.from(Map<String, dynamic> map) => TriedPush(
    accepted: map['accepted'] == true,
    fingerprint: wireString(map, 'fingerprint'),
    message: wireString(map, 'message'),
  );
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
  factory ReviewFile.from(Map<String, dynamic> map) => ReviewFile(
    path: wireString(map, 'path'),
    status: wireString(map, 'status'),
    added: wireInt(map, 'added'),
    removed: map['removed'] is num ? (map['removed'] as num).toInt() : 0,
    rank: wireString(map, 'rank'),
    reason: wireString(map, 'reason'),
    // Absent is not zero: zero would read as a change made only of line endings.
    addedIgnoringLineEndings: map['addedIgnoringLineEndings'] is num
        ? (map['addedIgnoringLineEndings'] as num).toInt()
        : null,
    removedIgnoringLineEndings: map['removedIgnoringLineEndings'] is num
        ? (map['removedIgnoringLineEndings'] as num).toInt()
        : null,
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

  /// Reads one reply leniently: a field of another type is left unsaid, a list keeps its texts alone.
  factory CentralPushProgress.from(Map<String, dynamic> map) => CentralPushProgress(
    repository: wireOptional(map, 'repository'),
    stage: wireOptional(map, 'stage'),
    pushed: map['pushed'] is List ? wireStrings(map, 'pushed') : null,
    upToDate: map['upToDate'] is List ? wireStrings(map, 'upToDate') : null,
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
