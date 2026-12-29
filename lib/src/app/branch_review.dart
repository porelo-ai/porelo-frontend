import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'quiet_after_dispose.dart';
import 'start_sources.dart';

/// The pull requests open from the branch of the checkout a start goes out from, read page after page by itself.
///
/// **Ordinary work never waits for it.** What is read for a checkout or branch left meanwhile is dropped, and the
/// machine is told that nobody waits for it.
class BranchReview extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking how a page is asked for.
  BranchReview(this._page);

  final Future<PageOfOpenPullRequests> Function(
    String checkout,
    String branch, {
    String? cursor,
    Future<void>? abandoned,
  })
  _page;

  /// What a guarded review means, beside the choice.
  static const guarded = 'Its comments wait for your release and its commits for your approval.';

  /// What an online review means, beside the choice.
  static const online =
      'Comments signed with the task’s key go out at once; an unsigned one waits for you. The agent may change no code.';

  /// The class and what it means on the last step, where nothing before it names the agent.
  static String classWords({required bool online}) => online
      ? 'Online: comments signed with the task’s key go out at once, an unsigned one waits, and the agent may change no '
            'code.'
      : 'Guarded: the agent’s comments wait for your release and its commits for your approval.';

  /// Those found so far, newest first.
  List<OpenPullRequest> rows = const <OpenPullRequest>[];

  /// Whether more are still looked for.
  bool reading = false;

  /// Why they were not all read, in words without a full stop; null where they were.
  String? problem;

  ({String checkout, String branch})? _of;
  Completer<void>? _left;

  /// Reads those of [branch] of the checkout at [checkout], unless they are the ones here; with neither it holds none.
  void follow(String? checkout, String? branch) {
    final now = checkout == null || branch == null ? null : (checkout: checkout, branch: branch);
    if (now == _of) return;
    _of = now;
    unawaited(read());
  }

  /// Reads them anew.
  Future<void> read() async {
    _leave();
    final of = _of;
    rows = const <OpenPullRequest>[];
    problem = null;
    reading = of != null && !isDisposed;
    notifyListeners();
    if (of == null || !reading) return;
    final left = _left = Completer<void>();
    final asked = <String>{};
    String? cursor;
    try {
      do {
        final page = await _page(of.checkout, of.branch, cursor: cursor, abandoned: left.future);
        if (!identical(left, _left)) return;
        rows = List<OpenPullRequest>.unmodifiable(<OpenPullRequest>[
          ...rows,
          // A pull request opened meanwhile moves the pages on, so the same one may come twice.
          for (final each in page.rows)
            if (rows.every((there) => there.url != each.url)) each,
        ]);
        cursor = page.cursor;
        if (cursor != null && !asked.add(cursor)) throw const FormatException('the machine named the same page twice');
        notifyListeners();
      } while (cursor != null);
    } on FeatureNotSupported {
      if (!identical(left, _left)) return;
      problem = 'this machine runs a Porelo that does not serve this list yet';
    } on Object catch (error) {
      if (!identical(left, _left)) return;
      problem = refusedInShort(error);
    }
    _left = null;
    reading = false;
    notifyListeners();
  }

  void _leave() {
    if (_left case final left? when !left.isCompleted) left.complete();
    _left = null;
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }
}
