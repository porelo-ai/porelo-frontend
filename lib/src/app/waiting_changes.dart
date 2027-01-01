import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'fleet_model.dart' show FleetModel, Reachability;
import 'gate.dart' show PushTooLarge;
import 'host_token.dart' show httpsAddressOf;
import 'lost_contact.dart';
import 'machine_functions.dart';
import 'machines.dart';
import 'merge_by_git.dart';
import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'shown_text.dart' show endUnkeptSaid, lineWhole;
import 'start_work.dart' show sameAddress;

/// The Porelo on this computer that would sign, or why there is none to ask.
typedef SignsHere = ({MakesSignedMerges? backend, String whyNot});

/// The Porelo on this computer, as [machines] watches it now.
SignsHere signsHere(Machines machines) {
  final here = machines.all.where((each) => each.isHere).firstOrNull;
  final fleet = here == null ? null : machines.watching(here);
  if (fleet == null) return (backend: null, whyNot: 'No Porelo on this computer is watched here.');
  if (fleet.reachability != Reachability.connected) {
    return (backend: null, whyNot: 'No Porelo answers on this computer.');
  }
  if (!hasPart(fleet, MachinePart.signedMerge)) {
    return (backend: null, whyNot: 'The Porelo on this computer has no gate, which makes the merge.');
  }
  return switch (fleet.backend) {
    final MakesSignedMerges signs => (backend: signs, whyNot: ''),
    _ => (backend: null, whyNot: _tooOld),
  };
}

const _tooOld = 'The Porelo on this computer is older than signed merges.';

/// Where one waiting change stands on its way onto the project's branch.
sealed class MergeStep {
  const MergeStep(this.change);

  /// The change.
  final PendingPush change;
}

/// It is fetched from its machine and tried on this computer.
final class MergeReading extends MergeStep {
  /// Constructor taking the change.
  const MergeReading(super.change);
}

/// This computer's Porelo said what the merge would be; it can be signed once a key is chosen.
final class MergeShown extends MergeStep {
  /// Constructor taking what it said, who said it and the key chosen, null while the person has to.
  const MergeShown(super.change, this.prepared, this.by, {this.key});

  /// What the merge would be.
  final PreparedMerge prepared;

  /// Who prepared it, who alone can make it.
  final MakesSignedMerges by;

  /// The key it would be signed with.
  final MergeKey? key;
}

/// It is being signed and pushed; the key may wait for its person.
final class MergeSigning extends MergeStep {
  /// Constructor taking what is signed.
  const MergeSigning(super.change, this.prepared);

  /// What the merge will be.
  final PreparedMerge prepared;
}

/// The machine is asked whether the branch holds the change.
final class MergeAskingLanded extends MergeStep {
  /// Constructor taking the change.
  const MergeAskingLanded(super.change);
}

/// Why a change is taken to be on the branch.
enum PushedBy {
  /// This computer's Porelo said that it pushed the merge.
  porelo,

  /// Its answer was lost, so the merge may be pushed or not.
  perhaps,

  /// The person said so.
  person,

  /// This computer's Porelo found it there before any merge was made.
  already,
}

/// Its merge is pushed, or may be, and the machine still lists it.
final class MergeStillListed extends MergeStep {
  /// Constructor taking where it was pushed and what is known of it.
  const MergeStillListed(super.change, {required this.branch, required this.by, required this.said});

  /// The branch it was pushed to.
  final String branch;

  /// Who says it was pushed.
  final PushedBy by;

  /// What the machine said last, or why it could not be asked.
  final String said;
}

/// It was not taken; nothing was pushed.
final class MergeRefused extends MergeStep {
  /// Constructor taking why.
  const MergeRefused(super.change, this.said);

  /// Why, in words.
  final String said;
}

/// It is taken by hand with git; the person says when it is pushed.
final class MergeByHand extends MergeStep {
  /// Constructor taking why and the branch, null while the person has to name it.
  const MergeByHand(super.change, this.why, {this.branch});

  /// Why not by the button.
  final String why;

  /// The branch it goes onto.
  final String? branch;
}

/// The person says it is pushed, and has to name the branch.
final class MergeBranchAsked extends MergeStep {
  /// Constructor taking the change, and what was found before the branch is asked for.
  const MergeBranchAsked(super.change, {this.said = ''});

  /// What was found, or empty.
  final String said;
}

/// The changes to a project's own repository that wait at one machine's gate, taken by the Porelo on this computer:
/// it shows what would be merged, signs it with the person's key and pushes it. The window signs and pushes nothing.
///
/// One change is on its way at a time, and no answer of one is ever taken for another's.
class WaitingChanges extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking the machine where the changes wait, how it is called and how git here reaches it, what signs on
  /// this computer, the address of the project's repository, and the project's name, else found by that address.
  WaitingChanges({
    required this._waiting,
    required this.machineName,
    required this.reach,
    required this._here,
    required this.address,
    this.project,
    this.fleet,
  });

  final FleetBackend _waiting;
  final SignsHere Function() _here;

  /// The machine the changes wait at, as the person calls it.
  final String machineName;

  /// The machine's model, which says what protection it lacks; null where it is not watched.
  final FleetModel? fleet;

  /// How git on this computer reaches that machine.
  final GitReach reach;

  /// The address of the project's repository, as the organization or the forge's list names it.
  final String address;

  /// The project's name; null until it was found by [address].
  String? project;

  /// The changes waiting; null before they were read.
  List<PendingPush>? changes;

  /// Why the changes could not be read, or null.
  String? problem;

  /// What was done, in order, in words.
  final List<String> done = <String>[];

  /// Where the one change on its way stands, or null.
  MergeStep? step;

  bool _loading = false;
  bool _closed = false;

  /// Changes a merge of was sent, by name and commit: never made again before the machine was asked whether they landed.
  final Map<String, ({String branch, PushedBy by})> _sent = <String, ({String branch, PushedBy by})>{};

  static String _keyOf(PendingPush change) => '${change.name} ${change.commit}';

  /// Whether something is asked, so nothing else can be.
  bool get busy =>
      _loading ||
      switch (step) {
        MergeReading() || MergeSigning() || MergeAskingLanded() => true,
        _ => false,
      };

  /// Whether a key is waited for, so the dialog has to stay.
  bool get signing => step is MergeSigning;

  /// Whether a push of [change]'s merge was made or told, and its machine has not confirmed it.
  bool pushUnconfirmed(PendingPush change) => _sent.containsKey(_keyOf(change));

  /// Whether [change] can be read and signed: not once its merge is known to be pushed.
  bool canBeRead(PendingPush change) => _sent[_keyOf(change)]?.by != PushedBy.porelo;

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  void _to(MergeStep? next) {
    if (_closed) return;
    step = next;
    notifyListeners();
  }

  /// Reads what waits at the machine's gate for the project's own repository.
  Future<void> load() async {
    if (busy) return;
    _loading = true;
    problem = null;
    notifyListeners();
    try {
      final read = await _read();
      if (_closed) return;
      changes = read;
      // A step about a change that no longer waits says nothing any more.
      if (step case final now? when !read.any((each) => _keyOf(each) == _keyOf(now.change))) step = null;
    } on Object catch (error) {
      problem = _words(error, machineName);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<List<PendingPush>> _read() async {
    final all = await _waiting.projects();
    final named = project;
    final found = named == null
        ? all.where(_isAtTheAddress).toList()
        : all.where((each) => each.name == named).toList();
    if (found.length != 1) {
      throw _Said(
        found.isEmpty
            ? '$machineName has no project ${named == null ? 'of this repository' : saidShown(named)}, so nothing waits there for it.'
            : '$machineName has several projects of this repository. Open the change from the project.',
      );
    }
    final name = found.single.name;
    // Asked by the project's name, as every gate call takes it.
    final waiting = (await _waiting.gateOf(name)).pending;
    project = name;
    return waiting;
  }

  bool _isAtTheAddress(Project each) =>
      each.repositoryStates.any((repository) => repository.own && sameAddress(repository.upstream, address));

  /// Reads [change]: what this computer's Porelo says merging it would be. One whose merge may be pushed is asked of
  /// its machine first, and read only where that answered that it did not land.
  Future<void> read(PendingPush change) async {
    final name = project;
    if (busy || name == null || !canBeRead(change)) return;
    if (_sent[_keyOf(change)] case final sent?) {
      if (await _tell(change, sent.branch, sent.by) != false) return;
      if (_closed) return;
    }
    _to(MergeReading(change));
    final here = _here();
    final signs = here.backend;
    if (signs == null) return _byHand(change, here.whyNot);
    final https = _httpsAddress;
    if (https == null) {
      return _byHand(change, 'The project’s address, ${addressShown(address) ?? addressNotShown}, is none over https.');
    }
    var asked = machineName;
    try {
      final handed = await _waiting.pendingBundle(name, change.name);
      if (_closed) return;
      asked = _thisComputer;
      final prepared = await signs.signedMergePrepare(
        name,
        change.name,
        commit: change.commit,
        bundle: handed.bundle,
        address: https,
      );
      if (_closed) return;
      if (prepared.commit != change.commit) {
        return _to(
          MergeRefused(change, '$_thisComputer read another commit than the one waiting, so it is not taken.'),
        );
      }
      final keys = prepared.keys;
      if (keys.isEmpty) return await _byHand(change, '$_thisComputer names no key to sign with.');
      // It said just now that the branch does not hold the change.
      _sent.remove(_keyOf(change));
      _to(
        MergeShown(
          change,
          prepared,
          signs,
          key: keys.where((each) => each.configured).firstOrNull ?? (keys.length == 1 ? keys.single : null),
        ),
      );
    } on Object catch (error) {
      if (_closed) return;
      await _notRead(change, error, asked);
    }
  }

  Future<void> _notRead(PendingPush change, Object error, String asked) async {
    final words = _words(error, asked);
    switch (error) {
      case BundleTooLarge() || MergeTooLarge() || NoSigningKey():
        await _byHand(change, words);
      case FeatureNotSupported() when asked == _thisComputer:
        await _byHand(change, _tooOld);
      case Disconnected(reason: DisconnectionReason.socketUnavailable) when asked == _thisComputer:
        await _byHand(change, words);
      case AlreadyUpstream():
        final branch = await _defaultBranch();
        _to(
          branch == null
              ? MergeBranchAsked(change, said: words)
              : MergeStillListed(change, branch: branch, by: PushedBy.already, said: words),
        );
      case MovedSinceReview():
        // The list named the older commit, so the next reading is of the one that waits now.
        try {
          final read = await _read();
          if (!_closed) changes = read;
        } on Object catch (lost) {
          if (!_closed) problem = _words(lost, machineName);
        }
        _to(MergeRefused(change, words));
      default:
        _to(MergeRefused(change, words));
    }
  }

  /// Chooses [key] to sign the change shown with.
  void choose(MergeKey key) {
    if (step case MergeShown(:final change, :final prepared, :final by) when prepared.keys.contains(key)) {
      _to(MergeShown(change, prepared, by, key: key));
    }
  }

  /// Has the merge shown made of exactly the two commits shown, signed with the key chosen, and pushed; then tells the
  /// machine. An answer that was lost is asked of the machine and never made up for by a second merge.
  Future<void> take() async {
    final shown = step;
    if (shown is! MergeShown) return;
    final MergeShown(:change, :prepared, :by, :key) = shown;
    if (key == null) return;
    _to(MergeReading(change));
    final moved = await _whyNotAsRead(change);
    if (_closed) return;
    if (moved != null) return _to(MergeRefused(change, moved));
    _to(MergeSigning(change, prepared));
    final ({String merge, String branch}) made;
    try {
      made = await by.signedMergeMake(prepared, fingerprint: key.fingerprint);
    } on Object catch (error) {
      if (_closed) return;
      final words = _words(error, _thisComputer);
      switch (error) {
        case NoSigningKey() || FeatureNotSupported():
          // No key is waited for any more, so the dialog may be closed while the branch is asked for.
          _to(MergeReading(change));
          return _byHand(change, error is NoSigningKey ? words : _tooOld);
        case SignedMergeRefusal() || DaemonRefusal(name: 'InvalidParameter' || 'VaultLocked'):
          return _to(MergeRefused(change, words));
        default:
          // Whatever does not say that nothing was pushed leaves it open.
          _sent[_keyOf(change)] = (branch: prepared.branch, by: PushedBy.perhaps);
          await _tell(change, prepared.branch, PushedBy.perhaps, before: words);
          return;
      }
    }
    if (_closed) return;
    _sent[_keyOf(change)] = (branch: made.branch, by: PushedBy.porelo);
    done.add(
      'Merged “${saidShown(change.subject)}” signed as ${saidShown(made.merge)} and pushed it to '
      '${saidShown(made.branch)}.',
    );
    await _tell(change, made.branch, PushedBy.porelo);
  }

  /// Why [change] is not signed as it was read: its machine holds another commit of it now, or none, or could not be
  /// asked. Null where it still waits as read.
  Future<String?> _whyNotAsRead(PendingPush change) async {
    final List<PendingPush> now;
    try {
      now = await _read();
    } on Object catch (error) {
      return '${_words(error, machineName)} So nothing was signed.';
    }
    if (_closed) return null;
    changes = now;
    final waits = now.where((each) => each.name == change.name).firstOrNull;
    if (waits == null) return 'It no longer waits at $machineName’s gate, so nothing was signed.';
    return waits.commit == change.commit
        ? null
        : 'The change moved to ${saidShown(waits.commit)} after this was read, so nothing was signed. Read it again.';
  }

  /// Takes the person's word that [change] is pushed, to [branch] or else to the repository's default branch, and asks
  /// the machine whether it landed there.
  Future<void> saidPushed(PendingPush change, {String? branch}) async {
    if (busy || project == null) return;
    final sent = _sent[_keyOf(change)];
    var onto = sent?.branch ?? branch?.trim();
    if (onto == null) {
      _to(MergeReading(change));
      onto = await _defaultBranch();
      if (_closed) return;
      if (onto == null) return _to(MergeBranchAsked(change));
    }
    if (!isBranchName(onto)) return;
    await _tell(change, onto, sent?.by ?? PushedBy.person);
  }

  /// Names the branch the change taken by hand goes onto, where the machine did not.
  void nameTheBranch(String branch) {
    final named = branch.trim();
    if (step case MergeByHand(:final change, :final why) when isBranchName(named)) {
      _to(MergeByHand(change, why, branch: named));
    }
  }

  /// The lines that take [change] onto [branch] with git, or why there are none.
  ({List<String> lines, String? whyNot}) byGit(PendingPush change, String branch) =>
      mergeByGit(change, branch: branch, reach: reach);

  /// Asks the machine whether [branch] holds [change]: true once it cleared it, false where it says not, and null
  /// where it could not be asked.
  Future<bool?> _tell(PendingPush change, String branch, PushedBy by, {String before = ''}) async {
    final name = project;
    if (name == null) return null;
    _to(MergeAskingLanded(change));
    MergeStillListed still(String said) =>
        MergeStillListed(change, branch: branch, by: by, said: <String>[if (before.isNotEmpty) before, said].join(' '));
    try {
      final told = await _waiting.landed(name, change.name, branch: branch);
      if (_closed) return null;
      if (!told.landed) {
        _to(still('$machineName says: ${saidShown(told.detail)}'));
        return false;
      }
      _sent.remove(_keyOf(change));
      done.add('“${saidShown(change.subject)}” is cleared at $machineName’s gate.${endUnkeptSaid(told.endUnkept)}');
      changes = <PendingPush>[
        for (final each in changes ?? const <PendingPush>[])
          if (_keyOf(each) != _keyOf(change)) each,
      ];
      _to(null);
      return true;
    } on Object catch (error) {
      _to(still(_words(error, machineName)));
      return null;
    }
  }

  Future<void> _byHand(PendingPush change, String why) async {
    final branch = await _defaultBranch();
    _to(MergeByHand(change, why, branch: branch));
  }

  /// The default branch as the machine where the change waits reads it; null where it does not say, never a guess.
  Future<String?> _defaultBranch() async {
    try {
      final said = (await _waiting.sources.repositoryBranches(BranchesOf.address(address))).defaultBranch;
      return said != null && isBranchName(said) ? said : null;
    } on Object {
      return null;
    }
  }

  /// [address] over https, as this computer's Porelo takes one: without a user, a query or a fragment; null for none.
  String? get _httpsAddress {
    final read = httpsAddressOf(address);
    final https = Uri.tryParse(read ?? '');
    final plain =
        https != null &&
        https.scheme == 'https' &&
        https.host.isNotEmpty &&
        https.userInfo.isEmpty &&
        !https.hasQuery &&
        !https.hasFragment;
    return plain ? read : null;
  }

  static const _thisComputer = 'This computer’s Porelo';

  /// [error] of [who] in words a person reads.
  static String _words(Object error, String who) => switch (error) {
    _Said(:final words) => words,
    final SignedMergeRefusal refusal => _refused(refusal, who),
    FeatureNotSupported() => '$who cannot do this: its Porelo is older than that.',
    final DaemonRefusal refusal when PushTooLarge.of(refusal) != null =>
      'Nothing was merged. ${PushTooLarge.of(refusal)!.words} It still waits, and its review page offers to reject it.',
    final DaemonRefusal refusal => '$who refused it: ${saidShown(_detailOf(refusal))}',
    final Disconnected lost => lostContact(lost, who),
    FormatException(:final message) => '$who answered what this window cannot read: ${saidShown(message)}',
    _ => '$who could not be asked.',
  };

  static String _detailOf(DaemonRefusal refusal) => switch (refusal.parameters) {
    {'detail': final String said} || {'message': final String said} when said.trim().isNotEmpty => said,
    _ => refusal.name,
  };

  static String _refused(SignedMergeRefusal refusal, String who) {
    String saying(String what, String detail) => detail.isEmpty ? what : '$what ${saidShown(detail)}';
    String size(int? bytes, int? limit) =>
        bytes == null || limit == null ? '' : ' It has $bytes bytes, and at most $limit fit.';
    return switch (refusal) {
      BundleTooLarge(:final bytes, :final limit) =>
        'The change is too large for $who to hand over.${size(bytes, limit)}',
      MergeTooLarge(:final bytes, :final limit) => 'The change is too large to be shown whole.${size(bytes, limit)}',
      MovedSinceReview() => 'The change was pushed again meanwhile. Read it again.',
      AlreadyUpstream() => 'The branch holds the change already.',
      MergeConflict(:final files) =>
        'It does not merge without a person’s hand. In conflict: '
            '${files == null || files.isEmpty ? '$who does not say which files' : files.map(lineWhole).join(', ')}.',
      NotTheProjectsRepository(:final address, :final expected) =>
        'Your organization names another repository for this project: ${addressShown(expected) ?? addressNotShown}, '
            'not ${addressShown(address) ?? addressNotShown}. Nothing was sent.',
      NoAuthor() => 'Neither git on this computer nor your card gives a name and an address for the merge.',
      MergeCredentialMissing(:final outcome, :final detail) => saying(
        'You have no credential on this computer that reaches the repository'
        '${outcome.isEmpty ? '' : ' (${saidShown(outcome)})'}.',
        detail,
      ),
      NoSigningKey(:final detail) => saying('There is no key to sign with on this computer.', detail),
      BranchMoved(:final branch, :final now) =>
        'The branch ${branch.isEmpty ? '' : '${saidShown(branch)} '}moved${now.isEmpty ? '' : ' to ${saidShown(now)}'} after this was read, so nothing was pushed. '
            'Read it again.',
      SigningFailed(:final detail) => saying('It was not signed, so nothing was pushed.', detail),
      PreparationGone() => 'What was read is no longer kept, so nothing was pushed. Read it again.',
      MergePushRefused(:final detail) => saying('The repository did not take the merge.', detail),
    };
  }
}

/// Words said as they are.
class _Said implements Exception {
  const _Said(this.words);

  final String words;
}
