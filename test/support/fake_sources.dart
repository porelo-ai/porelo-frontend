import 'dart:async';

import 'package:porelo_frontend/client.dart';

/// The forges, branches and subtrees a machine reaches, for a window without one: it searches, pages and keeps its
/// readings as the daemon does, and refuses what it was told to refuse.
class FakeSources implements SourcesApi {
  /// The repositories the person's credentials reach, in the machine's order.
  List<ReachedRepository> reached = <ReachedRepository>[];

  /// The forges that cannot list theirs.
  List<ForgeRefusal> refusing = <ForgeRefusal>[];

  /// The branches of each repository, by its address or its name in the project; one not named here is empty.
  Map<String, List<String>> branches = <String, List<String>>{};

  /// The default branch of each repository, keyed as [branches].
  Map<String, String> defaults = <String, String>{};

  /// How many rows one answer holds.
  int rows = 100;

  /// What each call fails with, by its method's name, until it is taken out.
  final Map<String, Object> failing = <String, Object>{};

  /// Holds the answer of each call back, by its method's name, until the test completes it.
  final Map<String, Completer<void>> held = <String, Completer<void>>{};

  /// Every call, as its method's name and what it named.
  final List<String> asked = <String>[];

  /// The subtrees of the checkout on the machine, by its path or its repository's name.
  Map<String, SubtreeListing> checkouts = <String, SubtreeListing>{};

  /// What each directory's pull ends as, by directory; `pulled` where none is named.
  Map<String, SubtreePull> pulls = <String, SubtreePull>{};

  /// What the next pull says, in place of what [pulls] makes of it.
  Stream<SubtreePull>? nextPull;

  /// The folders of the machine, each with those in it, by their paths; one named here is there.
  Map<String, List<FolderEntry>> folders = <String, List<FolderEntry>>{'/home/me': <FolderEntry>[]};

  /// The home of the machine's account.
  String home = '/home/me';

  /// What the machine says of each checkout, by its path.
  Map<String, CheckoutReading> readings = <String, CheckoutReading>{};

  /// Puts a checkout at [path] on [branch], from [origin], with every folder above it.
  /// Its files name [central] as its central forge; without one it is its origin.
  void putACheckout(String path, {String? branch, String origin = '', String? central}) {
    readings[path] = CheckoutReading(path: path, branch: branch, origin: origin, central: central ?? origin);
    putAFolder(path, checkout: true);
  }

  /// Puts a folder at [path], with every folder above it; one not [readable] is refused when it is opened.
  void putAFolder(String path, {bool checkout = false, bool readable = true}) {
    if (path == '/') {
      folders.putIfAbsent('/', () => <FolderEntry>[]);
      return;
    }
    if (readable) folders.putIfAbsent(path, () => <FolderEntry>[]);
    final at = path.lastIndexOf('/');
    final parent = at == 0 ? '/' : path.substring(0, at);
    putAFolder(parent);
    final beside = folders[parent]!..removeWhere((each) => each.path == path && checkout);
    if (beside.any((each) => each.path == path)) return;
    beside
      ..add(FolderEntry(name: path.substring(at + 1), path: path, checkout: checkout, readable: readable))
      ..sort((one, other) => one.name.toLowerCase().compareTo(other.name.toLowerCase()));
  }

  DaemonRefusal _refusedFolder(String path, String reason) =>
      FolderRefused(DaemonRefusal('FolderRefused', <String, dynamic>{'path': path, 'reason': reason}));

  @override
  Future<FolderListing> folder({String? path, bool hidden = false, int? from, Future<void>? left}) async {
    final at = path ?? home;
    await _answering('Folder', '$at${hidden ? ' hidden' : ''}${from == null ? '' : ' $from'}');
    final inIt = folders[at];
    if (inIt == null) {
      final named = folders.values.expand((each) => each).any((each) => each.path == at);
      throw _refusedFolder(at, named ? 'NO_ACCESS' : 'NOT_THERE');
    }
    final all = <FolderEntry>[
      for (final each in inIt)
        if (hidden || !each.name.startsWith('.')) each,
    ];
    final next = (from ?? 0) + rows;
    return FolderListing(
      path: at,
      home: home,
      checkout: readings.containsKey(at),
      entries: all.skip(from ?? 0).take(rows).toList(),
      next: next < all.length ? next : null,
    );
  }

  @override
  Future<CheckoutReading> checkout(String path, {Future<void>? left}) async {
    await _answering('Checkout', path);
    return readings[path] ?? (throw _refusedFolder(path, 'NO_CHECKOUT'));
  }

  /// The pages of the pull requests open from each branch, in their order; a branch not named here has none open.
  final Map<String, List<List<OpenPullRequest>>> openPages = <String, List<List<OpenPullRequest>>>{};

  @override
  Future<PageOfOpenPullRequests> openPullRequests(
    String checkout,
    String branch, {
    String? cursor,
    Future<void>? abandoned,
  }) async {
    final at = cursor == null ? 0 : int.parse(cursor);
    unawaited(abandoned?.then((_) => asked.add('left $branch')));
    await _answering('CheckoutPullRequests', '$checkout $branch ${cursor ?? ''}');
    await held['CheckoutPullRequests ${cursor ?? ''}']?.future;
    final pages = openPages[branch] ?? const <List<OpenPullRequest>>[<OpenPullRequest>[]];
    return (rows: pages[at], cursor: at + 1 < pages.length ? '${at + 1}' : null);
  }

  final _readings = <String, List<Object>>{};

  /// Forgets every reading, as the machine does after its time.
  void forgetReadings() => _readings.clear();

  Future<void> _answering(String method, String what) async {
    asked.add('$method $what'.trim());
    await held[method]?.future;
    if (failing[method] case final failure?) throw failure;
  }

  (List<T>, String, ForgePaged?) _first<T extends Object>(List<T> all, String? search, String Function(T) name) {
    final found = [
      for (final each in all)
        if (name(each).toLowerCase().contains((search ?? '').toLowerCase())) each,
    ];
    final reading = 'reading-${_readings.length + 1}';
    _readings[reading] = all;
    if (found.length <= rows) return (found, reading, null);
    final page = 'page-${_readings.length + 1}';
    _readings[page] = found;
    return (found.take(rows).toList(), reading, ForgePaged(reading: page, total: found.length, next: rows));
  }

  List<T> _kept<T>(String reading) =>
      _readings[reading]?.cast<T>() ??
      (throw ForgeReadingGone(DaemonRefusal('ForgeReadingGone', {'reading': reading})));

  PageOfRows<T> _page<T>(String reading, int from) {
    final all = _kept<T>(reading);
    final next = from + rows;
    return (rows: all.skip(from).take(rows).toList(), next: next < all.length ? next : null);
  }

  @override
  Future<ForgeListing> forgeRepositories({String? search, String? reading}) async {
    await _answering('ForgeRepositories', search ?? '');
    final all = reading == null ? reached : _kept<ReachedRepository>(reading);
    final (found, kept, paged) = _first(all, search, (each) => each.fullName);
    return ForgeListing(repositories: found, refused: refusing, reading: kept, paged: paged);
  }

  @override
  Future<PageOfRows<ReachedRepository>> forgeRepositoriesPage(String reading, int from) async {
    await _answering('ForgeRepositoriesPage', '$from');
    return _page(reading, from);
  }

  @override
  Future<BranchListing> repositoryBranches(BranchesOf of, {String? search, String? reading}) async {
    final key = of.address ?? of.repository!;
    await _answering('RepositoryBranches', search == null ? key : '$key $search');
    final all = reading == null
        ? [for (final name in branches[key] ?? const <String>[]) BranchRow(name, 'commit-of-$name')]
        : _kept<BranchRow>(reading);
    final (found, kept, paged) = _first(all, search, (each) => each.name);
    return BranchListing(branches: found, defaultBranch: defaults[key], reading: kept, paged: paged);
  }

  @override
  Future<PageOfRows<BranchRow>> repositoryBranchesPage(String reading, int from) async {
    await _answering('RepositoryBranchesPage', '$from');
    return _page(reading, from);
  }

  String _checkout(CheckoutAt at) => at.path ?? at.repository!;

  @override
  Future<SubtreeListing> subtrees(CheckoutAt at) async {
    final key = _checkout(at);
    await _answering('Subtrees', key);
    return checkouts[key] ?? (throw DaemonRefusal('NoSuchCheckout', <String, dynamic>{'checkout': key}));
  }

  SubtreeListing _held(String checkout) =>
      checkouts[checkout] ??
      const SubtreeListing(
        subtrees: <Subtree>[],
        submodules: <String>[],
        origin: 'https://example.org/it.git',
        branch: 'main',
      );

  /// Puts [subtree] into the checkout of [checkout], which is there from then on.
  void hold(String checkout, Subtree subtree) {
    final before = _held(checkout);
    checkouts[checkout] = SubtreeListing(
      subtrees: [...before.subtrees, subtree],
      submodules: before.submodules,
      origin: before.origin,
      branch: before.branch,
    );
  }

  /// Puts a submodule at [directory] into the checkout of [checkout].
  void holdASubmodule(String checkout, String directory) {
    final before = _held(checkout);
    checkouts[checkout] = SubtreeListing(
      subtrees: before.subtrees,
      submodules: [...before.submodules, directory],
      origin: before.origin,
      branch: before.branch,
    );
  }

  /// Lets the source of [directory] have moved on or not; [moved] null where nobody could ask it, [why] saying so.
  void move(String checkout, String directory, {required bool? moved, String? why}) {
    final before = checkouts[checkout]!.subtrees.singleWhere((each) => each.directory == directory);
    _put(
      checkout,
      Subtree(
        directory: directory,
        address: before.address,
        addressFrom: before.addressFrom,
        remote: before.remote,
        branch: before.branch,
        split: before.split,
        squashed: before.squashed,
        moved: moved,
        movedWhy: why,
        build: before.build,
      ),
    );
  }

  void _put(String checkout, Subtree changed) {
    final before = checkouts[checkout]!;
    checkouts[checkout] = SubtreeListing(
      subtrees: [for (final each in before.subtrees) each.directory == changed.directory ? changed : each],
      submodules: before.submodules,
      origin: before.origin,
      branch: before.branch,
    );
  }

  @override
  Future<Subtree> keepSubtreeSource(
    CheckoutAt at, {
    required String directory,
    required String address,
    String? branch,
    SourceBuild? build,
  }) async {
    final key = _checkout(at);
    await _answering('KeepSubtreeSource', '$key $directory $address${branch == null ? '' : ' $branch'}');
    final before = checkouts[key]!.subtrees.singleWhere((each) => each.directory == directory);
    final kept = Subtree(
      directory: directory,
      address: address,
      addressFrom: 'kept',
      branch: branch ?? before.branch ?? 'main',
      split: before.split,
      squashed: before.squashed,
      moved: before.moved,
      movedWhy: before.movedWhy,
      build: build ?? before.build,
    );
    _put(key, kept);
    return kept;
  }

  @override
  Future<bool> forgetSubtreeSource(CheckoutAt at, String directory) async {
    final key = _checkout(at);
    await _answering('ForgetSubtreeSource', '$key $directory');
    final before = checkouts[key]!.subtrees.singleWhere((each) => each.directory == directory);
    _put(key, Subtree(directory: directory, split: before.split, squashed: before.squashed));
    return before.addressFrom == 'kept';
  }

  @override
  Stream<SubtreePull> pullSubtrees(CheckoutAt at, List<String> directories) async* {
    final key = _checkout(at);
    asked.add('PullSubtrees $key ${directories.join(' ')}');
    if (nextPull case final said?) {
      yield* said;
      return;
    }
    if (failing['PullSubtrees'] case final failure?) throw failure;
    for (final directory in directories) {
      yield SubtreePull(directory: directory, state: 'pulling');
      await held['PullSubtrees']?.future;
      final end = pulls[directory] ?? SubtreePull(directory: directory, state: 'pulled', commit: 'new-$directory');
      if (end.current) {
        final before = checkouts[key]!.subtrees.singleWhere((each) => each.directory == directory);
        _put(
          key,
          Subtree(
            directory: directory,
            address: before.address,
            addressFrom: before.addressFrom,
            remote: before.remote,
            branch: before.branch,
            split: end.commit.isEmpty ? before.split : end.commit,
            squashed: before.squashed,
            moved: false,
            build: before.build,
          ),
        );
      }
      yield end;
    }
  }
}
