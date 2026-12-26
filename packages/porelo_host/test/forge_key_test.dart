import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

import '../bin/porelo_host.dart' as cli;

void main() {
  // Harm: a name read another way would leave the token kept earlier in the store, or remove another entry.
  test('forge entries share the normalized host name', () {
    expect(forgeTokenName('Git.Example.org'), 'porelo-forge-token:git.example.org');
    for (final host in [
      'https://github.com',
      'github.com/other',
      'github.com\n',
      'user@github.com',
      'github.com:443',
      '-github.com',
      'github..com',
      'a.${'b' * 64}',
      '${'a.' * 127}b',
      'scaleway',
    ]) {
      expect(
        () => forgeTokenName(host),
        throwsFormatException,
        reason: 'a public host name cannot carry shell syntax or an arbitrary store key',
      );
    }
  });

  // Harm: a forge token taken in here again would lie on this computer beside the machines' own, where nothing uses it.
  test('no forge token is taken in: key set and key sign-in for a forge are refused before anything is read', () async {
    for (final arguments in [
      ['set', 'git.example.org'],
      ['sign-in', 'git.example.org'],
      ['check', 'git.example.org'],
      ['set', 'scaleway'],
    ]) {
      final store = _Store({'porelo-forge-token:git.example.org': 'kept-before'});
      final errors = StringBuffer();
      final code = await cli.runKeyCommand(arguments, openStore: () => store, errors: errors);
      expect(code, 64, reason: '$arguments: $errors');
      expect(store.values, {'porelo-forge-token:git.example.org': 'kept-before'}, reason: '$arguments');
    }
  });

  // Harm: on a Mac the command ends as an unforeseen fault, and a person looks for a token that is not there.
  test('key forget on a system without a store says that no key is kept there', () async {
    final errors = StringBuffer();
    SecretStore none() => throw UnsupportedError('no secret store on macos');
    expect(await cli.runKeyCommand(['forget', 'github.com'], openStore: none, errors: errors), Exit.done);
    expect('$errors', contains('no key for github.com is kept here'));
  });

  // Harm: a person is told that no token is kept while the store still holds it.
  test('key forget never says that no key is kept once a store opened', () async {
    final errors = StringBuffer();
    await expectLater(
      cli.runKeyCommand(['forget', 'github.com'], openStore: _StoreThatCannotRemove.new, errors: errors),
      throwsUnsupportedError,
    );
    expect('$errors', isNot(contains('no key for')));
  });

  // Harm: a person could not remove a token kept earlier, or lost another entry with it.
  test('key forget removes exactly the entry of the forge named', () async {
    final store = _Store({
      'porelo-forge-token:git.example.org': 'one',
      'porelo-forge-token:github.com': 'two',
      'other-program': 'three',
    });
    final errors = StringBuffer();
    final code = await cli.runKeyCommand(['forget', 'Git.Example.org'], openStore: () => store, errors: errors);
    expect(code, 0, reason: '$errors');
    expect(store.values, {'porelo-forge-token:github.com': 'two', 'other-program': 'three'});
    expect('$errors', isNot(contains('one')), reason: 'the value is never said');
  });
}

/// The system's store as a map.
class _Store implements SecretStore {
  _Store(this.values);

  final Map<String, String> values;

  @override
  Future<String?> read(String name) async => values[name];

  @override
  Future<void> write(String name, String value) async => values[name] = value;

  @override
  Future<void> remove(String name) async => values.remove(name);

  @override
  Future<void> close() async {}
}

class _StoreThatCannotRemove extends _Store {
  _StoreThatCannotRemove() : super({'token github.com': 'synthetic'});

  @override
  Future<void> remove(String name) async => throw UnsupportedError('no removal here');
}
