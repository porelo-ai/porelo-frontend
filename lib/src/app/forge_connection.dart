import 'dart:async';
import 'dart:convert';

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
    this.hostMachine,
    this.tunnelAddress,
    this.gitAddress,
    this.comments,
  });

  /// How a machine's tasks read this forge's comments, as the person chose it: `TRUSTED` or `EXTENDED`; null where they
  /// chose nothing, which a machine reads as extended unless it was told trusted before.
  final String? comments;

  /// Whether the person chose to trust this forge's comments.
  bool get trusted => comments == 'TRUSTED';

  /// The explicit access choice, defaulting to the person's SSH identity.
  final String authentication;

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
    'comments': ?comments,
  };

  /// Read back from what was stored, or null where it is not one.
  static ForgeEntry? fromJson(Object? stored) {
    if (stored is! Map) return null;
    final id = stored['id'], kind = stored['kind'], name = stored['name'], address = stored['address'];
    if (id is! String || kind is! String || name is! String || address is! String) return null;
    if (id.isEmpty || address.isEmpty) return null;
    final authentication = stored['authentication'];
    if (authentication != null && authentication != 'ssh' && authentication != 'token') return null;
    // A reading this build does not know is dropped, never the forge: unchosen is the stricter reading.
    final comments = switch (stored['comments']) {
      final String chosen when chosen == 'TRUSTED' || chosen == 'EXTENDED' => chosen,
      _ => null,
    };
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
      comments: comments,
    );
  }

  /// The same entry with another name.
  ForgeEntry named(String name) => ForgeEntry(
    id: id,
    kind: kind,
    name: name,
    address: address,
    authentication: authentication,
    hostMachine: hostMachine,
    tunnelAddress: tunnelAddress,
    gitAddress: gitAddress,
    comments: comments,
  );

  /// The same entry with its comments read as [comments], `TRUSTED` or `EXTENDED`.
  ForgeEntry readingComments(String comments) => ForgeEntry(
    id: id,
    kind: kind,
    name: name,
    address: address,
    authentication: authentication,
    hostMachine: hostMachine,
    tunnelAddress: tunnelAddress,
    gitAddress: gitAddress,
    comments: comments,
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

/// Makes the working folder for a repository, with the token that reaches it. Injectable likewise.
typedef WorkspaceFor = ProjectWorkspace Function(ForgeRepository repository, String token);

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
    final renamed = entry.named(name.trim().isEmpty ? entry.name : name.trim());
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
      comments: changed.comments,
    );
    entries = <ForgeEntry>[for (final each in entries) each.id == entry.id ? renamed : each];
    await _keep();
    await _open(renamed);
  });

  /// Keeps how machines' tasks read [entry]'s comments, `TRUSTED` or `EXTENDED`, as the person chose it.
  Future<void> readComments(ForgeEntry entry, String comments) => _asking(() async {
    if (comments != 'TRUSTED' && comments != 'EXTENDED') throw ArgumentError.value(comments, 'comments');
    entries = <ForgeEntry>[for (final each in entries) each.id == entry.id ? each.readingComments(comments) : each];
    if (current?.id == entry.id) current = current!.readingComments(comments);
    await _keep();
  });

  /// Whether the terminal command kept a token; no value reaches a widget.
  Future<bool> hasToken(String address) async {
    final kept = await _tokens.read(forgeAddress(address));
    return kept != null && kept.trim().isNotEmpty;
  }

  /// Runs [command] with the token kept for [address] on its standard input, and answers what it said
  /// with the token taken out: no value reaches a command line, a widget or a log.
  Future<Ran> feedKeptToken(String address, List<String> command, {RunHere run = runHere}) async {
    final token = await _tokens.read(forgeAddress(address));
    if (token == null || token.trim().isEmpty) {
      throw const WorkspaceRefused('No token is kept for this forge on this computer.');
    }
    final kept = token.trim();
    // One line goes to the machine, so a token of more would leave the rest unsaid and unredacted.
    if (RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(kept)) {
      throw const WorkspaceRefused('The token kept for this forge is not one word, so it was not sent. Sign in again.');
    }
    final ran = await run(command.first, command.sublist(1), input: '$kept\n');
    final encoded = base64.encode(utf8.encode(kept));
    String clean(String said) => said.replaceAll(kept, '[redacted]').replaceAll(encoded, '[redacted]');
    return (code: ran.code, out: clean(ran.out), err: clean(ran.err));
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

  /// Removes [entry] here: its token out of the keychain. **Nothing at the forge is touched**: the
  /// token stays valid there until the person revokes it; machine vaults keep their own entries.
  Future<void> remove(ForgeEntry entry) => _asking(() async {
    if (entry.authentication == 'token') await _tokens.delete(entry.address);
    entries = <ForgeEntry>[
      for (final each in entries)
        if (each.id != entry.id) each,
    ];
    await _keep();
    if (current?.id == entry.id) _close();
  });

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
  /// project's own tools reach its repositories with. Null where no token is kept for it.
  Future<({Forge forge, String token})?> reach(ForgeEntry entry) async {
    final token = await _tokens.read(entry.address);
    if (token == null || token.isEmpty) return null;
    return (forge: _forgeFor(token, entry.address), token: token);
  }

  /// The working folder for [repository] with [token]: a project's own tools clone with the
  /// forge's token they reached it with.
  ProjectWorkspace workspaceWith(ForgeRepository repository, String token) => _workspaceFor(repository, token);

  /// The entry whose forge holds [url], a repository's address as git reaches it, or null.
  ForgeEntry? holding(String url) {
    final host = hostOf(url);
    return host == null ? null : entries.where((each) => each.address == host).firstOrNull;
  }

  Future<void> _open(ForgeEntry entry) async {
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
    if (entry.authentication == 'ssh' || entry.isHost) {
      if (current?.id != entry.id) {
        _close();
        current = entry;
      }
      final access = identityAccess;
      if (access == null) {
        problem = 'SSH identity access is not available yet. Your key remains the default; use a token only if you choose it.';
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
    await _use(entry, forge, token, null);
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

  Future<void> _use(ForgeEntry entry, Forge forge, String token, ForgeAccount? login) async {
    _close();
    current = entry;
    account = login ?? await forge.whoAmI();
    _forge = forge;
    _token = token;
    final found = await forge.repositories();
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
