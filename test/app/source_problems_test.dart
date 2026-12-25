import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/source_problems.dart';

List<SourceProblem> _of(Map<String, SourceCheck> found) {
  final sources = <ChosenSource>[for (final name in found.keys) ChosenSource('https://github.com/fuinorg/$name.git')];
  return sourceProblems(sources, (at) => found[sources[at].takes]);
}

SourceCheck _check(String outcome, {String detail = 'said', bool? pushChecked}) =>
    SourceCheck(directory: '', outcome: SourceOutcome(outcome), detail: detail, pushChecked: pushChecked);

CredentialRecord _key({
  String kind = 'ssh-key',
  String address = 'ssh://github.com/',
  String path = 'fuinorg',
  CredentialHolder holder = CredentialHolder.person,
  CredentialException? exception,
}) => CredentialRecord(
  id: 'a-key',
  kind: kind,
  holder: holder,
  exception: exception,
  instance: CredentialInstance(adapter: 'github', address: address, path: path),
);

void main() {
  // Harm: one of several causes is taken for the other's, and the person puts the wrong thing right.
  test('one kind of problem is told once for all it holds for, two kinds and two causes each on their own', () {
    final said = _of({
      'utils4j': _check('PUSH_REFUSED'),
      'units4j': _check('READY', pushChecked: true),
      'objects4j': _check('PUSH_REFUSED', detail: 'in other words'),
      'shop': _check('BRANCH_TAKEN'),
      'late': _check('UNREADABLE', detail: 'its address did not answer in time'),
      'later': _check('UNREADABLE', detail: 'its address did not answer in time'),
      'gone': _check('UNREADABLE', detail: 'there is no such repository'),
    });
    expect(said.map((each) => each.of.map((source) => source.takes)), [
      ['utils4j', 'objects4j'],
      ['shop'],
      ['late', 'later'],
      ['gone'],
    ]);
    expect(said.first.words, startsWith('utils4j and objects4j can be read, but take no push over HTTPS'));
    expect(said[2].words, 'late and later could not be read. its address did not answer in time');
  });

  // Harm: a kind this window does not know passes as nothing found, or a credential is shown.
  test('a kind added later is told, and a credential in the machine’s words never', () {
    final said = _of({'api': _check('A_LATER_WORD', detail: 'asked https://me:secret@forge.example.org/api.git')});
    expect(said.single.words, startsWith('api cannot take part.'));
    expect(said.single.words, isNot(contains('secret')));
  });

  // Harm: a way is offered that cannot work, or the one that works is kept from the person.
  test('only an SSH key of the person that git may read and push with there is offered', () {
    for (final ssh in const ['git@github.com:fuinorg/utils4j.git', 'ssh://git@GitHub.com/fuinorg/utils4j.git']) {
      expect(servesOverSsh(_key(), ssh), isTrue, reason: ssh);
      expect(servesOverSsh(_key(path: ''), ssh), isTrue, reason: ssh);
      expect(servesOverSsh(_key(path: 'fuinorg/utils4j'), ssh), isTrue, reason: 'a key for this repository alone');
      expect(servesOverSsh(_key(path: 'fuinorg/utils'), ssh), isFalse, reason: 'another repository');
      expect(servesOverSsh(_key(address: 'ssh://github.com:2222/'), ssh), isFalse, reason: 'another port');
      expect(servesOverSsh(_key(path: 'fuin'), ssh), isFalse, reason: 'another owner whose name begins alike');
      expect(servesOverSsh(_key(address: 'ssh://gitlab.com/'), ssh), isFalse);
      expect(servesOverSsh(_key(kind: 'token'), ssh), isFalse);
      expect(
        servesOverSsh(
          _key(
            holder: const CredentialHolder(kind: 'TASK', identity: 'x'),
          ),
          ssh,
        ),
        isFalse,
      );
      for (final (exception, serves) in const [
        (CredentialException(service: 'git'), true),
        (CredentialException(service: 'review'), false),
        (CredentialException(service: 'git', functions: ['fetch']), false),
      ]) {
        expect(servesOverSsh(_key(exception: exception), ssh), serves, reason: exception.words);
      }
    }
  });
}
