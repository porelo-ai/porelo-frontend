import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart' show protectionSentences, taskProtectionSentences;
import 'package:porelo_contracts_daemon/task_control.dart' show Protection;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/protections.dart';

/// Every protection the contract names.
const _ofTheContract = Protection.values;

/// Those a machine's sign goes over: all but the security label, without which tasks start too.
final _ofTheSign = _ofTheContract.where((word) => word != 'security_label');

ContractCapabilities _keeping(Iterable<String> words) =>
    ContractCapabilities(functions: const {'TaskControl'}, protections: {...words});

/// The words a person reads for what a machine does not protect a task with.
void main() {
  // Harm: the contract names a protection this window has no sentence for, so a machine without it looks protected.
  test('every protection of the contract has a sentence of its own, and no other word has one', () {
    expect(taskProtectionSentences.keys, unorderedEquals(_ofTheContract));
    expect(taskProtectionSentences.values.toSet(), hasLength(_ofTheContract.length));
  });

  // Harm: only the first of two missing protections is named, and the second is never learned of.
  test('each missing protection is named, and none where all are kept', () {
    expect(missingProtections(_keeping(_ofTheContract)), isEmpty);
    expect(missingProtections(_keeping(_ofTheContract.where((word) => word != 'gate' && word != 'memory_limit'))), [
      protectionSentences['memory_limit'],
      protectionSentences['gate'],
    ]);
    expect(missingProtections(_keeping(const [])), hasLength(_ofTheSign.length));
  });

  // Harm: every machine without a label, and every one from before the word, is shown as missing a protection.
  test("the security label changes nothing about a machine's sign, named or not", () {
    for (final said in [
      _keeping(_ofTheSign),
      _keeping([..._ofTheSign, 'security_label']),
    ]) {
      expect(missingProtections(said), isEmpty);
      expect(unknownProtections(said), isEmpty);
    }
  });

  // Harm: a machine nobody asked yet is said to lack every protection.
  test('of a machine that never said, nothing is claimed', () {
    expect(missingProtections(null), isEmpty);
    expect(unknownProtections(null), isEmpty);
  });

  // Harm: a word nobody here knows stands in for a protection that is missing.
  test('a word without a sentence is unknown and makes up for nothing', () {
    final said = _keeping([..._ofTheContract.where((word) => word != 'gate'), 'moat']);
    expect(unknownProtections(said), ['moat']);
    expect(missingProtections(said), [protectionSentences['gate']]);
  });
}
