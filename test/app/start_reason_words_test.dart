import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/outcome_words.dart';

/// The cause a start that ended without its task names, in the outcome the person reads.
void main() {
  StartProgress failed(String? reason, {int exit = 64, List<String> output = const []}) =>
      StartProgress(exitCode: exit, reason: reason, output: output);

  // Harm: a person told only an exit code cannot tell a held name from a locked vault.
  test('a failed start says its cause, beside the exit code', () {
    final words = startWords('porelo-demo', failed('name_taken'));
    expect(words, startsWith('Starting porelo-demo failed: Another task already holds the container'));
    expect(words, contains('(exit code 64)'));
  });

  test('a failed start without a cause reads as it did', () {
    expect(startWords('porelo-demo', failed(null, exit: 70)), 'Starting porelo-demo failed with exit code 70.');
  });

  // Harm: a start refused because the task's network rules are not the ones prepared reads as a bare word, and the
  // person cannot tell that its egress, not its project, stopped it.
  test('a start refused for differing egress rules says that its network rules differ', () {
    final words = startWords('porelo-demo', failed('egress_rules_differ', exit: 70));
    expect(
      words,
      contains(
        "The network rules loaded for the task differ from the ones the start prepared, or could not be checked.",
      ),
    );
    expect(words, contains('(exit code 70)'));
  });

  // Harm: a word a later Porelo adds is dropped, or read as another word's sentence.
  test('a word the window does not know is shown by itself', () {
    final words = startWords('porelo-demo', failed('later_word'));
    expect(words, contains('The machine named the cause "later_word".'));
  });

  test('a word holding a line break is written out on one line', () {
    final words = startWords('porelo-demo', failed('two\nlines'));
    expect(words, contains(r'"two\nlines"'));
    expect(words, isNot(contains('two\nlines')));
  });

  // Harm: a start that went through reads as failed because a reply carried a word.
  test('a start that went through says no cause', () {
    final words = startWords('porelo-demo', failed('vault_locked', exit: 0));
    expect(words, 'porelo-demo was started.');
  });

  test("the organization's refusal reads the same whatever its exit code", () {
    for (final code in const [64, 65, 66, 69, 70, 78]) {
      final words = startWords('porelo-demo', failed('organization_refused', exit: code, output: ['acme: no']));
      expect(words, contains("The organization's project refused the start."));
      expect(words, contains('(exit code $code)'));
      expect(words, contains('It said: acme: no'));
    }
  });

  // Harm: a word added to the contract and not yet mapped is missed without a sign.
  test('every word of the contract has a sentence, and the default is for what is not in it', () {
    final words = File('test/fixtures/start_reason_words.txt')
        .readAsLinesSync()
        .where((line) => line.trim().isNotEmpty)
        .map((line) => line.split(' ').first)
        .toList();
    expect(words, hasLength(greaterThan(40)));
    for (final word in words) {
      expect(startReasonSentences, contains(word), reason: '$word has no sentence');
      expect(startReasonWords(word), startReasonSentences[word]);
    }
    expect(startReasonSentences.keys.toSet().difference(words.toSet()), isEmpty, reason: 'a sentence names no word');
  });

  test('a failed start of the stream path says the cause too', () {
    expect(
      const OperationFailed(69, reason: 'vault_locked').toString(),
      startsWith('The vault is shut and the start needs it open. (exit code 69)'),
    );
    expect(const OperationFailed(69).toString(), startsWith('Nothing ran, and nothing was created.'));
    expect(const OperationFailed(64, reason: 'x', notCertified: true).toString(), startsWith('It was not certified'));
  });
}
