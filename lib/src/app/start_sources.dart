import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'forge_names.dart';
import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'shown_text.dart';
import 'source_problems.dart';
import 'start_refusals.dart';

/// The first rows of a list: them, the name of the whole reading, how to read on, and whether a source of theirs did
/// not answer, so that they are never all.
typedef FirstRows<T> = ({List<T> rows, String reading, ForgePaged? paged, bool partly});

/// One list a machine reads, searched and paged: [T] its rows, [A] the answer they came in.
///
/// One question is out at a time, and what was typed meanwhile is asked once it answered, so an earlier answer is never
/// shown for a later search and a forge is not asked anew for each letter.
class SearchedRows<A, T> extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking how the first rows are asked for, how they are read from the answer, and how to read on.
  SearchedRows({required this._ask, required this._first, required this._page});

  final Future<A> Function({String? search, String? reading}) _ask;
  final FirstRows<T> Function(A) _first;
  final Future<PageOfRows<T>> Function(String reading, int from) _page;

  /// The answer the rows came in; null while there is none.
  A? answer;

  /// The rows read so far for [rowsFor].
  List<T> rows = List<T>.empty();

  /// The search [rows] answer: an earlier one than [search] while that is asked, and where it could not be read.
  String rowsFor = '';

  /// Whether [rows] lack those of a source that did not answer.
  bool partly = false;

  /// How many rows [rowsFor] finds in all; null where the machine did not say.
  int? found;

  /// How many rows there are without a search; null while that was not read.
  int? whole;

  /// What is looked for.
  String search = '';

  /// Whether the machine is being asked.
  bool asking = false;

  /// Why the last question brought nothing, in words; null where it did. The rows read before stay.
  String? problem;

  /// The reason alone in [problem], without a full stop; null where there is none.
  String? why;

  String? _reading;
  String? _pages;
  int? _next;

  /// Whether rows are still to be read, so what is shown is not all.
  bool get more => _next != null;

  /// Whether every row [search] finds is shown.
  bool get complete => answer != null && !more && !partly && problem == null && rowsFor == search;

  /// Looks for [typed].
  void searchFor(String typed) {
    if (typed.trim() == search) return;
    search = typed.trim();
    notifyListeners();
    if (!asking) unawaited(read());
  }

  /// Reads the first rows; asks the forges again with [afresh].
  Future<void> read({bool afresh = false}) async {
    if (asking) return;
    if (afresh) _reading = null;
    var wanted = search;
    await _asked(() async {
      while (true) {
        wanted = search;
        final kept = _reading;
        final A said;
        try {
          said = await _ask(search: wanted.isEmpty ? null : wanted, reading: kept);
        } on ForgeReadingGone {
          if (kept == null) rethrow;
          _reading = null;
          continue;
        }
        final first = _first(said);
        _reading = first.reading.isEmpty ? null : first.reading;
        if (wanted != search) continue;
        answer = said;
        rows = List<T>.unmodifiable(first.rows);
        rowsFor = wanted;
        partly = first.partly;
        _pages = first.paged?.reading;
        _next = first.paged?.next;
        found = first.paged?.total ?? first.rows.length;
        if (wanted.isEmpty) whole = found;
        return;
      }
    });
    if (wanted != search) await read();
  }

  /// Reads the next rows of the list shown, or the first ones again where the machine no longer keeps it.
  Future<void> readOn() async {
    final pages = _pages;
    final from = _next;
    if (rowsFor != search) return read();
    if (asking || pages == null || from == null) return;
    var gone = false;
    final shown = search;
    await _asked(() async {
      try {
        final page = await _page(pages, from);
        if (shown != search) return;
        rows = List<T>.unmodifiable(<T>[...rows, ...page.rows]);
        _next = page.next;
      } on ForgeReadingGone {
        gone = true;
      }
    });
    if (gone) return read(afresh: true);
    if (shown != search) return read();
  }

  Future<void> _asked(Future<void> Function() question) async {
    asking = true;
    problem = null;
    why = null;
    notifyListeners();
    try {
      await question();
    } on FeatureNotSupported {
      why = 'this machine runs a Porelo that does not serve this list yet';
      problem = 'This machine runs a Porelo that does not serve this list yet. Update Porelo there.';
    } on Object catch (error) {
      problem = 'The list could not be read: ${saidShown(_refusedWords(error))}';
      why = refusedInShort(error);
    } finally {
      asking = false;
      notifyListeners();
    }
  }
}

/// Why a list was refused: the machine's own words, never the name of its error or of a field. A start's sentence for
/// the same refusal says that nothing was started, which is not what was asked for here.
/// Why the machine did not answer, in its own words without a full stop, to stand within a sentence.
String refusedInShort(Object error) => saidShown(_refusedWords(error)).replaceFirst(RegExp(r'\.$'), '');

String _refusedWords(Object error) {
  String given(DaemonRefusal refused, String key) => switch (refused.parameters[key]) {
    final String words => words.trim(),
    _ => '',
  };
  return switch (startRefusalSaid(error)) {
    // The cause of an unreadable one says no more than that it could not be read.
    UpstreamUnreadable(cause: 'UNREADABLE', :final detail) when detail.trim().isNotEmpty => detail.trim(),
    UpstreamUnreadable(:final why, :final detail) => '$why ${detail.trim()}'.trim(),
    DaemonRefusal(name: 'VaultLocked') => 'the vault there is locked',
    final DaemonRefusal refused when reviewRefusalWords(refused) != null => reviewRefusalWords(refused)!,
    final DaemonRefusal refused =>
      [
            for (final key in const ['message', 'detail', 'reason']) given(refused, key),
          ].where((words) => words.isNotEmpty).firstOrNull ??
          'the machine did not say why',
    final other => '$other',
  };
}

/// What a start of several repositories is chosen from on one machine: what the person's forges serve, and each
/// repository's branches.
class StartSources {
  /// Constructor taking the machine the start is for.
  StartSources(this._machine);

  final FleetBackend _machine;

  /// The default branch of each repository chosen from a forge's list, by its address.
  final Map<String, String> defaults = <String, String>{};

  /// The credentials the machine names, a key's among them; null until they were read, and where they could not be.
  final ValueNotifier<List<CredentialRecord>?> keys = ValueNotifier<List<CredentialRecord>?>(null);

  /// Reads [keys] anew: one may have been stored since.
  Future<void> readTheKeys() async {
    try {
      final records = (await _machine.credentials()).records;
      if (!_gone) keys.value = records;
    } on Exception {
      // Without them no way over SSH is offered, and none is said to be missing.
    }
  }

  /// The way over SSH for the repositories of [problem], whose SSH addresses [ssh] names by their https ones: those a
  /// key of the machine serves, and the place of each it holds no key for. Null where none can be offered, or the keys are not known.
  ({Map<String, String> served, List<String> lacking})? overSshFor(SourceProblem problem, Map<String, String> ssh) {
    final held = keys.value;
    if (held == null || !problem.takesNoPushOverTheWeb) return null;
    final served = <String, String>{};
    final lacking = <String>[];
    for (final each in problem.of) {
      final over = ssh[each.address];
      if (over == null) continue;
      if (held.any((record) => servesOverSsh(record, over))) {
        served[each.address] = over;
      } else {
        lacking.add(keyPlaceOf(over));
      }
    }
    return (served: served, lacking: lacking);
  }

  /// Knows the repositories of [addresses], each SSH one by its https one, by what was read of them before.
  void reachOver(Map<String, String> addresses) {
    for (final MapEntry(key: https, value: over) in addresses.entries) {
      if (defaults[https] case final branch?) defaults[over] = branch;
    }
  }

  final _branches = <BranchesOf, SearchedRows<BranchListing, BranchRow>>{};

  /// The repositories the person's forge credentials on the machine reach.
  late final SearchedRows<ForgeListing, ReachedRepository> reached = SearchedRows(
    ask: ({search, reading}) => _machine.sources.forgeRepositories(search: search, reading: reading),
    first: (said) =>
        (rows: said.repositories, reading: said.reading, paged: said.paged, partly: said.refused.isNotEmpty),
    page: (reading, from) => _machine.sources.forgeRepositoriesPage(reading, from),
  );

  /// The branches of [of], read once its list is opened.
  SearchedRows<BranchListing, BranchRow> branchesOf(BranchesOf of) => _branches[of] ??= SearchedRows(
    ask: ({search, reading}) => _machine.sources.repositoryBranches(of, search: search, reading: reading),
    first: (said) => (rows: said.branches, reading: said.reading, paged: said.paged, partly: false),
    page: (reading, from) => _machine.sources.repositoryBranchesPage(reading, from),
  );

  /// The default branch of the repository at [address], read as [of]; null while nobody said it.
  String? defaultBranchOf(String address, BranchesOf of) => _branches[of]?.answer?.defaultBranch ?? defaults[address];

  /// The names of the machine's forges, by [forgeNameKey]; empty until they were read, and where none is known.
  final ValueNotifier<Map<String, String>> forgeNames = ValueNotifier<Map<String, String>>(const <String, String>{});
  bool _namesAsked = false;

  /// Reads [forgeNames], once. A part that cannot be read names nothing: the forge's address is shown then.
  Future<void> readTheForgeNames() async {
    if (_namesAsked) return;
    _namesAsked = true;
    Future<List<T>> read<T>(Future<List<T>> Function() ask) async {
      try {
        return await ask();
      } on Exception {
        return <T>[];
      }
    }

    final (adapters, records) = await (
      read(_machine.adapters),
      read(() async => (await _machine.credentials()).records),
    ).wait;
    if (_gone) return;
    forgeNames.value = forgeNamesFrom(instances: adapters.expand((each) => each.instances), records: records);
  }

  /// The machine's place for checkouts; null until it was read, and where it names none or could not be asked.
  final ValueNotifier<String?> place = ValueNotifier<String?>(null);
  bool _placeAsked = false;
  bool _gone = false;

  /// Reads [place], once.
  Future<void> readThePlace() async {
    if (_placeAsked) return;
    _placeAsked = true;
    try {
      final said = (await _machine.accountSettings()).checkouts;
      if (!_gone) place.value = said;
    } on Exception {
      // Where it makes them is the machine's own then, and is said as that.
    }
  }

  /// Lets go of every list: what is still out lands nowhere.
  void dispose() {
    _gone = true;
    place.dispose();
    forgeNames.dispose();
    keys.dispose();
    reached.dispose();
    for (final each in _branches.values) {
      each.dispose();
    }
  }
}

/// How many rows a list shows of how many, in words: never "all" while something of it was not read.
String howManyShown(SearchedRows<Object?, Object?> list, {required String one, required String many}) {
  String counted(int count) => '$count ${count == 1 ? one : many}';
  final shown = list.rows.length;
  final found = list.found ?? shown;
  final matching = list.rowsFor.isEmpty ? '' : ' matching “${oneLineShown(list.rowsFor, most: 60)}”';
  final answered = list.partly ? ' from the forges that answered' : '';
  if (list.more) return '$shown of ${counted(found)}$matching$answered, the rest not read yet';
  final whole = list.whole;
  if (list.rowsFor.isNotEmpty && whole != null) return '$shown of ${counted(whole)}$answered';
  return '${counted(shown)}$matching$answered';
}

/// Why a forge could not list its repositories, in words.
String forgeRefusalWords(ForgeRefusal refusal) {
  final forge = saidShown(refusal.instance.isEmpty ? 'A forge' : refusal.instance);
  final why = switch (refusal.reason) {
    'no-credential' => 'the machine holds no credential for it',
    'vault-locked' => 'the machine’s vault is locked',
    'credential-refused' => 'it refused the credential',
    'not-supported' => 'its adapter cannot list repositories',
    'rate-limited' => 'it takes no more questions for now',
    'unreachable' => 'it did not answer',
    'bounds' => 'it lists more than the machine reads',
    _ => '',
  };
  final detail = saidShown(refusal.detail);
  return <String>[
    '$forge is not in this list',
    if (why.isNotEmpty) ': $why',
    if (detail.isNotEmpty) '${why.isEmpty ? ': ' : ' ('}$detail${why.isEmpty ? '' : ')'}',
    '.',
  ].join();
}

/// What the machine found of one source, in words; null where it takes part without a warning.
String? sourceCheckWords(SourceCheck check) {
  if (check.ready) {
    if (!check.pushUnchecked) return null;
    return 'Nobody could check whether it takes the branch of this work. It starts all the same; the push may be refused '
        'when the work is handed back.';
  }
  final detail = saidShown(check.detail);
  final why = switch (check.outcome) {
    SourceOutcome.submodule => 'It holds a submodule, which cannot take part.',
    SourceOutcome.notSquashed => 'It was added without --squash, so its whole history would reach the agent.',
    SourceOutcome.addressUnknown => 'Where it comes from is not known.',
    SourceOutcome.addressUnconfirmed => 'Where it comes from is only suggested; confirm it first.',
    SourceOutcome.pushRefused => 'Your credential may not push there, so the work could not be handed back.',
    SourceOutcome.branchTaken => 'It already has the branch this work would get. Give the work another name.',
    SourceOutcome.unknownBranch => 'It has no branch of that name.',
    SourceOutcome.directoryTaken => 'Another repository has the same directory. Give one of them another.',
    SourceOutcome.notAllowed => 'Porelo does not take it as chosen.',
    SourceOutcome.notOnBase => 'Its commit is not on the branch the work starts from.',
    SourceOutcome.unknownHostKey =>
      'The machine never met ${check.host.isEmpty ? 'its host' : saidShown(check.host)}, so it does not trust it '
          'yet.',
    SourceOutcome.unreadable => 'It could not be read.',
    SourceOutcome.credentialMissing => 'The machine holds no credential for it.',
    _ => check.outcome.name.isEmpty ? 'The machine did not say whether it can take part.' : '',
  };
  if (why.isEmpty) return detail.isEmpty ? 'It cannot take part: ${saidShown(check.outcome.name)}.' : detail;
  return detail.isEmpty ? why : '$why $detail';
}
