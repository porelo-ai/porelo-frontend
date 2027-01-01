import 'package:porelo_block/porelo_block.dart' show protectionSentences, taskProtectionSentences;
import 'package:porelo_frontend/client.dart' show ContractCapabilities;

/// The sentences of the protections [said] does not name, in the contract's order; none where the machine never said,
/// since nothing is known of it then.
List<String> missingProtections(ContractCapabilities? said) => [
  if (said != null)
    for (final MapEntry(key: word, value: sentence) in protectionSentences.entries)
      if (!said.protections.contains(word)) sentence,
];

/// The words [said] names that this window has no sentence for, as the machine gave them.
List<String> unknownProtections(ContractCapabilities? said) => [
  ...?said?.protections.where((word) => !taskProtectionSentences.containsKey(word)),
];

/// What a person reads first where a protection is missing on [machine].
String protectionMissingOn(String machine) => 'Protection missing on $machine';
