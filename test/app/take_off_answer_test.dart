import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/setup.dart' show LosingKind;
import 'package:porelo_frontend/src/app/take_off_answer.dart';
import 'package:porelo_frontend/src/app/take_off_words.dart';

import '../support/take_off_answers.dart';

TakeOffWords _words(String line) => TakeOffWords(TakeOffShown.read(utf8.encode('$line\n')).answer);

void main() {
  // Harm: a person takes Porelo off without a word of the commits that stand nowhere else.
  test("the contract's example is said in words, with its project and task", () {
    final words = _words(contractsAnswer);
    expect(words.blocks, ['shop: 3 commits of the task fix-7 wait for a release', 'The task fix-7 is running']);
    expect(words.todo, 'Release, reject or fetch the commits that wait and end the task first.');
    expect(words.lost, [
      'The account agents, which Porelo made, with all its files',
      'The vaults with the tokens in them, of: anna',
    ]);
    expect(words.goes, [
      'Porelo and its agents',
      'Porelo’s package source',
      'The setting that keeps the work of agents running without a login',
    ]);
    expect(words.stays, isEmpty, reason: 'what stood before is one line of the dialog');
    expect(words.undo, 'Undo the firewall and the SSH settings too');
  });

  // Harm: the machine is asked with another digest than its own, and refuses every time, or takes off what nobody saw.
  test('the digest is of the bytes as they came, without the line feed alone', () {
    final line = utf8.encode(contractsAnswer.replaceFirst('"v":1,', '"v": 1 ,'));
    expect(TakeOffShown.read([...line, 0x0a]).digest, '${sha256.convert(line)}');
    expect(TakeOffShown.read(line).digest, '${sha256.convert(line)}');
    final carriage = [...line, 0x0d];
    expect(TakeOffShown.read([...carriage, 0x0a]).digest, '${sha256.convert(carriage)}');
  });

  // Harm: a machine that cannot count its commits cannot be taken care of at all, or names a number nobody knows.
  test('commits whose number is not known are said without one, and block all the same', () {
    final words = _words(
      takeOffAnswer(
        blocks:
            '{"kind":"commits","account":"anna","project":"shop","task":"fix-7"},'
            '{"kind":"unpushed","account":"anna","project":"shop"}',
      ),
    );
    expect(words.blocks, ['shop: commits of the task fix-7 wait for a release', 'shop: commits not pushed yet']);
    expect(words.todo, 'Push the commits and release, reject or fetch the commits that wait first.');
  });

  // Harm: something is lost for good, and the dialog has no line for it.
  test('everything the machine says is lost has a line of its own', () {
    for (final kind in [...LosingKind.values.where((kind) => kind != LosingKind.account), 'hologram']) {
      final lost = _words(takeOffAnswer(lost: '{"kind":"$kind","account":"anna"}')).lost;
      expect(lost, hasLength(1), reason: kind);
      expect(lost.single.trim(), isNotEmpty, reason: kind);
    }
    expect(_words(takeOffAnswer(lost: '{"kind":"account","name":"anna"}')).lost, hasLength(1));
  });

  // Harm: the copies of the projects go and nobody is told; or they are named twice beside "with all its files".
  test('the copies of the projects have a line unless the whole account goes with all its files', () {
    String copies(String account) => '{"kind":"projects","account":"$account"}';
    const made = '{"kind":"account","name":"rowan"}';
    expect(_words(takeOffAnswer(lost: copies('anna'))).lost, ['Porelo’s copies of the projects']);
    expect(_words(takeOffAnswer(lost: '$made,${copies('rowan')}')).lost, [
      'The account rowan, which Porelo made, with all its files',
    ]);
    expect(_words(takeOffAnswer(lost: '$made,${copies('rowan')},${copies('anna')}')).lost, [
      'The account rowan, which Porelo made, with all its files',
      'Porelo’s copies of the projects, of: anna',
    ]);
  });

  // Harm: a newer machine names a loss this window does not know, and the person never reads of it.
  test('an unknown kind is said by its name in every list, and blocks where it stands there', () {
    const later = '{"kind":"hologram","name":"deck"}';
    final words = _words(
      takeOffAnswer(blocks: later, lost: later, goes: later, stays: '{"kind":"hologram","name":"deck","why":"moon"}'),
    );
    expect(words.blocks, ['hologram: name deck']);
    expect(words.todo, 'Settle what is named above first.');
    expect(words.lost, ['hologram: name deck']);
    expect(words.goes, ['hologram: name deck']);
    expect(words.stays, ['hologram: name deck, since the machine says "moon"']);
  });

  // Harm: nobody can reach the server afterwards, or the taking off ends the login it runs from.
  test('an account without a key and a login of an account that goes are said, each with what to do', () {
    final words = _words(takeOffAnswer(blocks: '{"kind":"login","name":"anna"},{"kind":"session","account":"agents"}'));
    expect(words.blocks, [
      'The account anna cannot log in with a key, so nobody could reach the machine afterwards',
      'This window is logged in there as agents, and that account goes',
    ]);
    expect(words.todo, 'Let the accounts that stay log in with a key and log in there as another account first.');
  });

  // Harm: with several people on a server, whose vault goes is not named.
  test('every account is named that loses something, and an account that stays', () {
    final words = _words(
      takeOffAnswer(
        lost:
            '{"kind":"account","name":"rowan"},{"kind":"account","name":"robin"},{"kind":"account","name":"ash"},'
            '{"kind":"vault","account":"rowan"},{"kind":"vault","account":"anna"}',
        stays:
            '{"kind":"account","name":"agents","why":"unrecorded"},'
            '{"kind":"containers","account":"anna","why":"unrecorded"}',
      ),
    );
    expect(words.lost, [
      'The accounts Porelo made, with all their files: rowan, robin and ash',
      'The vaults with the tokens in them, of: rowan and anna',
    ]);
    expect(words.stays, [
      'The account agents, since the machine has no record of who added it',
      'Podman’s folder in the account anna, since the machine has no record of who added it',
    ]);
  });

  // Harm: a name on the machine turns the line around and says another thing than is lost.
  test('no control or direction character reaches the screen', () {
    final turned = String.fromCharCode(0x202e);
    expect(_words(takeOffAnswer(lost: '{"kind":"account","name":"a${turned}b"}')).lost.single, isNot(contains(turned)));
  });

  for (final (why, printed) in <(String, String)>[
    ('nothing', ''),
    ('a line feed alone', '\n'),
    ('no JSON', 'sudo: a surprise\n'),
    ('two lines', 'Welcome\n$contractsAnswer\n'),
    ('another form', contractsAnswer.replaceFirst('"v":1', '"v":2')),
    ('no form', contractsAnswer.replaceFirst('"v":1,', '')),
    ('a list left out', contractsAnswer.replaceFirst(',"undo":["firewall","ssh"]', '')),
    ('no list of what blocks', contractsAnswer.replaceFirst(RegExp(r'"blocks":\[.*\],"lost"'), '"lost"')),
    ('a known kind without its project', contractsAnswer.replaceFirst('"project":"shop",', '')),
    ('a kind that is no word', contractsAnswer.replaceFirst('"kind":"vault"', '"kind":7')),
  ]) {
    // Harm: an answer that cannot be read passes for one that says nothing is in the way.
    test('no answer is made of $why', () {
      expect(
        () => TakeOffShown.read(utf8.encode(printed)),
        throwsA(isA<TakeOffUnreadable>().having((error) => error.words, 'words', isNotEmpty)),
      );
    });
  }
}
