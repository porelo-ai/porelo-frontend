import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/outcome_words.dart';

/// The words the pinned contract names in its text of `StartAnswer.reason`, each written there as `"word" (exit code`.
Set<String> _contractWords() {
  final config = File('.dart_tool/package_config.json').absolute;
  final packages = (jsonDecode(config.readAsStringSync()) as Map<String, Object?>)['packages']! as List<Object?>;
  final contract = packages.cast<Map<String, Object?>>().singleWhere((it) => it['name'] == 'porelo_contracts_daemon');
  final root = config.uri.resolve('${contract['rootUri']}/');
  final source = File.fromUri(root.resolve('lib/task_control.dart')).readAsStringSync();
  final answer = source.substring(source.indexOf('final class StartAnswer {'));
  final before = answer.substring(0, answer.indexOf('  final String? reason;')).trimRight().split('\n');
  final text = before.reversed
      .takeWhile((line) => line.startsWith('  ///'))
      .toList()
      .reversed
      .map((line) => line.substring(5).trim())
      .join(' ');
  return {for (final found in RegExp(r'"([a-z_]+)" \(\d').allMatches(text)) found.group(1)!};
}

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
  test('every word of the contract has a sentence, and no sentence is for a word it lacks', () {
    final words = _contractWords();
    // A changed form of that text would leave few words or none, and the comparison would pass by examining nothing.
    expect(words.length, greaterThanOrEqualTo(70), reason: 'the contract no longer names its words as read here');
    expect(words.difference(startReasonSentences.keys.toSet()), isEmpty, reason: 'words without a sentence');
    expect(startReasonSentences.keys.toSet().difference(words), isEmpty, reason: 'sentences for no word');
    for (final word in words) {
      expect(startReasonWords(word), startReasonSentences[word]);
    }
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
