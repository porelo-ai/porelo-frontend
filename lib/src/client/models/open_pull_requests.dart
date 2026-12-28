import 'package:porelo_contracts_daemon/task_control.dart' as contract;

/// One pull request open from a branch of a checkout's own repository.
class OpenPullRequest {
  /// Constructor taking its number and address, and the rest where the machine says it.
  const OpenPullRequest(
    this.number, {
    required this.url,
    this.title = '',
    this.target,
    this.reviewedBy,
    this.beingReviewed = false,
  });

  /// As the machine lists it.
  factory OpenPullRequest.from(contract.CheckoutPullRequest said) => OpenPullRequest(
    said.number,
    url: said.url,
    title: said.title,
    target: said.target,
    reviewedBy: said.task,
    beingReviewed: said.working,
  );

  /// Its number at the forge.
  final int number;

  /// Its address, which names it for a start.
  final String url;

  /// Its title; empty where it has none.
  final String title;

  /// The branch it goes into; null where the forge does not say.
  final String? target;

  /// The task of this checkout that reviews it; null where none does.
  final String? reviewedBy;

  /// Whether that task's agent works now.
  final bool beingReviewed;
}

/// One page of the pull requests open from a branch, newest first. It may be empty and still have a cursor, as the
/// machine reads every branch's and answers this one's.
typedef PageOfOpenPullRequests = ({List<OpenPullRequest> rows, String? cursor});
