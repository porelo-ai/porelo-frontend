import 'package:porelo_contracts_daemon/machine.dart' as contract;
import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;

import '../wire/daemon_exception.dart';
import 'models.dart';
import 'porelo_session.dart';
import 'refusals.dart';

/// A checkout whose subtrees are meant: by its path on the machine, or as a project's repository.
class CheckoutAt {
  /// The checkout at [path] on the machine.
  const CheckoutAt.path(String this.path) : project = null, repository = null;

  /// The checkout of [repository] in [project].
  const CheckoutAt.repository(String this.project, String this.repository) : path = null;

  /// Its path on the machine; null for a project's repository.
  final String? path;

  /// The project; null for a path.
  final String? project;

  /// The project's repository; null for a path.
  final String? repository;

  @override
  bool operator ==(Object other) =>
      other is CheckoutAt && other.path == path && other.project == project && other.repository == repository;

  @override
  int get hashCode => Object.hash(path, project, repository);
}

/// The repository whose branches are read: by its address, or as a project's repository.
class BranchesOf {
  /// The repository at [address].
  const BranchesOf.address(String this.address) : project = null, repository = null;

  /// [repository] in [project].
  const BranchesOf.repository(String this.project, String this.repository) : address = null;

  /// Its address; null for a project's repository.
  final String? address;

  /// The project; null for an address.
  final String? project;

  /// The project's repository; null for an address.
  final String? repository;

  @override
  bool operator ==(Object other) =>
      other is BranchesOf && other.address == address && other.project == project && other.repository == repository;

  @override
  int get hashCode => Object.hash(address, project, repository);
}

/// What a start is chosen from: the forges' repositories and their branches, the machine's folders and the checkouts in
/// them, and the subtrees of a checkout.
class SourcesApi {
  /// Constructor taking the session its calls go over.
  SourcesApi(this._session);

  final PoreloSession _session;

  /// How long a call may take that asks several forges or addresses before it answers.
  static const asksOutside = Duration(minutes: 3);

  /// How long a folder may take: nothing on the machine limits a mount that does not answer.
  static const readsFolders = Duration(seconds: 15);

  /// The folders in the one at [path] on the machine, or in its account's home for null; those whose name begins with
  /// a dot only where [hidden]. [from] is an earlier page's [FolderListing.next]. Once [left] completes the machine is
  /// told that nobody waits for it.
  Future<FolderListing> folder({String? path, bool hidden = false, int? from, Future<void>? left}) async =>
      FolderListing.from(
        await _said(
          _session.call(
            (transport) =>
                contract.MachineClient(transport)
                    .folder(contract.FolderRequest(path: path, hidden: hidden ? true : null, from: from)),
            within: readsFolders,
            abandoned: left,
          ),
        ),
        from: from ?? 0,
      );

  /// The branch and the origin of the checkout at [path] on the machine; [left] as for [folder].
  Future<CheckoutReading> checkout(String path, {Future<void>? left}) async => CheckoutReading.from(
    await _said(
      _session.call(
        (transport) => contract.MachineClient(transport).checkout(contract.CheckoutRequest(path: path)),
        within: readsFolders,
        abandoned: left,
      ),
    ),
  );

  /// The pull requests open from [branch] of the checkout at [checkout] on the machine, one page of them; [cursor] is
  /// an earlier page's. Once [abandoned] completes the machine is told that nobody waits for it.
  Future<PageOfOpenPullRequests> openPullRequests(
    String checkout,
    String branch, {
    String? cursor,
    Future<void>? abandoned,
  }) async {
    final said = await _said(
      _session.call(
        (transport) => contract.TaskControlClient(transport).checkoutPullRequests(
          contract.CheckoutPullRequestsRequest(checkout: checkout, branch: branch, cursor: cursor),
        ),
        within: asksOutside,
        abandoned: abandoned,
      ),
    );
    return (rows: said.pullRequests.map(OpenPullRequest.from).toList(), cursor: said.cursor);
  }

  /// The repositories the person's forge credentials on the machine reach, those whose name holds [search].
  ///
  /// [reading] is an earlier answer's, searched again without asking a forge; [ForgeReadingGone] where it is no longer
  /// kept.
  Future<ForgeListing> forgeRepositories({String? search, String? reading}) async => ForgeListing.from(
    await _said(
      _session.call(
        (transport) =>
            contract.ProjectsClient(transport)
                .forgeRepositories(contract.ForgeRepositoriesRequest(search: search, reading: reading)),
        within: asksOutside,
      ),
    ),
  );

  /// The rows of a [ForgeListing] from [ForgePaged.next] on, named by [ForgePaged.reading].
  Future<PageOfRows<ReachedRepository>> forgeRepositoriesPage(String reading, int from) async {
    final said = await _said(
      _session.call(
        (transport) =>
            contract.ProjectsClient(transport)
                .forgeRepositoriesPage(contract.ForgeRepositoriesPageRequest(reading: reading, from: from)),
      ),
    );
    return pageOfRows(said.repositories, said.next, ReachedRepository.from, from: from);
  }

  /// The branches of [of], those whose name holds [search]; [reading] as for [forgeRepositories].
  Future<BranchListing> repositoryBranches(BranchesOf of, {String? search, String? reading}) async =>
      BranchListing.from(
        await _said(
          _session.call(
            (transport) => contract.ProjectsClient(transport).repositoryBranches(
              contract.RepositoryBranchesRequest(
                address: of.address,
                project: of.project,
                repository: of.repository,
                search: search,
                reading: reading,
              ),
            ),
            within: asksOutside,
          ),
        ),
      );

  /// The rows of a [BranchListing] from [ForgePaged.next] on, named by [ForgePaged.reading].
  Future<PageOfRows<BranchRow>> repositoryBranchesPage(String reading, int from) async {
    final said = await _said(
      _session.call(
        (transport) =>
            contract.ProjectsClient(transport)
                .repositoryBranchesPage(contract.RepositoryBranchesPageRequest(reading: reading, from: from)),
      ),
    );
    return pageOfRows(said.branches, said.next, BranchRow.from, from: from);
  }

  /// The subtrees of the checkout [at], and the submodules that refuse a start.
  Future<SubtreeListing> subtrees(CheckoutAt at) async => SubtreeListing.from(
    await _said(
      _session.call(
        (transport) =>
            contract.ProjectsClient(transport)
                .subtrees(contract.SubtreesRequest(checkout: at.path, project: at.project, repository: at.repository)),
        within: asksOutside,
      ),
    ),
  );

  /// Keeps on the machine where [directory] of the checkout [at] comes from; [NotThatSource] where [address] does not
  /// hold it.
  Future<Subtree> keepSubtreeSource(
    CheckoutAt at, {
    required String directory,
    required String address,
    String? branch,
    SourceBuild? build,
  }) async {
    final said = await _said(
      _session.call(
        (transport) => contract.ProjectsClient(transport).keepSubtreeSource(
          contract.KeepSubtreeSourceRequest(
            checkout: at.path,
            project: at.project,
            repository: at.repository,
            directory: directory,
            address: address,
            branch: branch,
            build: build?.toWire(),
          ),
        ),
        within: asksOutside,
      ),
    );
    return Subtree.from(said.subtree);
  }

  /// Forgets what is kept for [directory] of the checkout [at]; answers whether anything was.
  Future<bool> forgetSubtreeSource(CheckoutAt at, String directory) async {
    final said = await _said(
      _session.call(
        (transport) => contract.ProjectsClient(transport).forgetSubtreeSource(
          contract.ForgetSubtreeSourceRequest(
            checkout: at.path,
            project: at.project,
            repository: at.repository,
            directory: directory,
          ),
        ),
      ),
    );
    return said.forgotten;
  }

  /// Brings [directories] of the checkout [at] up to their sources' branches, one event for each change of state.
  Stream<SubtreePull> pullSubtrees(CheckoutAt at, List<String> directories) => _session
      .stream(
        (transport) => contract.ProjectsClient(transport).pullSubtreesStream(
          contract.PullSubtreesRequest(
            checkout: at.path,
            project: at.project,
            repository: at.repository,
            directories: directories,
          ),
        ),
      )
      .handleError((Object error) => throw sourceRefusal(error))
      .map(SubtreePull.from);

  /// What [call] answers, its refusal as what it says.
  static Future<A> _said<A>(Future<A> call) async {
    try {
      return await call;
    } on DaemonRefusal catch (error) {
      throw sourceRefusal(error);
    }
  }
}

/// The subtrees of one checkout, and what else of it matters to a start.
class SubtreeListing {
  /// Constructor taking every field.
  const SubtreeListing({required this.subtrees, required this.submodules, required this.origin, required this.branch});

  /// The subtrees, by directory.
  final List<Subtree> subtrees;

  /// The submodules at the checkout's head, which refuse a start beside a subtree.
  final List<String> submodules;

  /// The checkout's own address, without a credential; empty where it has none.
  final String origin;

  /// The branch checked out; empty where none is.
  final String branch;

  /// Reads one from a reply.
  factory SubtreeListing.from(contract.SubtreesAnswer said) => SubtreeListing(
    subtrees: List.unmodifiable(said.subtrees.map(Subtree.from)),
    submodules: said.submodules,
    origin: said.origin,
    branch: said.branch,
  );
}

/// How bringing one directory up to its source's branch goes.
class SubtreePull {
  /// Constructor taking every field.
  const SubtreePull({required this.directory, required this.state, this.detail = '', this.commit = ''});

  /// The directory.
  final String directory;

  /// `pulling`, `pulled`, `unchanged` or `failed`, or a word this build does not know; empty where the machine said
  /// none, **which is no end of it**.
  final String state;

  /// Why, in the machine's words; empty where it said nothing.
  final String detail;

  /// The commit it stands at now; empty where the machine named none.
  final String commit;

  /// Whether its source's branch is in the checkout now.
  bool get current => state == 'pulled' || state == 'unchanged';

  /// Reads one from a reply.
  factory SubtreePull.from(contract.PullSubtreesAnswer said) => SubtreePull(
    directory: said.directory ?? '',
    state: said.state ?? '',
    detail: said.detail ?? '',
    commit: said.commit ?? '',
  );
}
