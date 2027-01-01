import 'dart:async';
import 'dart:convert';

import 'package:porelo_contracts_daemon/gate.dart' as contract;

import '../wire/backend.dart';
import '../wire/daemon_exception.dart';
import 'models.dart';
import 'porelo_session.dart';
import 'refusals.dart';
import 'sources_api.dart';
import 'models/wire.dart';

/// A reading no longer wanted: its watch was cancelled or ended meanwhile.
class _Overtaken implements Exception {
  const _Overtaken();
}

/// A pull request list as one answer gave it: its rows, and how its pages go on where it came in pages.
typedef _Listed = ({PullRequestsSeen rows, contract.PullRequestsPaged? paged});

/// The gate: the pull requests of a host's forge, and the pushes a task waits to make, reviewed, approved or rejected.
///
/// Every call goes over the one [PoreloSession] it was given, and none opens a session of its own.
class GateApi {
  /// Constructor taking the session its calls go over.
  GateApi(this._session);

  final PoreloSession _session;

  /// What is waiting at a project's gate.
  ///
  /// [repository] is one of `Project.repositories`; without one a Porelo answers the project's own
  /// and an older one knows no other.
  Future<GateState> gate(String project, {String? upstream, String? repository}) async => GateState.from(
    await _session.call(
      (transport) =>
          contract.GateClient(transport)
              .pending(contract.PendingRequest(project: project, upstream: upstream, repository: repository)),
    ),
  );

  /// The pull requests open on the forge of the host that carries [project], read with the person's forge token.
  /// Refused with [MissingHostForgeToken] or [HostPullRequestsRefused]. A list in pages is read whole; one the machine
  /// let go of meanwhile is refused with `PullRequestsReadingGone`, and the caller asks again.
  Future<PullRequestsSeen> pullRequests(String project) async {
    try {
      final said = await _session.call(
        (transport) => contract.GateClient(transport).pullRequests(contract.PullRequestsRequest(project: project)),
      );
      return await _wholePullRequests(project, (
        rows: PullRequestsSeen.from(said.pullRequests, said.ended, said.refused),
        paged: said.paged,
      ));
    } on DaemonRefusal catch (refusal) {
      throw HostPullRequestsRefused.typed(refusal);
    }
  }

  /// The same, then each change: the whole open list again, with those seen to end. It ends only on an error, after
  /// which what it said is stale and is asked for again.
  ///
  /// A snapshot too large for one message is read whole with `PullRequestsPage` before it is given. One is read at a
  /// time, to its end, so a list that keeps changing still reaches the window; of those that come meanwhile only the
  /// newest waits, and it is read next. A reading the machine let go of goes over to that newest one; with none
  /// waiting, it ends the stream, as a page the machine refused and pages that do not fit together do: an unchanged
  /// list is not sent again, so waiting for the next snapshot could leave an old list unmarked. The ends a skipped
  /// snapshot confirmed go with the next one given, so a pull request that ended is not kept as open.
  Stream<PullRequestsSeen> watchPullRequests(String project) {
    final whole = StreamController<PullRequestsSeen>();
    StreamSubscription<contract.WatchPullRequestsAnswer>? raw;
    _Listed? waiting;
    var reading = false;
    var rawDone = false;
    var cancelled = false;
    bool wanted() => !cancelled && !whole.isClosed;
    // The ends confirmed by snapshots skipped for the one waiting, as far as their first rows hold them: they go with
    // that one, never with the one read meanwhile, which came before them.
    var carried = <String, HostPullRequest>{};
    void carry(_Listed skipped, [Map<String, HostPullRequest> also = const {}]) => carried
      ..addAll(also)
      ..addAll({for (final each in skipped.rows.ended) each.key: each});

    void end(Object error, [StackTrace? stack]) {
      if (whole.isClosed) return;
      whole.addError(HostPullRequestsRefused.typed(error), stack);
      unawaited(raw?.cancel());
      unawaited(whole.close());
    }

    Future<void> readOn() async {
      reading = true;
      while (waiting != null && wanted()) {
        final reply = waiting!;
        waiting = null;
        final withIt = carried;
        carried = <String, HostPullRequest>{};
        final PullRequestsSeen seen;
        try {
          seen = await _wholePullRequests(project, reply, wanted: wanted);
        } on _Overtaken {
          break;
        } on DaemonRefusal catch (gone, stack) {
          // A reading the machine let go of, or a page it no longer takes, while a newer snapshot waits: that one is
          // read instead.
          if (waiting != null && const {'PullRequestsReadingGone', 'InvalidParameter'}.contains(gone.name)) {
            carry(reply, withIt);
            continue;
          }
          end(gone, stack);
          break;
        } on Object catch (error, stack) {
          end(error, stack);
          break;
        }
        if (!wanted()) break;
        final open = {for (final each in seen.open) each.key};
        final ends = {for (final each in seen.ended) each.key};
        final also = [
          for (final MapEntry(:key, :value) in withIt.entries)
            if (!open.contains(key) && !ends.contains(key)) value,
        ];
        whole.add(
          also.isEmpty
              ? seen
              : PullRequestsSeen(open: seen.open, ended: [...seen.ended, ...also], refused: seen.refused),
        );
      }
      reading = false;
      if (rawDone && !whole.isClosed) unawaited(whole.close());
    }

    whole
      ..onListen = () {
        raw = _session
            .stream(
              (transport) =>
                  contract.GateClient(transport)
                      .watchPullRequestsStream(contract.WatchPullRequestsRequest(project: project)),
            )
            .listen(
              (said) {
                if (waiting case final skipped?) carry(skipped);
                waiting = (rows: PullRequestsSeen.from(said.pullRequests, said.ended, said.refused), paged: said.paged);
                if (!reading) unawaited(readOn());
              },
              onError: end,
              onDone: () {
                rawDone = true;
                if (!reading && !whole.isClosed) unawaited(whole.close());
              },
              cancelOnError: true,
            );
      }
      ..onCancel = () async {
        cancelled = true;
        waiting = null;
        await raw?.cancel();
      };
    return whole.stream;
  }

  /// At most this many pages are asked for one reading: past it, its pages are taken for ones that never end.
  static const pullRequestPagesAtMost = 10000;

  /// At most this many rows are taken from one reading: a count above it is refused before any page is asked.
  static const pullRequestRowsAtMost = 100000;

  /// [reply] as the whole reading: as it came where it is whole, else with every page `PullRequestsPage` gives after
  /// it, checked to fit together. Throws [PullRequestsPagingBroken] where they do not, and [_Overtaken] once [wanted]
  /// says the reading is no longer wanted.
  Future<PullRequestsSeen> _wholePullRequests(String project, _Listed reply, {bool Function()? wanted}) async {
    final (rows: first, :paged) = reply;
    if (paged == null) return first;
    Never broken(String what) => throw PullRequestsPagingBroken(project, what);
    final contract.PullRequestsPaged(:reading, pullRequests: counted, ended: countedEnded) = paged;
    var next = paged.next;
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(reading)) broken('it named no reading');
    if (counted < 0 || countedEnded < 0) broken('it named no counts or no next page');
    final open = [...first.open];
    final ended = [...first.ended];
    final all = counted + countedEnded;
    if (all > pullRequestRowsAtMost) broken('it counted $all rows, more than the $pullRequestRowsAtMost read at most');
    // The rows so far must be the first of the reading, open ones before ended ones, and [at] must follow them.
    void fits(int at) {
      if (open.length > counted || ended.length > countedEnded) broken('it gave more rows than it counted');
      if (ended.isNotEmpty && open.length < counted) broken('it gave ended pull requests before every open one');
      final held = open.length + ended.length;
      if (at != held) broken('it named row $at as next after $held rows');
      if (held >= all) broken('it named a next page after all $all rows');
    }

    fits(next);
    for (var pages = 0; ; pages++) {
      if (pages >= pullRequestPagesAtMost) broken('it gave more than $pullRequestPagesAtMost pages');
      if (wanted != null && !wanted()) throw const _Overtaken();
      final contract.PullRequestsPageAnswer page;
      try {
        final from = next;
        page = await _session.call(
          (transport) =>
              contract.GateClient(transport)
                  .pullRequestsPage(contract.PullRequestsPageRequest(project: project, reading: reading, from: from)),
        );
      } on FeatureNotSupported {
        // It named pages it cannot give: not a machine older than pull requests, whose list would then go unsaid.
        broken('it named pages but gives none');
      }
      if (wanted != null && !wanted()) throw const _Overtaken();
      final rows = PullRequestsSeen.from(page.pullRequests, page.ended);
      if (rows.open.isEmpty && rows.ended.isEmpty) broken('a page held no row');
      open.addAll(rows.open);
      ended.addAll(rows.ended);
      final after = page.next;
      if (after == null) {
        if (open.length != counted || ended.length != countedEnded) {
          broken('its pages ended with ${open.length} open and ${ended.length} ended of $counted and $countedEnded');
        }
        if ({for (final each in open) each.key}.length != open.length ||
            {for (final each in ended) each.key}.length != ended.length) {
          broken('its pages gave a pull request twice');
        }
        return PullRequestsSeen(open: open, ended: ended, refused: first.refused);
      }
      fits(after);
      next = after;
    }
  }

  /// Brings the host's approved `main` of [project]'s [repositories] (all its push configuration names, where null)
  /// to the central forge, stage by stage; it ends on the reply naming what was pushed, or on a [CentralPushRefusal].
  /// Streamed, as a push takes as long as it takes, and a single call's deadline would cut it short.
  Stream<CentralPushProgress> pushToCentral(String project, {List<String>? repositories}) => _session
      .stream(
        (transport) =>
            contract.GateClient(transport)
                .pushToCentralStream(contract.PushToCentralRequest(project: project, repositories: repositories)),
      )
      .map(CentralPushProgress.from)
      .handleError(
        (Object refusal) => throw CentralPushRefusal.typed(refusal),
        test: (error) => error is DaemonRefusal,
      );

  /// What a pending push contains: a diff and a log, and, from a Porelo that ranks the review, its
  /// files in the order to show them and what the task that pushed was asked.
  ///
  /// `asked` is null where the machine does not say, an empty string where the task was started
  /// without an instruction; `files` is empty from a Porelo older than the ranked review; `commits`,
  /// newest first with who made each, is null from a Porelo older than that field. With
  /// [ignoreLineEndings] `true` the diff leaves out what changed at line ends; only a machine whose
  /// `Review` declares it may be sent it.
  ///
  /// A `paged` that does not match what the answer holds of its files, commits or diff - a next where a
  /// part is already whole, none where it is not, or more held than its size - is refused as a
  /// [FormatException]. The log is not checked: it is never shown, and its pages are not read.
  Future<PushReview> review(
    String project,
    String name, {
    String? upstream,
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  }) async {
    final said = await _session.call(
      (transport) => contract.GateClient(transport).review(
        contract.ReviewRequest(
          project: project,
          name: name,
          upstream: upstream,
          against: against,
          repository: repository,
          ignoreLineEndings: ignoreLineEndings == true ? true : null,
        ),
      ),
    );
    final review = PushReview(
      diff: said.diff,
      log: said.log,
      files: said.files.map(ReviewFile.from).toList(),
      asked: said.asked,
      commits: said.commits?.map(ReviewCommit.from).toList(),
      commit: said.commit == '' ? null : said.commit,
      cut: readOrNull(said.cut, ReviewCut.from),
      paged: readOrNull(said.paged, ReviewPaged.from),
      outsideSources: said.outsideSources ?? const <String>[],
      protection: RecordedProtection(weaker: said.weaker, runtime: said.runtime, lacks: said.lacks),
    );
    final paged = review.paged;
    if (paged != null) {
      void held(String part, int count, int size, int? next) {
        if (count > size) throw FormatException('Review holds more $part than paged says there are');
        if ((next == null) != (count == size)) {
          throw FormatException('Review.paged names a next page of $part that does not match what it holds');
        }
      }

      held('files', review.files.length, paged.files, paged.filesNext);
      held('commits', review.commits?.length ?? 0, paged.commits, paged.commitsNext);
      // A cut diff says itself that it is not whole, and its size is not the one the pages count.
      if (review.cut == null) held('diff', utf8.encode(review.diff).length, paged.diffBytes, paged.diffNext);
    }
    return review;
  }

  /// How many findings and review threads are open on the waiting push [name] in [repository] at [commit], and how far
  /// each check run got. The machine names no default repository for it, so [repository] is always sent.
  ///
  /// Refused, as [review] is, with `NoSuchPush` or `MovedSinceReview`; a machine without it answers
  /// [FeatureNotSupported], and an answer without its counts is a [FormatException], never zeros.
  Future<ReviewSummary> reviewSummary(
    String project,
    String name, {
    required String repository,
    required String commit,
  }) async => ReviewSummary.from(
    await _session.call(
      (transport) => contract.GateClient(transport).reviewSummary(
        contract.ReviewSummaryRequest(project: project, repository: repository, name: name, commit: commit),
      ),
    ),
  );

  /// One more page of a part of [name]'s review, for [commit], read [against] as `Review.paged.base` names it,
  /// from [from]: a position the machine gave. [part] is `files`, `commits`, `log` or `diff`.
  ///
  /// An answer without the part asked for, or with a next that is no whole number, is refused as a
  /// [FormatException]. A machine without `ReviewPage` answers [FeatureNotSupported].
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
  }) async {
    final said = await _session.call(
      (transport) => contract.GateClient(transport).reviewPage(
        contract.ReviewPageRequest(
          project: project,
          upstream: upstream,
          repository: repository,
          name: name,
          commit: commit,
          against: against,
          ignoreLineEndings: ignoreLineEndings,
          part: part,
          from: from,
        ),
      ),
    );
    switch (part) {
      case 'files':
        final files = said.files ?? (throw const FormatException('ReviewPage holds no files'));
        return (files: files.map(ReviewFile.from).toList(), commits: null, text: null, next: said.next);
      case 'commits':
        final commits = said.commits ?? (throw const FormatException('ReviewPage holds no commits'));
        return (files: null, commits: commits.map(ReviewCommit.from).toList(), text: null, next: said.next);
      default:
        final text = said.text ?? (throw FormatException('ReviewPage holds no text of $part'));
        return (files: null, commits: null, text: text, next: said.next);
    }
  }

  /// Brings a pending push to its target: into the checkout its task was started in, to the central forge, or to each
  /// repository of a checkout Porelo made.
  ///
  /// [branch] is null where the target's own is taken; at a forge the caller names it. Refused with
  /// [SourcePushRefused] where some repository did not get the work.
  Future<ForwardedPush> approve(
    String project,
    String name,
    String? branch, {
    String? upstream,
    String? repository,
    String? commit,
  }) async {
    try {
      return ForwardedPush.from(
        await _session.call(
          (transport) => contract.GateClient(transport).approve(
            contract.ApproveRequest(
              project: project,
              name: name,
              branch: branch,
              upstream: upstream,
              repository: repository,
              commit: commit,
            ),
          ),
        ),
      );
    } on DaemonRefusal catch (refusal) {
      throw SourcePushRefused.typed(refusal);
    }
  }

  /// Tries [refspec] with one ssh key alone, as a dry run: nothing is pushed and nothing is kept.
  /// [source] is `AGENT` (with [id] a fingerprint) or `FILE` (with [id] a path on the machine).
  Future<TriedPush> credentialTryPush(
    String project, {
    String? repository,
    required String refspec,
    required String source,
    required String id,
  }) async => TriedPush.from(
    await _session.call(
      (transport) => contract.GateClient(transport).credentialTryPush(
        contract.CredentialTryPushRequest(
          project: project,
          repository: repository,
          refspec: refspec,
          source: source,
          id: id,
        ),
      ),
    ),
  );

  /// Drops a pending push. The work stays in the mirror; only the request is gone.
  ///
  /// The task the work came from is told in its inbox, with [reason] when a person gave one. `told`
  /// is false when no task of that name has a mailbox any more, and null from a Porelo that does not
  /// say. `endUnkept` is the machine's sentence when the push's end could not be kept in its task's record.
  ///
  /// [reviewed] is the commit the person reviewed, as the review named it: the machine drops the push only while it
  /// still holds that commit, and refuses with `NewerPushWaits` otherwise, dropping nothing.
  Future<({bool? told, String? endUnkept})> reject(
    String project,
    String name, {
    required String reviewed,
    String? upstream,
    String? repository,
    String? reason,
  }) async {
    final said = await _session.call(
      (transport) => contract.GateClient(transport).reject(
        contract.RejectRequest(
          project: project,
          name: name,
          reviewed: reviewed,
          upstream: upstream,
          repository: repository,
          reason: reason == null || reason.trim().isEmpty ? null : reason.trim(),
        ),
      ),
    );
    return (told: said.told, endUnkept: endUnkeptOf(said.endUnkept));
  }

  /// How the gate's record of the push at [place] stands: its decision, and the task that rejected it, if one did.
  ///
  /// Asked once a push has left the list of waiting ones. The task is left to the machine, which at a gate
  /// push takes the one that pushed.
  Future<PushEnd> reviewOpen(String project, RunPlace place) async => PushEnd.from(
    await _session.call(
      (transport) =>
          contract.GateClient(transport)
              .reviewOpen(contract.ReviewOpenRequest(project: project, place: place.toWire())),
    ),
  );

  /// Pending work [name] at [project]'s gate as a git bundle: what is on the pending ref and not on
  /// [branch]. Refused as [BundleTooLarge] above what one reply may carry.
  Future<({List<int> bundle, int bytes})> pendingBundle(
    String project,
    String name, {
    String? repository,
    String? branch,
  }) async {
    final said = await _merging(
      () => _session.call(
        (transport) => contract.GateClient(transport).pendingBundle(
          contract.PendingBundleRequest(project: project, repository: repository, name: name, branch: branch),
        ),
      ),
    );
    final List<int> bundle;
    try {
      bundle = base64.decode(said.bundle);
    } on FormatException {
      // Said as the machine answering wrongly, which a review shows, rather than thrown past it.
      throw const DaemonRefusal('PendingBundle', <String, dynamic>{'message': 'the bundle it sent is not base64'});
    }
    return (bundle: bundle, bytes: said.bytes);
  }

  /// Prepares, on the person's own computer, the merge of the work [name] of [project] that another machine handed out as
  /// [bundle], to be signed with a key that never leaves this one: what it would be, with nothing signed or pushed.
  /// [commit] is the full commit the bundle must hold, [address] the repository's https address; it goes onto that
  /// repository's default branch. Refused as a [SignedMergeRefusal].
  Future<PreparedMerge> signedMergePrepare(
    String project,
    String name, {
    required String commit,
    required List<int> bundle,
    required String address,
  }) => _merging(
    () async => PreparedMerge.from(
      await _session.call(
        (transport) => contract.GateClient(transport).signedMergePrepare(
          contract.SignedMergePrepareRequest(
            project: project,
            name: name,
            commit: commit,
            bundle: base64.encode(bundle),
            address: address,
          ),
        ),
        within: SourcesApi.asksOutside,
      ),
    ),
  );

  /// How long [signedMergeMake] may go unanswered: the daemon waits two minutes for a person at their key, and fetches
  /// and pushes around it. Both grow with the machine's factor for services.
  static const signsWithin = Duration(minutes: 6);

  /// Makes the merge [prepared] says, of exactly its two commits, signed with the key [fingerprint] names, and pushes
  /// it: the merge's full commit and the branch it stands on. Refused as a [SignedMergeRefusal]; one that ends as
  /// [Disconnected] may have been pushed all the same.
  Future<({String merge, String branch})> signedMergeMake(PreparedMerge prepared, {required String fingerprint}) =>
      _merging(() async {
        final said = await _session.call(
          (transport) => contract.GateClient(transport).signedMergeMake(
            contract.SignedMergeMakeRequest(
              preparation: prepared.preparation,
              commit: prepared.commit,
              branchCommit: prepared.branchCommit,
              fingerprint: fingerprint,
            ),
          ),
          within: signsWithin,
          use: const RelayUse.stream(),
        );
        return (merge: said.merge, branch: said.branch);
      });

  /// What [ask] answers, a refusal of a signed merge as what it says.
  static Future<A> _merging<A>(Future<A> Function() ask) async {
    try {
      return await ask();
    } on DaemonRefusal catch (refusal, trace) {
      Error.throwWithStackTrace(SignedMergeRefusal.typed(refusal), trace);
    }
  }

  /// Clears pending work [name] once [branch] on the upstream holds its commit, fetched with the
  /// machine's own key. Not landed changes nothing, and `detail` says why. `endUnkept` is the machine's sentence when
  /// the push's end could not be kept in its task's record.
  Future<({bool landed, String commit, String detail, String? endUnkept})> landed(
    String project,
    String name, {
    String? repository,
    required String branch,
  }) async {
    final said = await _session.call(
      (transport) =>
          contract.GateClient(transport)
              .landed(contract.LandedRequest(project: project, repository: repository, name: name, branch: branch)),
    );
    return (landed: said.landed, commit: said.commit, detail: said.detail, endUnkept: endUnkeptOf(said.endUnkept));
  }
}
