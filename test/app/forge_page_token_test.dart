import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/project_workspace.dart';

import '../features/support/world.dart';

ForgeRepository _repository(String fullName) => ForgeRepository(
  fullName: fullName,
  sshUrl: 'git@github.com:$fullName.git',
  httpsUrl: 'https://github.com/$fullName.git',
  defaultBranch: 'main',
  admin: true,
  push: true,
  private: true,
);

/// Tokens in memory whose delete can be refused, as a keychain that holds a token the environment gave.
class _Tokens extends MemoryForgeTokens {
  bool refuseDelete = false;
  final deleted = <String>[];

  @override
  Future<void> delete(String forge) async {
    if (refuseDelete) throw const ForgeRefused('the environment gave it');
    deleted.add(forge);
    await super.delete(forge);
  }
}

typedef _Open = ({
  _Tokens tokens,
  FakeForge forge,
  ForgeConnection forges,
  MemoryForgeEntries kept,
  List<String?> workspaceTokens,
});

/// A window's forges over a `FakeForge` reaching two repositories, its list in `kept`, with [stored] entries already
/// set up; each working folder made records the token it was given.
Future<_Open> _open(List<Map<String, Object?>> stored) async {
  final tokens = _Tokens();
  final kept = MemoryForgeEntries();
  await kept.write(stored);
  final forge = FakeForge()..repositoriesHere = <ForgeRepository>[_repository('alice/one'), _repository('alice/two')];
  final workspaceTokens = <String?>[];
  final forges = ForgeConnection(
    tokens,
    entries: kept,
    forgeFor: (token, address) {
      forge.tokensTried.add(token);
      return forge;
    },
    workspaceFor: (repository, token) {
      workspaceTokens.add(token);
      return ProjectWorkspace(repository, token, root: '/nonexistent/porelo-work');
    },
  );
  addTearDown(forges.dispose);
  return (tokens: tokens, forge: forge, forges: forges, kept: kept, workspaceTokens: workspaceTokens);
}

Map<String, Object?> _byKey({String id = 'github.com', bool pageToken = false}) => <String, Object?>{
  'id': id,
  'kind': 'github',
  'name': 'Work',
  'address': 'github.com',
  'authentication': 'ssh',
  if (pageToken) 'pageToken': true,
};

void main() {
  // Harm: the forge's page stays unread for good, or its token reaches git and pushes over HTTPS.
  test('a token added for the page reads the forge, and git keeps the key', () async {
    final o = await _open(<Map<String, Object?>>[_byKey()]);
    await o.forges.load();
    expect(o.forges.connected, isFalse);
    await o.tokens.write('github.com', 'ghp_accepted');

    await o.forges.addPageToken(o.forges.entries.single);

    expect(o.forges.problem, isNull);
    expect(o.forges.account?.login, 'alice');
    expect(o.forges.repositories?.map((each) => each.fullName), <String>['alice/one', 'alice/two']);
    final entry = o.forges.entries.single;
    expect(entry.authentication, 'ssh');
    expect(entry.pageToken, isTrue);
    expect(await o.kept.read(), <Object?>[_byKey(pageToken: true)]);
    final workspace = o.forges.workspace(_repository('alice/one'))!;
    expect(workspace.byKey, isTrue);
    expect(o.workspaceTokens, <String?>[null]);
  });

  // Harm: a project's own tools take the page's token for git, through the forge reached for its repository.
  test('a forge reached for a project by key gives git no token', () async {
    final o = await _open(<Map<String, Object?>>[_byKey(pageToken: true)]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();

    final reached = await o.forges.reach(o.forges.entries.single);

    expect(reached, isNotNull);
    expect(reached!.token, isNull);
    expect(o.forges.workspaceWith(o.forges.entries.single, _repository('alice/one'), reached.token).byKey, isTrue);
  });

  // Harm: a forge answering for a repository on another host has git clone it there with the person's key.
  test('a repository the forge answers on another host gets no working folder by key', () async {
    final o = await _open(<Map<String, Object?>>[_byKey(pageToken: true)]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.load();
    const elsewhere = ForgeRepository(
      fullName: 'alice/one',
      sshUrl: 'git@other.example.org:alice/one.git',
      httpsUrl: 'https://other.example.org/alice/one.git',
      defaultBranch: 'main',
      admin: true,
      push: true,
      private: true,
    );

    expect(o.forges.workspace(elsewhere), isNull);
    expect(
      () => o.forges.workspaceWith(o.forges.entries.single, elsewhere, null),
      throwsA(isA<WorkspaceRefused>().having((refused) => refused.words, 'words', contains('other.example.org'))),
    );
    expect(o.workspaceTokens, isEmpty);
  });

  // Harm: a machine's forge loses the token its project's branches are read with.
  test('a machine forge is reached with the token kept for it, as before', () async {
    final o = await _open(<Map<String, Object?>>[]);
    await o.tokens.write('public.example.org', 'ghp_accepted');
    final host = ForgeEntry(
      id: 'host/first',
      kind: 'forgejo',
      name: 'First',
      address: 'public.example.org',
      hostMachine: 'first',
      tunnelAddress: Uri.parse('http://first.localhost:3001/'),
    );

    final reached = await o.forges.reach(host);

    expect(reached?.token, 'ghp_accepted');
  });

  // Harm: a forge removed while its page token is checked comes back, read, with a working folder.
  test('a forge removed while its page token is checked does not come back', () async {
    final o = await _open(<Map<String, Object?>>[_byKey()]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();
    final held = Completer<void>();
    o.forge.answersLater = held;

    final adding = o.forges.addPageToken(o.forges.entries.single);
    await pumpEventQueue();
    await o.forges.remove(o.forges.entries.single);
    held.complete();
    await adding;

    expect(o.forges.entries, isEmpty);
    expect(await o.kept.read(), isEmpty);
    expect(o.forges.current, isNull);
    expect(o.forges.connected, isFalse);
    expect(await o.tokens.read('github.com'), isNull);
  });

  // Harm: removing one forge leaves another, still being read, looking chosen but never read.
  test('a forge being read stays read when another forge is removed', () async {
    final o = await _open(<Map<String, Object?>>[
      _byKey(pageToken: true),
      <String, Object?>{
        'id': 'forge.example.org',
        'kind': 'github',
        'name': 'Other',
        'address': 'forge.example.org',
        'authentication': 'token',
      },
    ]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();
    final held = Completer<void>();
    o.forge.answersLater = held;

    final reading = o.forges.choose(o.forges.entries.first);
    await pumpEventQueue();
    await o.forges.remove(o.forges.entries.last);
    held.complete();
    await reading;

    expect(o.forges.current?.id, 'github.com');
    expect(o.forges.connected, isTrue);
    expect(o.forges.repositories, hasLength(2));
  });

  // Harm: a rename made with the entry as it stood before its page token was added takes that consent back.
  test('a rename with an entry handed over before its page token keeps the page token', () async {
    final o = await _open(<Map<String, Object?>>[_byKey()]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();
    final before = o.forges.entries.single;
    await o.forges.addPageToken(before);

    await o.forges.rename(before, 'Home');

    expect(o.forges.entries.single.name, 'Home');
    expect(o.forges.entries.single.pageToken, isTrue);
  });

  // Harm: an entry handed over before its page token was taken back reads the page with it anyway.
  test('an entry handed over before its page token was taken back is not read with it', () async {
    final o = await _open(<Map<String, Object?>>[_byKey(pageToken: true), _byKey(id: 'github.com#2', pageToken: true)]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();
    final before = o.forges.entries.first;
    await o.forges.removePageToken(before);

    await o.forges.choose(before);

    expect(o.forges.connected, isFalse);
    expect(o.forges.problem, keyOnlyWords(o.forges.entries.first));
    expect(o.forge.tokensTried, isEmpty);
  });

  // Harm: a token forge whose list cannot be read loses its login, so the person cannot tell the token works.
  test('a token forge whose list cannot be read keeps its login', () async {
    final o = await _open(<Map<String, Object?>>[
      <String, Object?>{
        'id': 'github.com',
        'kind': 'github',
        'name': 'Work',
        'address': 'github.com',
        'authentication': 'token',
      },
    ]);
    await o.tokens.write('github.com', 'ghp_accepted');
    o.forge.refuseRepositories = true;

    await o.forges.load();

    expect(o.forges.account?.login, 'alice');
    expect(o.forges.problem, isNotNull);
  });

  // Harm: a token kept for another purpose starts reading a forge set up by key without the person adding it.
  test('a forge set up by key before is not read with a token kept for its host', () async {
    final o = await _open(<Map<String, Object?>>[_byKey()]);
    await o.tokens.write('github.com', 'ghp_accepted');

    await o.forges.load();

    expect(o.forges.connected, isFalse);
    expect(o.forge.tokensTried, isEmpty);
    expect(await o.forges.reach(o.forges.entries.single), isNull);
  });

  // Harm: a page's token is handed to a machine's vault as a git credential without the person giving it.
  test('a token kept only for a page is no git token', () async {
    final o = await _open(<Map<String, Object?>>[_byKey(pageToken: true)]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();

    expect(await o.forges.hasToken('github.com'), isTrue);
    expect(await o.forges.hasGitToken('github.com'), isFalse);
  });

  // Harm: the page stays read after its token went, or the key's forge goes with it.
  test('removing the page token leaves the forge set up by key, unread', () async {
    final o = await _open(<Map<String, Object?>>[_byKey(pageToken: true)]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.load();
    expect(o.forges.connected, isTrue);

    await o.forges.removePageToken(o.forges.entries.single);

    expect(o.forges.connected, isFalse);
    expect(o.forges.entries.single.authentication, 'ssh');
    expect(o.forges.entries.single.pageToken, isFalse);
    expect(o.tokens.deleted, <String>['github.com']);
  });

  // Harm: removing one forge takes the token another forge of the same host still pushes with.
  test('a token another forge of the host uses stays when one forge goes', () async {
    final o = await _open(<Map<String, Object?>>[
      _byKey(pageToken: true),
      <String, Object?>{
        'id': 'github.com#2',
        'kind': 'github',
        'name': 'Private',
        'address': 'github.com',
        'authentication': 'token',
      },
    ]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();

    await o.forges.remove(o.forges.entries.first);

    expect(o.forges.entries.map((each) => each.id), <String>['github.com#2']);
    expect(o.tokens.deleted, isEmpty);
  });

  // Harm: a keychain that will not give up a token keeps a forge the person removed.
  test('a forge goes even where the keychain keeps its token, and says so', () async {
    final o = await _open(<Map<String, Object?>>[_byKey(pageToken: true)]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();
    o.tokens.refuseDelete = true;

    await o.forges.remove(o.forges.entries.single);

    expect(o.forges.entries, isEmpty);
    expect(await o.kept.read(), isEmpty);
    expect(o.forges.problem, 'The token for github.com stays in the keychain: the environment gave it');
  });

  // Harm: a read still on its way when the page token goes brings the page, and a workspace, back.
  test('a read overtaken by the page token going leaves the forge unread', () async {
    final o = await _open(<Map<String, Object?>>[_byKey(pageToken: true)]);
    await o.tokens.write('github.com', 'ghp_accepted');
    await o.forges.readList();
    final held = Completer<void>();
    o.forge.answersLater = held;

    final reading = o.forges.choose(o.forges.entries.single);
    await pumpEventQueue();
    await o.forges.removePageToken(o.forges.entries.single);
    held.complete();
    await reading;

    expect(o.forges.connected, isFalse);
    expect(o.forges.repositories, isNull);
    expect(o.forges.workspace(_repository('alice/one')), isNull);
  });
}
