import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import '../wire/daemon_exception.dart';
import 'models.dart';

/// A feature this build has that the backend it is talking to does not.
///
/// Thrown instead of a raw error so a caller cannot mistake it for a failure: the interface
/// disables that one feature and keeps everything else. A backend is routinely older than the
/// interface pointed at it, and refusing to connect over one missing method would make a fleet
/// unusable during any upgrade.
class FeatureNotSupported implements Exception {
  /// The method the backend does not have.
  final String method;

  /// Constructor with the missing method.
  const FeatureNotSupported(this.method);

  @override
  String toString() => 'this machine\'s Porelo has no $method';
}

/// The machine could not start a sign-in of [agent], and says why: [reason] (`NO_SUCH_AGENT`, `UNSUPPORTED`,
/// `LOOPBACK_OVER_SSH`, `NO_CONFIG_DIRECTORY`, `ALREADY_SIGNED_IN`, `VAULT_LOCKED`, `FAILED`, or one this build does
/// not know), and [detail] in words, shown as it comes.
class SignInRefused extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  SignInRefused(DaemonRefusal refusal)
    : agent = '${refusal.parameters['agent'] ?? ''}',
      reason = '${refusal.parameters['reason'] ?? ''}',
      detail = '${refusal.parameters['detail'] ?? ''}',
      super(refusal.name, refusal.parameters);

  /// The agent it was asked to sign in.
  final String agent;

  /// Why not, as the machine names it; empty where it gave none.
  final String reason;

  /// Why not, in the machine's words; empty where it gave none.
  final String detail;
}

/// The machine holds no forge token of the person's for its host's forge, under the entry its own command writes:
/// [storeCommand] is that command, run on the machine by the person, never from here.
class MissingHostForgeToken extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  MissingHostForgeToken(DaemonRefusal refusal)
    : credential = '${refusal.parameters['credential'] ?? ''}',
      storeCommand = MissingCredential.plainWords(refusal.parameters['storeCommand']),
      super(refusal.name, refusal.parameters);

  /// The vault entry it looked for; a name, never a value.
  final String credential;

  /// The command that stores it, as its arguments; empty where the machine named none, or named one with a word
  /// that is no text, is empty, or holds a control or line separator: such a command is never offered to copy.
  final List<String> storeCommand;
}

/// The machine would not read its host forge's pull requests, and says why: [reason] (`settings`,
/// `vault-unreadable`, `not-carried`, `forge-token`, `forge`, `forge-answer`, `makers`, `bounds`, or one this build
/// does not know), and [message] in words, shown as it comes.
class HostPullRequestsRefused extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  HostPullRequestsRefused(DaemonRefusal refusal)
    : reason = '${refusal.parameters['reason'] ?? ''}',
      message = '${refusal.parameters['message'] ?? ''}',
      super(refusal.name, refusal.parameters);

  /// [refusal] as what it says, where it is one of the two a host forge's pull requests are refused with.
  static Object typed(Object refusal) => switch (refusal) {
    DaemonRefusal(name: 'MissingHostForgeToken') => MissingHostForgeToken(refusal),
    DaemonRefusal(name: 'HostPullRequestsRefused') => HostPullRequestsRefused(refusal),
    _ => refusal,
  };

  /// Why not, as the machine names it; empty where it gave none.
  final String reason;

  /// Why not, in the machine's words; empty where it gave none.
  final String message;
}

/// Some repositories of a task on several did not get the approved work: [sources] says what each got, null where the
/// machine's list could not be read whole. Those that got it keep it, and the approval stays pending.
class SourcePushRefused extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  SourcePushRefused(DaemonRefusal refusal)
    : push = '${refusal.parameters['name'] ?? ''}',
      sources = SourcePush.listOf(refusal.parameters['sources']),
      super(refusal.name, refusal.parameters);

  /// [refusal] as what it says, where it is this one.
  static Object typed(Object refusal) =>
      refusal is DaemonRefusal && refusal.name == 'SourcePushRefused' ? SourcePushRefused(refusal) : refusal;

  /// The push it was for, by name.
  final String push;

  /// What each repository got.
  final List<SourcePush>? sources;
}

/// A pull request list the machine gave in pages that do not fit together, or never end: [what] says how. Its watch
/// ends with it, and it is not asked for again until the person asks or the machine is reached anew.
class PullRequestsPagingBroken implements Exception {
  /// Constructor taking the project and what did not fit.
  const PullRequestsPagingBroken(this.project, this.what);

  /// The project whose pull requests were read.
  final String project;

  /// What did not fit, in words.
  final String what;

  @override
  String toString() => 'PullRequestsPagingBroken($project): $what';
}

/// A draft's bytes as the machine sent them do not match what `Shown` named: [what] says how. Nothing of them is
/// drawn or opened.
class DraftDiffers implements Exception {
  /// Constructor taking what did not match.
  const DraftDiffers(this.what);

  /// What did not match, in words.
  final String what;

  @override
  String toString() => 'DraftDiffers: $what';
}

/// [read] where it is [draft]'s size and SHA-256, as `Shown` named them; else [DraftDiffers].
Uint8List checkedDraftBytes(Uint8List read, ShownDraft draft) {
  if (read.length != draft.size) {
    throw DraftDiffers('the machine sent ${read.length} bytes of the ${draft.size} it named');
  }
  if (crypto.sha256.convert(read).toString() != draft.sha256) {
    throw const DraftDiffers('its SHA-256 is not the one the machine named');
  }
  return read;
}

/// The machine did not bring a host's `main` to central, and says why, as one of the answers `PushToCentral` names:
/// [kind] is the answer's name (`CentralVaultShut`, `MissingCentralToken`, `CentralTokenRefused`, `NothingToPush`,
/// `HostPushTokenUnavailable`, `CentralPushRefused`, `CentralPushUncertain`, `HostPushRefused`), and each field is
/// what it carried, read leniently: a field of another type is left empty, never guessed.
class CentralPushRefusal extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  CentralPushRefusal(DaemonRefusal refusal)
    : kind = refusal.name,
      unlock = _text(refusal.parameters['unlock']),
      unlockCommand = _command(refusal.parameters['unlockCommand']),
      credential = _text(refusal.parameters['credential']),
      storeCommand = _command(refusal.parameters['storeCommand']),
      repository = _text(refusal.parameters['repository']),
      reason = _text(refusal.parameters['reason']),
      branch = _text(refusal.parameters['branch']),
      forge = _text(refusal.parameters['forge']),
      status = switch (refusal.parameters['status']) {
        final int status => status,
        _ => null,
      },
      code = switch (refusal.parameters['code']) {
        final int code => code,
        _ => null,
      },
      pushed = _texts(refusal.parameters['pushed']),
      upToDate = _texts(refusal.parameters['upToDate']),
      super(refusal.name, refusal.parameters);

  /// The answers `PushToCentral` names; another refusal is passed on as it came.
  static const kinds = {
    'CentralVaultShut',
    'MissingCentralToken',
    'CentralTokenRefused',
    'NothingToPush',
    'HostPushTokenUnavailable',
    'CentralPushRefused',
    'CentralPushUncertain',
    'HostPushRefused',
  };

  /// [refusal] as what it says, where it is one of [kinds].
  static Object typed(Object refusal) =>
      refusal is DaemonRefusal && kinds.contains(refusal.name) ? CentralPushRefusal(refusal) : refusal;

  /// The answer's name.
  final String kind;

  /// How the shut vault opens: `init`, `passphrase`, `host`, `device`, or a later word; empty where not said.
  final String unlock;

  /// The command that opens it, as arguments; empty for the enrolled device, or where a word could not be shown.
  final List<String> unlockCommand;

  /// The vault entry of the central token; a name, never a value.
  final String credential;

  /// The command that stores the central token, as arguments; empty where none is offered.
  final List<String> storeCommand;

  /// The forge repository it stopped at; empty where not said.
  final String repository;

  /// Why, as the machine names it; empty where not said.
  final String reason;

  /// Where central's own `main` was brought for a merge in a task; empty where it was not.
  final String branch;

  /// The central forge that refused the token; empty where not said.
  final String forge;

  /// The HTTP status the forge refused it with, where said.
  final int? status;

  /// The host command's exit code, where said.
  final int? code;

  /// The repositories confirmed pushed before it stopped.
  final List<String> pushed;

  /// The repositories confirmed already at central before it stopped.
  final List<String> upToDate;

  static final _unsafe = RegExp('[\\x00-\\x1f\\x7f-\\x9f\\u2028\\u2029]');

  static String _text(Object? value) => value is String && !_unsafe.hasMatch(value) ? value.trim() : '';

  static List<String> _texts(Object? value) => [
    if (value is List)
      for (final each in value)
        if (_text(each) case final text when text.isNotEmpty) text,
  ];

  static List<String> _command(Object? value) => switch (value) {
    final List<dynamic> words when words.isNotEmpty && words.every((word) => _text(word).isNotEmpty) =>
      words.cast<String>().toList(),
    _ => const <String>[],
  };
}

/// Repositories of a start cannot take part: nothing was made. [checks] says which and why, as `CanStart` would.
class SourcesRefused extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  SourcesRefused(DaemonRefusal refusal)
    : checks = SourceCheck.allOf(refusal.parameters['sources']),
      super(refusal.name, refusal.parameters);

  /// What the machine found about each repository.
  final List<SourceCheck> checks;
}

/// The new checkout cannot be made where it was asked for: nothing was made.
class CheckoutRefused extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  CheckoutRefused(DaemonRefusal refusal)
    : reason = '${refusal.parameters['reason'] ?? ''}',
      detail = '${refusal.parameters['detail'] ?? ''}',
      super(refusal.name, refusal.parameters);

  /// Why not, as the machine names it (see [Readiness.checkoutReason]).
  final String reason;

  /// Why not, in the machine's words.
  final String detail;
}

/// The machine cannot show a folder, or finds no checkout in it.
class FolderRefused extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  FolderRefused(DaemonRefusal refusal)
    : path = '${refusal.parameters['path'] ?? ''}',
      reason = '${refusal.parameters['reason'] ?? ''}',
      super(refusal.name, refusal.parameters);

  /// The folder that was named.
  final String path;

  /// Why not: `NOT_THERE`, `NO_FOLDER`, `NO_ACCESS` or `NO_CHECKOUT`, or one this build does not know.
  final String reason;
}

/// The address does not hold the subtree, or could not be asked; nothing was kept.
class NotThatSource extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  NotThatSource(DaemonRefusal refusal)
    : address = '${refusal.parameters['address'] ?? ''}',
      detail = '${refusal.parameters['detail'] ?? ''}',
      super(refusal.name, refusal.parameters);

  /// The address that was given.
  final String address;

  /// Which of the two it is, in the machine's words.
  final String detail;
}

/// The reading of a list is no longer kept on the machine: it is asked anew without it.
class ForgeReadingGone extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  ForgeReadingGone(DaemonRefusal refusal) : super(refusal.name, refusal.parameters);
}

/// The checkout holds work that is not committed, so nothing in it was changed.
class CheckoutNotClean extends DaemonRefusal {
  /// Constructor taking the refusal as it came.
  CheckoutNotClean(DaemonRefusal refusal)
    : files = switch (refusal.parameters['files']) {
        final List<dynamic> files => files.whereType<String>().toList(growable: false),
        _ => const <String>[],
      },
      super(refusal.name, refusal.parameters);

  /// The files that are not committed, as the machine names them.
  final List<String> files;
}

/// [error] as what it says, where it is a refusal about the repositories of a start or of a checkout.
Object sourceRefusal(Object error) => switch (error) {
  DaemonRefusal(name: 'SourcesRefused') => SourcesRefused(error),
  DaemonRefusal(name: 'CheckoutRefused') => CheckoutRefused(error),
  DaemonRefusal(name: 'FolderRefused') => FolderRefused(error),
  DaemonRefusal(name: 'NotThatSource') => NotThatSource(error),
  DaemonRefusal(name: 'ForgeReadingGone') => ForgeReadingGone(error),
  DaemonRefusal(name: 'CheckoutNotClean') => CheckoutNotClean(error),
  _ => error,
};

/// Work of another machine was not merged and signed on the person's own computer, or not handed out for it, and says
/// why, as one of the errors `PendingBundle`, `SignedMergePrepare` and `SignedMergeMake` name. Each carries what the
/// machine sent, a text it did not send as empty and a number as null, never guessed.
sealed class SignedMergeRefusal extends DaemonRefusal {
  SignedMergeRefusal(DaemonRefusal refusal) : super(refusal.name, refusal.parameters);

  /// [refusal] as what it says, where it is one of these.
  static DaemonRefusal typed(DaemonRefusal refusal) => switch (refusal.name) {
    'BundleTooLarge' => BundleTooLarge(refusal),
    'MovedSinceReview' => MovedSinceReview(refusal),
    'AlreadyUpstream' => AlreadyUpstream(refusal),
    'MergeConflict' => MergeConflict(refusal),
    'MergeTooLarge' => MergeTooLarge(refusal),
    'NotTheProjectsRepository' => NotTheProjectsRepository(refusal),
    'NoAuthor' => NoAuthor(refusal),
    'MergeCredentialMissing' => MergeCredentialMissing(refusal),
    'NoSigningKey' => NoSigningKey(refusal),
    'BranchMoved' => BranchMoved(refusal),
    'SigningFailed' => SigningFailed(refusal),
    'PreparationGone' => PreparationGone(refusal),
    'MergePushRefused' => MergePushRefused(refusal),
    _ => refusal,
  };

  String _text(String name) => switch (parameters[name]) {
    final String said => said.trim(),
    _ => '',
  };

  int? _count(String name) => switch (parameters[name]) {
    final int said => said,
    _ => null,
  };
}

/// The machine that holds the work cannot hand it out: its bundle is larger than one message.
class BundleTooLarge extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  BundleTooLarge(super.refusal);

  /// How large it is.
  int? get bytes => _count('bytes');

  /// The most it may have.
  int? get limit => _count('limit');
}

/// The bundle holds another commit than the one named.
class MovedSinceReview extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  MovedSinceReview(super.refusal);

  /// The commit it holds.
  String get now => _text('now');
}

/// The branch holds the work already: there is nothing to merge.
class AlreadyUpstream extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  AlreadyUpstream(super.refusal);
}

/// The work does not merge onto the branch without a person's hand.
class MergeConflict extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  MergeConflict(super.refusal);

  /// The files in conflict; null where the machine's list could not be read whole.
  List<String>? get files => switch (parameters['files']) {
    final List<dynamic> files when files.every((each) => each is String) => files.cast<String>().toList(
      growable: false,
    ),
    _ => null,
  };
}

/// The bundle, or what the person would have to see, is larger than one message.
class MergeTooLarge extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  MergeTooLarge(super.refusal);

  /// How large it is.
  int? get bytes => _count('bytes');

  /// The most it may have.
  int? get limit => _count('limit');
}

/// The person's organization names another repository for the project; no credential was used.
class NotTheProjectsRepository extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  NotTheProjectsRepository(super.refusal);

  /// The repository that was named.
  String get address => _text('address');

  /// The one the organization names.
  String get expected => _text('expected');
}

/// Neither git nor the person's card gives a name and an address for the merge's author.
class NoAuthor extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  NoAuthor(super.refusal);
}

/// No credential of the person reaches the repository.
class MergeCredentialMissing extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  MergeCredentialMissing(super.refusal);

  /// How it stands, as `CredentialCheck` names it.
  String get outcome => _text('outcome');

  /// What to do, in the machine's words.
  String get detail => _text('detail');
}

/// No ssh agent was reached, or it serves no key that can sign.
class NoSigningKey extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  NoSigningKey(super.refusal);

  /// Which of the two, and what to do, in the machine's words.
  String get detail => _text('detail');
}

/// The branch is no longer at the commit shown; nothing was pushed.
class BranchMoved extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  BranchMoved(super.refusal);

  /// The branch.
  String get branch => _text('branch');

  /// The commit it stands at.
  String get now => _text('now');
}

/// The merge was not signed, or not by the key chosen, or not in time; nothing was pushed.
class SigningFailed extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  SigningFailed(super.refusal);

  /// Which of them, in the machine's words.
  String get detail => _text('detail');
}

/// The preparation was used, is over, or went with a restart of the daemon.
class PreparationGone extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  PreparationGone(super.refusal);
}

/// The repository did not take the merge, for another reason than a moved branch.
class MergePushRefused extends SignedMergeRefusal {
  /// Constructor taking the refusal as it came.
  MergePushRefused(super.refusal);

  /// Why, in Porelo's own words.
  String get detail => _text('detail');
}
