import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'shown_text.dart';
import 'start_work.dart';

/// One directory of a checkout that a start asks about: what the checkout says of it, and what holds or warns it.
class SubtreeRow {
  /// Constructor taking the directory, its subtree where the checkout named one, and its checks.
  const SubtreeRow(this.directory, {required this.checks, this.subtree});

  /// The directory in the checkout, as the machine names it.
  final String directory;

  /// What the checkout says of it; null for a submodule, or for a check of a directory the checkout named no subtree
  /// for.
  final Subtree? subtree;

  /// What the machine found of it, and what its own subtree already says against a start.
  final List<SourceCheck> checks;

  /// Whether it holds the start.
  bool get holds => checks.any((each) => !each.ready);
}

/// What was last said of something done to one directory.
typedef SaidOfASubtree = ({String words, bool wrong});

/// The subtrees of the checkout a start works in, on this computer or in a WSL distribution on it: read for
/// the repository chosen, their addresses kept and forgotten, and a moved one brought up to its source.
///
/// It follows [StartWork] while it lives and holds its choice of a repository through [StartWork.subtreesProblem].
class CheckoutSubtrees extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking the start it follows, and the folder the start is chosen from, null where it is from none. With
  /// [_onlyFromAFolder] nothing else is followed, as on a server, whose copies of repositories are nobody's checkouts.
  CheckoutSubtrees(this._starting, {this._folderHere, this._onlyFromAFolder = false}) {
    _starting
      ..subtreesProblem = _whyHeld
      ..addListener(follow);
    follow();
  }

  final StartWork _starting;
  final String? Function()? _folderHere;
  final bool _onlyFromAFolder;

  /// The repositories the machine has no copy of yet: of a checkout here it then says what its folder holds.
  final _withoutACopy = <CheckoutAt>{};

  FleetBackend? _on;
  _OneCheckout? _now;

  /// Every checkout chosen while the form is open: a pull goes on though another repository is chosen meanwhile.
  final _all = <CheckoutAt, _OneCheckout>{};

  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    _starting.removeListener(follow);
    if (_starting.subtreesProblem == _whyHeld) _starting.subtreesProblem = null;
    _letGo();
    super.dispose();
  }

  void _letGo() {
    for (final each in _all.values) {
      unawaited(each.pull?.cancel());
    }
    _all.clear();
  }

  /// Follows the start to the checkout it works in now; what was asked about the one before lands nowhere.
  void follow() {
    final on = _starting.openedOn;
    final project = _starting.startsIn;
    final repository = _starting.repository;
    final same = identical(on, _on);
    if (!same) _withoutACopy.clear();
    CheckoutAt? at;
    if (on != null && offeredBy(on, PoreloFunction.projects) && project != null && !_starting.inANewCheckout) {
      final copy = repository == null ? null : CheckoutAt.repository(project, repository);
      final folder = _folderHere?.call();
      at = folder != null && (copy == null || _withoutACopy.contains(copy))
          ? CheckoutAt.path(folder)
          : folder == null && _onlyFromAFolder
          ? null
          : copy;
    }
    if (same && at == _now?.at) return;
    _now?.leave();
    if (!same) _letGo();
    _on = on;
    final now = _now = at == null ? null : _all[at] ??= _OneCheckout(at);
    if (now != null) unawaited(_read(now));
    notifyListeners();
  }

  /// What the checkout is called: its folder's name, or its repository's.
  String get checkoutName => switch (_now?.at) {
    CheckoutAt(:final path?) => path.split(RegExp(r'[/\\]')).last,
    CheckoutAt(:final repository?) => repository,
    _ => '',
  };

  /// Whether approved work goes back into the checkout whole, its subtrees with it, so that none of their repositories
  /// gets anything and nothing of them holds the start or waits to be confirmed: a guarded start in a checkout. Nor
  /// does an online review hand any on, since it changes no code.
  bool get goBackWithIt =>
      (!_starting.online || _starting.reviewing != null) &&
      (_folderHere?.call() != null || (_starting.readiness?.target?.intoACheckout ?? false));

  /// Whether the machine is being asked for the subtrees.
  bool get asking => _now?.asking ?? false;

  /// Why the subtrees could not be read, in words; null where they were, or where there is no checkout to hold any.
  String? get problem => _now?.problem;

  /// The directory something is being done to; null while nothing is.
  String? get acting => _now?.acting;

  /// Whether nothing can be done to a subtree now: one thing at a time changes a checkout or what is kept of it.
  bool get busy => _now == null || _now!.acting != null || _now!.asking || _now!.renewing;

  /// Whether the machine said, before it was asked, that the checkout holds subtrees.
  bool get known =>
      _now != null &&
      (_starting.project?.repositoryStates.any(
            (each) => each.name == _now!.at.repository && (each.subtrees?.isNotEmpty ?? false),
          ) ??
          false);

  /// The machine's checks of the start's one repository; empty while it said nothing of it.
  List<SourceCheck> get _checks =>
      _now == null ? const <SourceCheck>[] : _starting.readiness?.sources ?? const <SourceCheck>[];

  /// Every directory there is something to say of: the subtrees, the submodules beside them, and any other the machine
  /// checked.
  List<SubtreeRow> get rows {
    final checks = _checks;
    final listing = _now?.listing;
    final subtrees = listing?.subtrees ?? const <Subtree>[];
    final whole = goBackWithIt;
    List<SourceCheck> of(String directory, List<SourceOutcome> against) {
      final said = <SourceCheck>[
        for (final each in checks)
          if (each.directory == directory) each,
      ];
      return <SourceCheck>[
        ...said,
        for (final outcome in against)
          if (said.every((each) => each.outcome != outcome))
            SourceCheck(directory: directory, outcome: outcome, detail: ''),
      ];
    }

    final rows = <SubtreeRow>[
      for (final each in subtrees)
        SubtreeRow(
          each.directory,
          subtree: each,
          checks: of(each.directory, <SourceOutcome>[
            if (!whole) ...<SourceOutcome>[
              if (!each.squashed) SourceOutcome.notSquashed,
              if (each.address == null)
                SourceOutcome.addressUnknown
              else if (!each.addressConfirmed)
                SourceOutcome.addressUnconfirmed,
            ],
          ]),
        ),
      // A submodule refuses a start only beside a subtree.
      if (subtrees.isNotEmpty && !whole)
        for (final each in listing!.submodules)
          if (subtrees.every((subtree) => subtree.directory != each))
            SubtreeRow(each, checks: of(each, const <SourceOutcome>[SourceOutcome.submodule])),
    ];
    final named = <String>{for (final each in rows) each.directory};
    return <SubtreeRow>[
      ...rows,
      for (final each in checks)
        if (named.add(each.directory)) SubtreeRow(each.directory, checks: of(each.directory, const <SourceOutcome>[])),
    ];
  }

  /// Whether the machine says work can start but did not check every subtree the checkout holds.
  bool get unchecked {
    // Of a checkout it has no copy of yet the machine checks nothing before the start, which does.
    if (goBackWithIt || _now?.at.path != null || !(_starting.readiness?.ready ?? false)) return false;
    final checked = <String>{for (final each in _checks) each.directory};
    return (_now?.listing?.subtrees ?? const <Subtree>[]).any((each) => !checked.contains(each.directory));
  }

  /// Why the checkout's subtrees hold the start, or null where they do not.
  String? _whyHeld() {
    final now = _now;
    if (now == null) return null;
    if (now.acting case final directory?) {
      return now.pull == null
          ? 'Wait for the machine to answer about ${saidShown(directory)}.'
          : 'Wait until ${saidShown(directory)} is brought up to its source’s branch.';
    }
    if (now.renewing) return 'Wait for the machine to read the subtrees of the checkout again.';
    if (goBackWithIt) return null;
    if (now.listing == null && now.served && (now.asking || known)) {
      return now.problem == null
          ? 'Wait for the machine to read the subtrees of the checkout.'
          : 'The subtrees of the checkout could not be read. Try again.';
    }
    if (rows.any((each) => each.holds)) {
      return 'A directory of the checkout cannot take part as it stands; its row says why.';
    }
    return unchecked ? 'The machine did not check every subtree of the checkout. Ask it again.' : null;
  }

  /// What the field of [subtree]'s address holds: what was typed, else the address suggested.
  String addressIn(Subtree subtree) => _now?.typed[subtree.directory] ?? suggestedAddress(subtree) ?? '';

  /// The branch kept with the address in [subtree]'s field; null for the default one of an address typed over the
  /// suggestion, whose branch says nothing of another repository.
  String? branchIn(Subtree subtree) =>
      subtree.address == null || addressIn(subtree).trim() == suggestedAddress(subtree) ? subtree.branch : null;

  /// Takes what was typed as [directory]'s address. It is sent only by [keep].
  void typeAddress(String directory, String typed) {
    final now = _now;
    if (now == null) return;
    _starting.givenByThePerson = true;
    now.typed[directory] = typed;
    now.said.remove(directory);
    notifyListeners();
  }

  /// What was last said of something done to [directory]; null where nothing was.
  SaidOfASubtree? saidOf(String directory) => _now?.said[directory];

  /// Keeps on the machine the address and the branch [subtree]'s row shows; refused here where the address carries
  /// what must not be sent.
  Future<void> keep(Subtree subtree) async {
    final now = _now;
    if (now == null || busy || subtree.addressConfirmed) return;
    final directory = subtree.directory;
    final address = addressIn(subtree).trim();
    final branch = branchIn(subtree);
    final refused =
        whyNotAnAddress(address) ??
        (branch == null || saidShown(branch) == branch
            ? null
            : 'The name of its branch cannot be shown as it is, so it is not kept from here.');
    if (refused != null) {
      now.said[directory] = (words: refused, wrong: true);
      notifyListeners();
      return;
    }
    await _change(now, directory, () async {
      await _on!.sources.keepSubtreeSource(now.at, directory: directory, address: address, branch: branch);
      now.typed.remove(directory);
    });
  }

  /// Forgets on the machine what is kept for [directory].
  Future<void> forget(String directory) async {
    final now = _now;
    if (now == null || busy) return;
    await _change(now, directory, () async {
      await _on!.sources.forgetSubtreeSource(now.at, directory);
    });
  }

  Future<void> _change(_OneCheckout now, String directory, Future<void> Function() call) async {
    now
      ..acting = directory
      ..notPulled.remove(directory)
      ..said.remove(directory);
    notifyListeners();
    var changed = true;
    try {
      await call();
    } on NotThatSource catch (refusal) {
      changed = false;
      final detail = saidShown(refusal.detail);
      now.said[directory] = (
        words: 'Nothing was kept: ${detail.isEmpty ? 'the machine does not take this address for it.' : detail}',
        wrong: true,
      );
    } on Object catch (error) {
      // It may have come through all the same, so the checkout is read again.
      now.said[directory] = (words: 'The machine did not say that it did it: ${_saidBy(error)}', wrong: true);
    }
    now.acting = null;
    if (_gone) return;
    if (changed) return _renew(now);
    notifyListeners();
  }

  /// Whether [subtree]'s directory can be brought up to its source's branch: it moved on, its address is confirmed,
  /// and it is squashed as the pull would be.
  bool mayBringCurrent(Subtree subtree) => subtree.moved == true && subtree.addressConfirmed && subtree.squashed;

  /// The subtrees whose source moved on and that may be brought up to it, with those whose pull did not end well: gone
  /// without a word, such a one would read as current.
  List<Subtree> get behind => <Subtree>[
    for (final row in rows)
      if (row.subtree case final subtree?)
        if (mayBringCurrent(subtree) || (_now?.notPulled.contains(subtree.directory) ?? false)) subtree,
  ];

  /// Brings [subtree]'s directory up to its source's branch, where that moved on and its address is confirmed.
  void bringCurrent(Subtree subtree) {
    final now = _now;
    if (now == null || busy || !mayBringCurrent(subtree)) return;
    // Leaving the form ends the pull, so it asks first.
    _starting.givenByThePerson = true;
    final directory = subtree.directory;
    now.acting = directory;
    SubtreePull? last;
    void ended(SaidOfASubtree said) {
      now
        ..pull = null
        ..acting = null
        ..said[directory] = said;
      if (said.wrong) now.notPulled.add(directory);
      if (!_gone) unawaited(_renew(now));
    }

    now
      ..notPulled.remove(directory)
      ..said[directory] = (words: pullWords(null), wrong: false)
      ..pull = _pulling(now.at, directory).listen(
        (said) {
          // Only this directory was asked for: a word about another, or about none, says nothing of it.
          if (said.directory != directory) return;
          last = said;
          now.said[directory] = (words: pullWords(said), wrong: false);
          notifyListeners();
        },
        onError: (Object error) => ended((words: _notPulled(error), wrong: true)),
        onDone: () => ended((words: pullEndWords(last), wrong: !(last?.current ?? false))),
        cancelOnError: true,
      );
    notifyListeners();
  }

  Stream<SubtreePull> _pulling(CheckoutAt at, String directory) async* {
    yield* _on!.sources.pullSubtrees(at, <String>[directory]);
  }

  /// Reads the subtrees again and then asks whether work can start.
  Future<void> askAgain() async {
    final now = _now;
    if (now != null && !busy) await _renew(now);
  }

  /// After a change: what the machine said before is dropped, and it is asked for the subtrees and then for the start.
  Future<void> _renew(_OneCheckout now) async {
    if (!identical(now, _now)) return notifyListeners();
    now.renewing = true;
    _starting.dropTheAnswer();
    if (!await _read(now)) return;
    final read = now.reads;
    if (_starting.repository != null) await _starting.askAgain();
    if (_gone || read != now.reads) return;
    now.renewing = false;
    notifyListeners();
  }

  /// Reads the subtrees of [now]; answers whether the answer is still the one wanted.
  Future<bool> _read(_OneCheckout now) async {
    final mine = ++now.reads;
    now
      ..asking = true
      ..problem = null;
    notifyListeners();
    SubtreeListing? listing;
    String? problem;
    var served = true;
    try {
      listing = await _on!.sources.subtrees(now.at);
    } on FeatureNotSupported {
      // A machine older than subtrees starts as it did before them.
      served = false;
    } on DaemonRefusal catch (refusal) {
      // A repository worked on without a checkout here holds no subtree either.
      if (refusal.name != 'NoSuchCheckout' || known) {
        problem = _unread(refusal);
      } else if (!_gone && mine == now.reads && now.at.path == null && _folderHere?.call() != null) {
        _withoutACopy.add(now.at);
        follow();
        return false;
      }
    } on Object catch (error) {
      problem = _unread(error);
    }
    if (_gone || mine != now.reads) return false;
    now
      ..asking = false
      ..served = served
      ..listing = listing
      ..problem = problem;
    notifyListeners();
    return true;
  }

  static String _unread(Object error) => 'The subtrees of the checkout could not be read: ${_saidBy(error)}';

  static String _notPulled(Object error) => switch (error) {
    CheckoutNotClean(files: []) =>
      'Nothing was pulled: the checkout holds work that is not committed. The machine named no file.',
    CheckoutNotClean(:final files) =>
      'Nothing was pulled: the checkout holds work that is not committed: ${files.map(saidShown).join(', ')}',
    _ => 'The pull broke off, so whether it is up to date is not known: ${_saidBy(error)}',
  };

  static String _saidBy(Object error) => saidShown(switch (error) {
    DaemonRefusal(parameters: {'message': final String said}) when said.trim().isNotEmpty => said,
    DaemonRefusal(parameters: {'detail': final String said}) when said.trim().isNotEmpty => said,
    DaemonRefusal(:final name) => name,
    _ => '$error',
  });
}

/// One checkout, what was read of it, and what is being done to it.
class _OneCheckout {
  _OneCheckout(this.at);

  final CheckoutAt at;

  SubtreeListing? listing;
  String? problem;
  bool served = true;
  bool asking = false;
  bool renewing = false;

  /// Counts the readings, so an answer to an earlier one lands nowhere.
  int reads = 0;

  String? acting;
  StreamSubscription<SubtreePull>? pull;
  final typed = <String, String>{};
  final said = <String, SaidOfASubtree>{};

  /// The directories whose last pull did not end well.
  final notPulled = <String>{};

  /// Drops what was read: it is asked anew once this checkout is chosen again.
  void leave() {
    reads++;
    listing = null;
    problem = null;
    asking = false;
    renewing = false;
  }
}

/// The address suggested for [subtree], exactly as it is shown and as it would be kept: without a credential, but with
/// the user an ssh address needs; null where there is none, or none that can be shown as it is.
String? suggestedAddress(Subtree subtree) {
  final said = subtree.address?.trim();
  if (said == null || subtree.addressConfirmed) return null;
  final cleaned = addressShown(said);
  for (final each in <String?>[said, if (!_isSsh(said)) cleaned]) {
    if (each != null && whyNotAnAddress(each) == null) return each;
  }
  return null;
}

final _schemed = RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*)://([^/?#]*)(.*)$');
final _scpLike = RegExp(r'^(?:([^@/:-][^@/:]*)@)?(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9_][A-Za-z0-9._-]*):(?!:)(.+)$');

bool _isSsh(String address) => switch (_schemed.firstMatch(address)) {
  final match? => match[1]!.toLowerCase().contains('ssh'),
  _ => !address.startsWith('/'),
};

/// Why [address] is not sent to be kept, in words that never repeat it, or null where it may be: a password would be
/// written into the machine's record and shown with it.
String? whyNotAnAddress(String address) {
  if (address.isEmpty) return 'Type its address, as git reaches it.';
  const noUser =
      'Nothing was sent: give the address without a name or a password in it. The machine uses the '
      'credential it keeps for that host.';
  const noAddress = 'Nothing was sent: this is no address git reaches, such as https://host/path or git@host:path.';
  if (address.contains(RegExp(r'\s')) || lineShownWithin(address, mostSaidCharacters) != address) {
    return 'Nothing was sent: the address holds a blank or a character that cannot be shown, or is too long.';
  }
  final String? user;
  final String rest;
  if (_schemed.firstMatch(address) case final match?) {
    final authority = match[2]!;
    if (authority.startsWith('-')) return noAddress;
    final at = authority.lastIndexOf('@');
    user = at < 0 ? null : authority.substring(0, at);
    rest = '${authority.substring(at + 1)}${match[3]}';
    if (user != null && !_isSsh(address)) return noUser;
  } else if (address.startsWith('/')) {
    return address.contains(RegExp('[?#@]')) ? noAddress : null;
  } else if (_scpLike.firstMatch(address) case final match?) {
    user = match[1];
    rest = match[3]!;
  } else {
    return address.contains('@') ? noUser : noAddress;
  }
  // A second "@" is the end of a password that holds a "/", a ":" or a "#".
  if (rest.contains('@') || (user ?? '').contains(RegExp('[:@%]'))) return noUser;
  if (rest.contains(RegExp('[?#]'))) {
    return 'Nothing was sent: give the address without "?" and "#", where a token may stand.';
  }
  return addressShown(address) == null ? noAddress : null;
}

/// How a pull goes while it runs, in words; [said] is the machine's last word, null before its first.
String pullWords(SubtreePull? said) {
  final detail = saidShown(said?.detail ?? '');
  final words = switch (said?.state ?? 'pulling') {
    'pulling' || 'pulled' || 'unchanged' || 'failed' || '' => 'Bringing it up to its source’s branch…',
    final other => 'Bringing it up to its source’s branch; the machine says “${saidShown(other)}”…',
  };
  return detail.isEmpty ? words : '$words $detail';
}

/// What became of a pull whose stream ended, in words; [last] is the machine's last word of it, null where it said
/// none. Only its own end for the directory counts: anything else is not known, never current.
String pullEndWords(SubtreePull? last) {
  final detail = saidShown(last?.detail ?? '');
  final words = switch (last?.state ?? '') {
    'pulled' => 'Its source’s branch was pulled into the checkout.',
    'unchanged' => 'Its source’s branch held nothing new.',
    'failed' => 'It was not brought up to its source’s branch.',
    '' || 'pulling' => 'The machine did not say how the pull ended, so whether it is up to date is not known.',
    final other =>
      'The pull ended as “${saidShown(other)}”, which this window does not know, so whether it is up to date is not '
          'known.',
  };
  return detail.isEmpty ? words : '$words $detail';
}
