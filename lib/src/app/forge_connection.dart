import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart' show CredentialInstance, CredentialRecord;
import 'package:porelo_host/porelo_host.dart' show forgeAddress;

import 'session.dart';
import 'core_credentials.dart';
import 'credential_instances.dart' show credentialIdFor;

import 'desk.dart';
import 'forge.dart';
import 'project_workspace.dart';
import 'quiet_after_dispose.dart';

/// Makes the forge for a token at an address: GitHub for now. Injectable, so a test judges the
/// flow offline.
typedef ForgeFor = Forge Function(String token, String address);

/// One forge set up on this computer: what kind it is, what the person calls it, and where it is.
/// Its token is in the system secret store under the forge's host name.
class ForgeEntry {
  /// How this named entry is told apart from another of the same kind.
  final String id;

  /// `github`; the other kinds come later, each one more [Forge].
  final String kind;

  /// What the person calls it: "GitHub private", "GitHub work".
  final String name;

  /// Where it is: `github.com`, or a self-hosted instance's host.
  final String address;

  /// Constructor taking every field.
  const ForgeEntry({
    required this.id,
    required this.kind,
    required this.name,
    required this.address,
    this.authentication = 'ssh',
    this.pageToken = false,
    this.hostMachine,
    this.tunnelAddress,
    this.gitAddress,
  });

  /// How git reaches the forge: `ssh`, the person's own SSH key, by default; `token`, the kept token, chosen explicitly.
  final String authentication;

  /// Whether the person added a token to read the page of a forge git reaches by SSH key. Git never gets that token.
  final bool pageToken;

  /// Whether git reaches this forge by the person's SSH key, never with a token.
  bool get gitByKey => !isHost && authentication == 'ssh';

  /// The machine owning a forge reached through an already established tunnel.
  final String? hostMachine;

  /// The transport-confirmed browser address; never the remote machine's address.
  final Uri? tunnelAddress;

  /// The transport-confirmed HTTP Git endpoint, using its separate forwarded port.
  final Uri? gitAddress;

  /// The address a machine maps to this forge's instance, or null where its address names no plain host.
  String? get instanceAddress {
    try {
      return 'https://${forgeAddress(address)}/';
    } on FormatException {
      return null;
    }
  }

  /// Whether this is a host forge supplied by its tunnel adapter.
  bool get isHost => hostMachine != null;

  /// The only address a host forge may open in a browser.
  Uri? get browserAddress {
    if (!isHost) {
      try {
        return Uri.https(forgeAddress(address), '/');
      } on FormatException {
        return null;
      }
    }
    return _localAddress(tunnelAddress);
  }

  /// The confirmed loopback endpoint used for HTTP Git.
  Uri? get gitEndpoint => _localAddress(gitAddress);

  static Uri? _localAddress(Uri? uri) {
    if (uri == null ||
        uri.scheme != 'http' ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !(uri.host == '127.0.0.1' || uri.host.endsWith('.localhost')) ||
        !uri.hasPort ||
        uri.port <= 0) {
      return null;
    }
    return uri;
  }

  /// What kind of forge, in words.
  String get kindWords => switch (kind) {
    'github' => address == 'github.com' ? 'GitHub' : 'GitHub Enterprise',
    _ => kind,
  };

  /// Kept as it is stored.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind,
    'name': name,
    'address': address,
    'authentication': authentication,
    if (pageToken) 'pageToken': true,
  };

  /// Read back from what was stored, or null where it is not one.
  static ForgeEntry? fromJson(Object? stored) {
    if (stored is! Map) return null;
    final id = stored['id'], kind = stored['kind'], name = stored['name'], address = stored['address'];
    if (id is! String || kind is! String || name is! String || address is! String) return null;
    if (id.isEmpty || address.isEmpty) return null;
    final authentication = stored['authentication'];
    if (authentication != null && authentication != 'ssh' && authentication != 'token') return null;
    try {
      forgeAddress(address);
    } on FormatException {
      return null;
    }
    return ForgeEntry(
      id: id,
      kind: kind,
      name: name.isEmpty ? address : name,
      address: address,
      authentication: authentication == 'token' ? 'token' : 'ssh',
      pageToken: authentication != 'token' && stored['pageToken'] == true,
    );
  }

  /// The same entry with its page read with a token, or not.
  ForgeEntry readWithToken(bool read) => ForgeEntry(
    id: id,
    kind: kind,
    name: name,
    address: address,
    authentication: authentication,
    pageToken: read,
    hostMachine: hostMachine,
    tunnelAddress: tunnelAddress,
    gitAddress: gitAddress,
  );

  /// The same entry with another name.
  ForgeEntry named(String name) => ForgeEntry(
    id: id,
    kind: kind,
    name: name,
    address: address,
    authentication: authentication,
    pageToken: pageToken,
    hostMachine: hostMachine,
    tunnelAddress: tunnelAddress,
    gitAddress: gitAddress,
  );
}

/// Where the list of forges is kept: this computer's settings. Injectable, so a test keeps it in memory.
abstract interface class ForgeEntries {
  /// What was stored.
  Future<List<Object?>> read();

  /// Keeps [entries], replacing what was there.
  Future<void> write(List<Map<String, Object?>> entries);
}

/// A list kept in memory, for a test and for a run with no settings.
class MemoryForgeEntries implements ForgeEntries {
  List<Map<String, Object?>> _kept = <Map<String, Object?>>[];

  @override
  Future<List<Object?>> read() async => List<Object?>.of(_kept);

  @override
  Future<void> write(List<Map<String, Object?>> entries) async => _kept = List<Map<String, Object?>>.of(entries);
}

/// Makes the working folder for a repository, with the token git reaches it with, or null where git reaches it by the
/// person's SSH key. Injectable likewise.
typedef WorkspaceFor = ProjectWorkspace Function(ForgeRepository repository, String? token);

/// What a forge whose git goes by SSH key says while no token reads its page.
String keyOnlyWords(ForgeEntry entry) =>
    "${entry.name}'s page is read with a token; git keeps using your SSH key. Add a token for the page to read it.";

/// Where a person's working folders are kept on this computer: one per repository, under this
/// interface's own data directory.
String workingFolders() => desk.join(<String>[desk.data, 'projects']);

/// The forges a person set up on this computer, the one being used, and the repositories it reaches.
///
/// **A token is typed in a terminal and kept in this computer's secret store**, never shown again.
/// API requests send it only to its forge. What it reaches is asked of the forge each time, never kept here.
class ForgeConnection extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking where tokens and the list are kept, and how a forge is made from a token.
  ForgeConnection(
    this._tokens, {
    ForgeEntries? entries,
    ForgeFor? forgeFor,
    this.identityAccess,
    WorkspaceFor? workspaceFor,
    this.openTerminal,
  }) : _entries = entries ?? MemoryForgeEntries(),
       _forgeFor = forgeFor ?? ((token, address) => GitHub(token, api: GitHub.apiOf(address))),
       _workspaceFor =
           workspaceFor ?? ((repository, token) => ProjectWorkspace(repository, token, root: workingFolders()));

  /// Opens a terminal, with a stand-in in widget tests.
  final OpenTerminal? openTerminal;

  /// The central or tunnel forge identity adapter, absent until its protocol is supplied.
  final Future<Forge> Function(ForgeEntry entry)? identityAccess;

  final ForgeTokens _tokens;
  final ForgeEntries _entries;

  /// Where a token kept before the list existed was kept: one GitHub token, under its host.
  static const String _keptBefore = 'github.com';

  /// Every forge set up here, in the order they were added; empty before [load].
  List<ForgeEntry> entries = <ForgeEntry>[];

  /// Tunnel-confirmed host forges, kept out of the stored central-forge configuration.
  List<ForgeEntry> hostEntries = [];

  /// The central and host forges shown by the pages.
  List<ForgeEntry> get allEntries => [...entries, ...hostEntries];

  /// Replaces host forge endpoints after the transport has observed its forwards.
  void setHostEntries(List<ForgeEntry> entries) {
    hostEntries = List.unmodifiable(entries.where((entry) => entry.isHost));
    final selected = current;
    if (selected != null && selected.isHost) {
      final updated = hostEntries.where((entry) => entry.id == selected.id).firstOrNull;
      if (updated == null ||
          updated.browserAddress != selected.browserAddress ||
          updated.gitAddress != selected.gitAddress) {
        _accessGeneration++;
        _forge = null;
        _token = null;
        account = null;
        current =
            updated ??
            ForgeEntry(
              id: selected.id,
              kind: selected.kind,
              name: selected.name,
              address: selected.address,
              hostMachine: selected.hostMachine,
            );
        problem = 'The machine forge tunnel changed or disconnected. Check access after it is reached again.';
      } else {
        current = updated;
      }
    }
    notifyListeners();
  }

  /// Lists the forge of [address], the Porelo organization's repository, where it is not listed yet,
  /// asking for nothing: the token that created the organization is the access. Where it cannot be read
  /// the entry still stands and says why.
  Future<void> enterForgeOf(String address) async {
    final where = hostOf(address);
    if (where == null || allEntries.any((entry) => entry.address == where)) return;
    final entry = ForgeEntry(id: where, kind: 'github', name: where, address: where, authentication: 'token');
    await _asking(() async {
      entries = [...entries, entry];
      await _keep();
      // A forge the person has open stays open: the new one is there to be chosen.
      if (current == null) await _open(entry);
    });
  }

  /// Adds a forge using the person's identity, without prompting for a token.
  Future<ForgeEntry?> addIdentity({required String name, required String address}) async {
    final where = forgeAddress(address);
    var id = where;
    for (var n = 2; entries.any((entry) => entry.id == id); n++) {
      id = '$where#$n';
    }
    final entry = ForgeEntry(id: id, kind: 'github', name: name.trim().isEmpty ? where : name.trim(), address: where);
    await _asking(() async {
      entries = [...entries, entry];
      await _keep();
      await _open(entry);
    });
    return entry;
  }

  /// The forge whose repositories are shown, or null while none is chosen.
  ForgeEntry? current;

  /// Whether the list was read yet.
  bool loaded = false;
  final ForgeFor _forgeFor;
  final WorkspaceFor _workspaceFor;

  /// The accepted token, in memory while this runs, for git to reach the forge with.
  String? _token;

  /// The working folder for [repository], or null while nothing is connected.
  ProjectWorkspace? workspace(ForgeRepository repository) {
    final entry = current;
    // By key, git gets no token: the page's token only read the forge.
    if (entry != null && entry.gitByKey) {
      return connected && _onItsHost(entry, repository) ? _workspaceFor(repository, null) : null;
    }
    final token = _token;
    return token == null ? null : _workspaceFor(repository, token);
  }

  Forge? _forge;
  int _accessGeneration = 0;

  /// Who the kept token logs in as, or null while none is kept or it was not accepted.
  ForgeAccount? account;

  /// Every repository the login reaches, or null before the forge answered.
  List<ForgeRepository>? repositories;

  /// What is typed into the search.
  String filter = '';

  /// Why the last thing asked did not happen, in words, or null.
  String? problem;

  /// Whether the forge is being asked right now.
  bool busy = false;

  /// Whether a token is kept and accepted.
  bool get connected => account != null;

  /// Whether each repository has a `project.yml` on its default branch, by full name, as the forge
  /// answered: asked for every repository once it is listed, so the list can say which are projects.
  final Map<String, bool> isProject = <String, bool>{};

  /// The repositories matching the search by name.
  List<ForgeRepository> get shown {
    final all = repositories ?? const <ForgeRepository>[];
    final wanted = filter.trim().toLowerCase();
    return all.where((each) => wanted.isEmpty || each.fullName.toLowerCase().contains(wanted)).toList();
  }

  /// Reads the forges set up here, and opens the one there is where there is only one. A GitHub
  /// token kept before the list existed becomes its first entry, under the key it was kept by.
  Future<void> load() => _asking(() async {
    await _readList();
    if (entries.length == 1 && current == null) await _open(entries.single);
  });

  /// Reads the forges set up here without asking any of them anything: what says, before a forge
  /// is used, which project's repository is on which.
  Future<void> readList() => _asking(_readList);

  Future<void> _readList() async {
    entries = <ForgeEntry>[for (final each in await _entries.read()) ?ForgeEntry.fromJson(each)];
    if (entries.isEmpty) {
      final before = await _tokens.read(_keptBefore);
      if (before != null && before.isNotEmpty) {
        entries = <ForgeEntry>[
          const ForgeEntry(
            id: _keptBefore,
            kind: 'github',
            name: 'GitHub',
            address: 'github.com',
            authentication: 'token',
          ),
        ];
        await _keep();
      }
    }
    loaded = true;
  }

  /// Shows [entry]'s repositories, with its kept token.
  Future<void> choose(ForgeEntry entry) => _asking(() => _open(entry));

  /// Registers a forge after checking the token kept by the terminal command.
  /// Answers the entry, or null where the forge did not accept it.
  Future<ForgeEntry?> add({required String name, required String address, String kind = 'github'}) async {
    ForgeEntry? made;
    await _asking(() async {
      final where = forgeAddress(address);
      final typed = await _tokens.read(where);
      if (typed == null || typed.isEmpty) {
        problem = 'No token is kept for $where. Enter it in the terminal first.';
        return;
      }
      final forge = _forgeFor(typed, where);
      final login = await forge.whoAmI();
      var id = where;
      for (var n = 2; entries.any((each) => each.id == id); n++) {
        id = '$where#$n';
      }
      final entry = ForgeEntry(
        id: id,
        kind: kind,
        name: name.trim().isEmpty ? where : name.trim(),
        address: where,
        authentication: 'token',
      );
      entries = <ForgeEntry>[...entries, entry];
      await _keep();
      made = entry;
      await _use(entry, forge, typed, login);
    });
    return made;
  }

  /// Renames an entry while retaining its authentication and confirmed access.
  Future<void> rename(ForgeEntry entry, String name) => _asking(() async {
    // The entry as kept now: one handed over before its page token changed keeps that change.
    final kept = _stored(entry);
    final renamed = kept.named(name.trim().isEmpty ? kept.name : name.trim());
    entries = [for (final each in entries) each.id == entry.id ? renamed : each];
    await _keep();
    if (current?.id == entry.id) current = renamed;
  });

  /// Renames an entry and reloads the token kept by the terminal command.
  Future<void> edit(ForgeEntry entry, {String? name}) => _asking(() async {
    final changed = entry.named(name == null || name.trim().isEmpty ? entry.name : name.trim());
    final renamed = ForgeEntry(
      id: changed.id,
      kind: changed.kind,
      name: changed.name,
      address: changed.address,
      authentication: 'token',
    );
    entries = <ForgeEntry>[for (final each in entries) each.id == entry.id ? renamed : each];
    await _keep();
    await _open(renamed);
  });

  /// Whether a token kept for [address] is one git may use: none a forge set up here keeps only to read its page.
  Future<bool> hasGitToken(String address) async {
    final there = entries.where((each) => forgeAddress(each.address) == forgeAddress(address));
    // A forge of that host whose git uses the token makes it a git token, whatever another forge reads with it.
    final forGit = there.any((each) => each.authentication == 'token');
    if (!forGit && there.any((each) => each.gitByKey && each.pageToken)) return false;
    return hasToken(address);
  }

  /// Whether the terminal command kept a token; no value reaches a widget.
  Future<bool> hasToken(String address) async {
    final kept = await _tokens.read(forgeAddress(address));
    return kept != null && kept.trim().isNotEmpty;
  }

  /// Stores the token kept for [address] in Core's vault as the person's credential of [instance], for the account
  /// the forge names, without exposing its value to a widget; under [id] where a record of the person's already
  /// names it, else under one made of the login and host. Answers whether the forge confirmed the account.
  Future<bool> handTokenToVault(
    String address,
    CredentialInstance instance, {
    CoreCredentials? core,
    String? id,
  }) async {
    final host = forgeAddress(address);
    // The token was kept for the forge at https://host/ alone: another port, scheme or host is another service.
    if (instance.address != 'https://$host/' || instance.path.isNotEmpty) {
      throw WorkspaceRefused(
        'The machine names ${instance.where} for this repository, not https://$host/, which the kept token is '
        'for. No token was sent.',
      );
    }
    final token = await _tokens.read(host);
    if (token == null || token.trim().isEmpty) {
      throw const WorkspaceRefused('No token is kept for this forge on this computer.');
    }
    final String login;
    try {
      login = (await _forgeFor(token, host).whoAmI()).login;
    } on ForgeRefused catch (refused) {
      throw WorkspaceRefused('The forge did not say whose the kept token is: ${refused.words}');
    }
    return (core ?? CoreCredentials()).declareToken(
      id: id ?? credentialIdFor(instance, login: login),
      instance: instance,
      login: login,
      token: token,
    );
  }

  /// Reads the page of [entry], a forge git reaches by SSH key, with the token the terminal command kept for its
  /// address. Git keeps using the key: the entry stays `ssh`, and no workspace ever gets that token.
  Future<void> addPageToken(ForgeEntry entry) => _asking(() async {
    if (!entry.gitByKey) return;
    final typed = await _tokens.read(entry.address);
    if (typed == null || typed.isEmpty) {
      problem = 'No token is kept for ${entry.address}. Enter it in the terminal first.';
      return;
    }
    final asked = ++_accessGeneration;
    final forge = _forgeFor(typed, entry.address);
    final login = await forge.whoAmI();
    final now = entries.where((each) => each.id == entry.id).firstOrNull;
    if (now == null) {
      // Removed while the forge answered: the token kept for it goes too, unless another forge uses it.
      await _dropTokenOf(entry.address);
      return;
    }
    final read = now.readWithToken(true);
    entries = <ForgeEntry>[for (final each in entries) each.id == entry.id ? read : each];
    await _keep();
    // The person's choice is kept; the page shows only while nothing else was opened or removed meanwhile.
    if (asked == _accessGeneration) await _use(read, forge, null, login, asked);
  });

  /// Stops reading the page of [entry] with a token; git keeps using the SSH key. The token leaves the keychain unless
  /// another forge set up here still uses it.
  Future<void> removePageToken(ForgeEntry entry) => _asking(() async {
    if (!entry.gitByKey || !entry.pageToken) return;
    final unread = _stored(entry).readWithToken(false);
    entries = <ForgeEntry>[for (final each in entries) each.id == entry.id ? unread : each];
    await _keep();
    if (current?.id == entry.id) {
      // A read of this forge still on its way is overtaken; one of another forge is not.
      _accessGeneration++;
      _close();
      current = unread;
    }
    await _dropTokenOf(entry.address);
    problem ??= keyOnlyWords(unread);
  });

  /// Removes [entry] here: its token out of the keychain where no other forge set up here uses it. **Nothing at the
  /// forge is touched**: the token stays valid there until the person revokes it; machine vaults keep their own
  /// entries. The entry goes first, so a token the keychain will not give up leaves no forge behind.
  Future<void> remove(ForgeEntry entry) => _asking(() async {
    entry = _stored(entry);
    entries = <ForgeEntry>[
      for (final each in entries)
        if (each.id != entry.id) each,
    ];
    await _keep();
    if (current?.id == entry.id) {
      _accessGeneration++;
      _close();
    }
    if (entry.authentication == 'token' || entry.pageToken) await _dropTokenOf(entry.address);
  });

  /// Takes the token kept for [address] out of the keychain where no forge set up here uses it any more, saying so
  /// where the keychain does not give it up.
  Future<void> _dropTokenOf(String address) async {
    if (entries.any((each) => each.address == address && (each.authentication == 'token' || each.pageToken))) return;
    try {
      await _tokens.delete(address);
    } on ForgeRefused catch (refused) {
      problem = 'The token for $address stays in the keychain: ${refused.words}';
    } on Object catch (error) {
      problem = 'The token for $address stays in the keychain: $error';
    }
  }

  /// Forgets the forge being used here. It stays valid at the forge until the person revokes it there.
  Future<void> forget() async {
    final entry = current;
    if (entry != null) await remove(entry);
  }

  /// Puts the chosen forge away, so another can be chosen.
  void putAway() {
    _close();
    notifyListeners();
  }

  /// A forge for [entry], with its kept token, without changing which one is shown: what a
  /// project's own tools reach its repositories with. Null where no token is kept for it, or where git reaches it by
  /// SSH key and the person added no token for its page. `token` is what git may use: null by key, so the page's
  /// token reads the forge and never reaches git.
  Future<({Forge forge, String? token})?> reach(ForgeEntry entry) async {
    if (entry.gitByKey && !entry.pageToken) return null;
    final token = await _tokens.read(entry.address);
    if (token == null || token.isEmpty) return null;
    return (forge: _forgeFor(token, entry.address), token: entry.gitByKey ? null : token);
  }

  /// The host key fingerprints the first forge kept here publishes for itself; none where none answers.
  Future<List<String>> publishedHostKeys() async {
    for (final entry in entries) {
      try {
        final reached = await reach(entry);
        if (reached != null) return await reached.forge.hostKeyFingerprints();
      } on Object {
        continue;
      }
    }
    return const <String>[];
  }

  /// The working folder for [repository] on [entry] with [token]: a project's own tools clone with the forge's token
  /// they reached it with, or by key where [token] is null, then only on the forge's own host.
  ProjectWorkspace workspaceWith(ForgeEntry entry, ForgeRepository repository, String? token) {
    if (token == null && !_onItsHost(entry, repository)) {
      throw WorkspaceRefused(
        '${entry.name} answered ${repository.fullName} at ${hostOf(repository.httpsUrl) ?? repository.httpsUrl}, '
        'not at ${entry.address}, so git does not clone it by your key.',
      );
    }
    return _workspaceFor(repository, token);
  }

  /// Whether [repository], as the forge answered it, lies on [entry]'s own host.
  static bool _onItsHost(ForgeEntry entry, ForgeRepository repository) =>
      hostOf(repository.httpsUrl) == hostOf('https://${entry.address}/');

  /// [entry] as it is kept now, or [entry] itself where it is not kept here.
  ForgeEntry _stored(ForgeEntry entry) => entries.where((each) => each.id == entry.id).firstOrNull ?? entry;

  /// The entry whose forge holds [url], a repository's address as git reaches it, or null.
  ForgeEntry? holding(String url) {
    final host = hostOf(url);
    return host == null ? null : entries.where((each) => each.address == host).firstOrNull;
  }

  Future<void> _open(ForgeEntry entry) async {
    // A forge set up here is opened as kept now: a page token taken back since is not used.
    if (!entry.isHost) entry = _stored(entry);
    final generation = ++_accessGeneration;
    if (entry.isHost &&
        !hostEntries.any(
          (current) =>
              current.id == entry.id &&
              current.browserAddress == entry.browserAddress &&
              current.gitAddress == entry.gitAddress,
        )) {
      throw const ForgeRefused('The machine forge tunnel is no longer reached.');
    }
    if (entry.gitByKey) {
      if (!entry.pageToken) {
        _close();
        current = entry;
        problem = keyOnlyWords(entry);
        return;
      }
      final token = await _tokens.read(entry.address);
      if (token == null || token.isEmpty) {
        _close();
        current = entry;
        problem =
            "No token for ${entry.name}'s page is kept on this computer any more; git keeps using your SSH key. "
            'Add a token for the page to read it.';
        return;
      }
      await _use(entry, _forgeFor(token, entry.address), null, null, generation);
      return;
    }
    if (entry.isHost) {
      if (current?.id != entry.id) {
        _close();
        current = entry;
      }
      final access = identityAccess;
      if (access == null) {
        problem = "This window does not read a machine forge's page; open it in the browser through its tunnel.";
        return;
      }
      if (entry.isHost && entry.browserAddress == null) {
        throw const ForgeRefused('The machine forge has no confirmed tunnel address.');
      }
      final forge = await access(entry);
      final login = await forge.whoAmI();
      final found = await forge.repositories();
      if (generation != _accessGeneration) return;
      _close();
      current = entry;
      _forge = forge;
      account = login;
      repositories = found;
      unawaited(_askWhichAreProjects(forge, found));
      return;
    }
    final token = await _tokens.read(entry.address);
    if (token == null || token.isEmpty) {
      _close();
      current = entry;
      problem = 'No token is kept for ${entry.name} on this computer any more. Use a token only if you choose it.';
      return;
    }
    final forge = _forgeFor(token, entry.address);
    await _use(entry, forge, token, null, generation);
  }

  void _close() {
    isProject.clear();
    _forge = null;
    _token = null;
    account = null;
    repositories = null;
    current = null;
  }

  Future<void> _keep() => _entries.write(<Map<String, Object?>>[for (final each in entries) each.toJson()]);

  /// Asks the forge again what the login reaches.
  Future<void> refresh() => _asking(() async {
    final forge = _forge;
    if (forge != null) repositories = await forge.repositories();
  });

  /// Narrows the list to what matches [typed].
  void search(String typed) {
    filter = typed;
    notifyListeners();
  }

  /// The forge the token reaches, for what comes after picking a repository.
  Forge? get forge => _forge;

  /// Shows [entry] read through [forge]; [token] is what git uses, null by key. A read [generation] overtaken by a
  /// removal or another forge's opening leaves the page as that left it.
  Future<void> _use(ForgeEntry entry, Forge forge, String? token, ForgeAccount? login, [int? generation]) async {
    final asked = generation ?? ++_accessGeneration;
    // The forge's head shows while it answers; what it answers only while no removal or other forge overtook it.
    _close();
    current = entry;
    final who = login ?? await forge.whoAmI();
    if (asked != _accessGeneration) return;
    account = who;
    _forge = forge;
    _token = token;
    final found = await forge.repositories();
    if (asked != _accessGeneration) return;
    repositories = found;
    isProject.clear();
    unawaited(_askWhichAreProjects(forge, found));
  }

  /// Asks, a few at a time, which repositories have a `project.yml`.
  Future<void> _askWhichAreProjects(Forge forge, List<ForgeRepository> found) => _eachOf(found, forge, (each) async {
    try {
      isProject[each.fullName] = await forge.hasProjectFile(each);
    } on ForgeRefused {
      // Said as not known: the row then offers nothing it cannot back.
    }
  });

  /// Runs [ask] for every one of [found], twelve at a time over the forge's one connection, for as
  /// long as [forge] is still the one connected.
  Future<void> _eachOf(List<ForgeRepository> found, Forge forge, Future<void> Function(ForgeRepository) ask) async {
    final queue = List<ForgeRepository>.of(found);
    Future<void> worker() async {
      while (queue.isNotEmpty && identical(_forge, forge)) {
        await ask(queue.removeLast());
        notifyListeners();
      }
    }

    await Future.wait(<Future<void>>[for (var i = 0; i < 12; i++) worker()]);
  }

  Future<void> _asking(Future<void> Function() action) async {
    busy = true;
    problem = null;
    notifyListeners();
    try {
      await action();
    } on ForgeRefused catch (refused) {
      problem = refused.words;
    } on FormatException catch (error) {
      problem = error.message;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

/// A forge of *My forges*: one set up in this window, one a machine holds a credential for, or both at once.
@immutable
class ListedForge {
  /// Constructor taking the forge's host and where it comes from.
  const ListedForge({required this.address, this.entry, this.held = const <CredentialRecord>[]});

  /// The forge's host, as a forge entry's address is written.
  final String address;

  /// The forge as it was set up in this window, or null where only a machine holds a credential for it.
  final ForgeEntry? entry;

  /// The person's credentials the machine holds for this forge's git, each by id, kind and source; never with a
  /// value.
  final List<CredentialRecord> held;
}

/// The forges of [entries], each with the person's credentials in [held] - a machine's records - that serve git at
/// its host, then one forge per host only the machine holds a credential for, in the order recorded. A forge both
/// set up here and recorded there is one forge with both sources.
List<ListedForge> listedForges(List<ForgeEntry> entries, List<CredentialRecord> held) {
  final forGit = <(String, CredentialRecord)>[
    for (final each in held)
      if (each.serves('git') && each.holder.kind == 'PERSON')
        if (hostOf(each.instance.address) case final host?) (host, each),
  ];
  List<CredentialRecord> heldFor(String host) => [
    for (final (at, each) in forGit)
      if (at == host) each,
  ];
  final listed = <ListedForge>[
    for (final entry in entries)
      ListedForge(address: entry.address, entry: entry, held: entry.isHost ? const [] : heldFor(entry.address)),
  ];
  final hosts = <String>{
    for (final entry in entries)
      if (!entry.isHost) entry.address,
  };
  for (final (host, _) in forGit) {
    if (hosts.add(host)) listed.add(ListedForge(address: host, held: heldFor(host)));
  }
  return listed;
}

/// The host a repository's address names, as a forge entry's address is written: `github.com` for
/// `git@github.com:acme/api.git` and `https://github.com/acme/api`. Null for a local path.
String? hostOf(String url) {
  final scp = RegExp(r'^[^@/:]+@([^:/]+):').firstMatch(url.trim());
  if (scp != null) return scp.group(1)!.toLowerCase();
  final uri = Uri.tryParse(url.trim());
  return uri == null || uri.host.isEmpty ? null : uri.host.toLowerCase();
}

/// `owner/name` for a repository's address on any host, or null.
String? fullNameOf(String url) {
  final match = RegExp(r'^(?:[^@/:]+@[^:/]+:|[a-z+]+://(?:[^@/]+@)?[^/]+/)([^/]+/[^/]+?)(?:\.git)?/?$')
      .firstMatch(url.trim());
  return match?.group(1);
}

/// Whether a repository URL belongs to this exact central or tunnel forge.
bool forgeHoldsUrl(ForgeEntry entry, String url) {
  if (!entry.isHost) return hostOf(url) == entry.address;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.userInfo.isNotEmpty) return false;
  final endpoints = [entry.browserAddress, entry.gitEndpoint];
  return endpoints.any(
    (endpoint) =>
        endpoint != null && uri.scheme == endpoint.scheme && uri.host == endpoint.host && uri.port == endpoint.port,
  );
}
