import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/forge_saving.dart';

import '../features/support/world.dart';

/// Tokens in memory that record each read, and throw where [unreadable] is set, as a locked system store does.
class _Tokens extends MemoryForgeTokens {
  final reads = <String>[];
  bool unreadable = false;

  @override
  Future<String?> read(String forge) async {
    reads.add(forge);
    if (unreadable) throw const FileSystemException('The secret service is not running');
    return super.read(forge);
  }
}

ForgeRepository _repository(String fullName) => ForgeRepository(
  fullName: fullName,
  sshUrl: 'git@github.com:$fullName.git',
  httpsUrl: 'https://github.com/$fullName.git',
  defaultBranch: 'main',
  admin: true,
  push: true,
  private: true,
);

typedef _Open = ({_Tokens tokens, FakeForge forge, ForgeConnection forges, List<String> log});

/// The forges of a window over a [FakeForge] reaching two repositories; with [identity] the person's SSH identity
/// reaches it too.
_Open _open({bool identity = false}) {
  final tokens = _Tokens();
  final forge = FakeForge()..repositoriesHere = <ForgeRepository>[_repository('alice/one'), _repository('alice/two')];
  final forges = ForgeConnection(
    tokens,
    forgeFor: (token, address) {
      forge.tokensTried.add(token);
      return forge;
    },
    identityAccess: identity
        ? (entry) async {
            forge.tokensTried.add(forge.accepts);
            return forge;
          }
        : null,
  );
  addTearDown(forges.dispose);
  return (tokens: tokens, forge: forge, forges: forges, log: <String>[]);
}

/// Saves on [o]'s forges, recording the token question in its log; [kept] is what the terminal answers, and
/// [stillHere] the form.
Future<ForgeSaved> _save(
  _Open o, {
  ForgeEntry? editing,
  String name = 'Work',
  String address = 'github.com',
  bool useToken = false,
  bool kept = true,
  bool Function()? stillHere,
}) => ForgeSaving(o.forges).save(
  editing: editing,
  name: name,
  address: address,
  useToken: useToken,
  askForToken: (address) async {
    o.log.add('token for $address');
    return kept;
  },
  stillHere: stillHere ?? () => true,
);

void main() {
  test('a malformed address is refused before anything is asked or kept', () async {
    final o = _open();

    final saved = await _save(o, address: 'https://github.com', useToken: true);

    expect(saved, (done: null, problem: 'Use a plain forge host name, such as github.com.'));
    expect(o.log, isEmpty);
    expect(o.tokens.reads, isEmpty);
    expect(o.forges.entries, isEmpty);
  });

  test("a forge edited without a token is renamed at its own address, whatever is typed there", () async {
    final o = _open();
    final entry = (await o.forges.addIdentity(name: 'Old', address: 'github.com'))!;

    final saved = await _save(o, editing: entry, name: ' Work ', address: 'not an address');

    expect(saved, (done: 'Work is kept.', problem: null));
    expect(o.log, isEmpty);
    expect(o.forges.entries.single.name, 'Work');
    expect(o.forges.entries.single.authentication, 'ssh');
  });

  // Harm: a forge set up by key says a feature is not there yet, or is read with a token nobody added for it.
  test('a forge added for an SSH key says git uses the key and its page needs a token', () async {
    final o = _open(identity: true);
    await o.tokens.write('github.com', 'ghp_accepted');

    final saved = await _save(o);

    expect(saved, (done: 'Work is set up: git uses your SSH key. Add a token for the page to read it.', problem: null));
    expect(o.log, isEmpty);
    expect(o.forges.entries.single.authentication, 'ssh');
    expect(o.forges.connected, isFalse);
    expect(
      o.forges.problem,
      "Work's page is read with a token; git keeps using your SSH key. Add a token for the page to read it.",
    );
    // A token kept for another purpose does not start reading the forge unasked.
    expect(o.forge.tokensTried, isEmpty);
  });

  // Harm: a forge saved without its token.
  test('a token the terminal did not keep is refused in words, and nothing is added', () async {
    final o = _open();

    final saved = await _save(o, useToken: true);

    expect(saved, (done: null, problem: 'No token is kept for github.com. Enter it in the terminal.'));
    expect(o.log, <String>['token for github.com']);
    expect(o.forges.entries, isEmpty);
  });

  test('a token terminal put away does nothing more', () async {
    final o = _open();

    final saved = await _save(o, useToken: true, kept: false);

    expect(saved, (done: null, problem: null));
    expect(o.log, <String>['token for github.com']);
    expect(o.tokens.reads, isEmpty);
    expect(o.forges.entries, isEmpty);
  });

  test('a form gone while the token was entered does nothing more', () async {
    final o = _open();
    await o.tokens.write('github.com', o.forge.accepts);

    final saved = await _save(o, useToken: true, stillHere: () => o.log.isEmpty);

    expect(saved, (done: null, problem: null));
    expect(o.log, <String>['token for github.com']);
    expect(o.tokens.reads, isEmpty);
    expect(o.forges.entries, isEmpty);
  });

  test('a forge added with a token says who it logs in as and what it reaches', () async {
    final o = _open();
    await o.tokens.write('github.com', o.forge.accepts);

    final saved = await _save(o, useToken: true, address: 'GitHub.com');

    expect(saved, (done: 'Work is set up: logged in as alice, it reaches 2 repositories.', problem: null));
    expect(o.log, <String>['token for github.com'], reason: 'the token is asked for the checked address');
    expect(o.forges.entries.single.authentication, 'token');
    expect(o.forge.tokensTried, <String>[o.forge.accepts]);
  });

  test('a token the forge refuses adds nothing and says nothing done', () async {
    final o = _open();
    await o.tokens.write('github.com', 'ghp_wrong');

    final saved = await _save(o, useToken: true);

    expect(saved, (done: null, problem: null));
    expect(o.forges.entries, isEmpty);
    expect(o.forges.problem, contains('does not accept this token'));
  });

  test('a forge edited with a token takes it from the terminal', () async {
    final o = _open();
    final entry = (await o.forges.addIdentity(name: 'Old', address: 'github.com'))!;
    await o.tokens.write('github.com', o.forge.accepts);

    final saved = await _save(o, editing: entry, name: 'Work', useToken: true);

    expect(saved, (done: 'Work has its token from the terminal.', problem: null));
    expect(o.log, <String>['token for github.com']);
    expect(o.forges.entries.single.name, 'Work');
    expect(o.forges.entries.single.authentication, 'token');
    expect(o.forges.connected, isTrue);
  });

  // Harm: a forge saved without its token, or a store that failed read as no token.
  test('a secret store that cannot be read is answered in words, and nothing is added', () async {
    final o = _open();
    o.tokens.unreadable = true;

    final saved = await _save(o, useToken: true);

    expect(saved, (done: null, problem: 'The system secret store could not be read.'));
    expect(o.log, <String>['token for github.com']);
    expect(o.tokens.reads, <String>['github.com']);
    expect(o.forges.entries, isEmpty);
  });
}
