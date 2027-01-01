import 'package:porelo_block/porelo_block.dart'
    show protectionSentences, taskProtectionSentences, weakerProtectionWords;
import 'package:porelo_frontend/client.dart' show ContractCapabilities, RecordedProtection, Task;

/// What a machine recorded of the protection of one task, or of the task a push or a message came from.
class OwnProtection {
  /// Constructor taking the machine's own answers, null where it gave none.
  const OwnProtection({required this.weaker, required this.runtime, required this.lacks}) : _said = null;

  /// What is said of a task its machine does not list: nothing is known of it, which never reads as protected.
  const OwnProtection.unknown() : weaker = null, runtime = null, lacks = null, _said = null;

  /// What is said of [task], null where the machine does not list it.
  factory OwnProtection.ofListed(Task? task) => task == null ? const OwnProtection.unknown() : OwnProtection.of(task);

  /// What is said of [task].
  OwnProtection.of(Task task) : weaker = task.weaker, runtime = task.runtime, lacks = task.lacks, _said = null;

  /// What a push or a message says of the task it came from.
  OwnProtection.recorded(RecordedProtection said)
    : weaker = said.weaker,
      runtime = said.runtime,
      lacks = said.lacks,
      _said = null;

  /// What is known of the task a pull request came from, where its commit says that it ran without a gate.
  const OwnProtection.withoutGate() : weaker = true, runtime = null, lacks = null, _said = withoutGateWords;

  /// What [trailers], the lines of a pull request's commit, say of the task it came from; null where none says that it
  /// ran without a gate, of which nothing is claimed.
  static OwnProtection? ofTrailers(List<String>? trailers) =>
      (trailers ?? const <String>[]).any(_saysNoGate) ? const OwnProtection.withoutGate() : null;

  // git reads a trailer's key without regard to case, so this does too.
  static bool _saysNoGate(String line) {
    final colon = line.indexOf(':');
    return colon > 0 &&
        line.substring(0, colon).trim().toLowerCase() == 'porelo-gate' &&
        line.substring(colon + 1).trim().toLowerCase() == 'none';
  }

  final String? _said;

  /// Whether it counts as weaker; null reads as true.
  final bool? weaker;

  /// The runtime it runs or ran under.
  final String? runtime;

  /// The protections it lacks.
  final List<String>? lacks;

  /// What a person reads of it; null where it is not weaker.
  String? get words => _said ?? weakerProtectionWords(weaker: weaker, runtime: runtime, lacks: lacks);

  /// What a desktop notification adds: the first protection it lacks; null where it is not weaker.
  String? get firstWords => switch (lacks) {
    _ when words == null => null,
    [final word, ...] when runtime != null => 'It lacks: ${_sentenceOf(word)}',
    _ => words,
  };

  /// The sentences [words] holds, so that none is said twice.
  Set<String> get sentences => {
    if (weaker != false && runtime != null)
      for (final word in lacks ?? const <String>[]) ?taskProtectionSentences[word],
  };
}

// As the shared words say it, so that a word without a sentence of its own is bounded the same way.
String _sentenceOf(String word) {
  final words = weakerProtectionWords(weaker: true, runtime: 'standard', lacks: [word])!;
  return words.substring(words.indexOf(': ') + 2);
}

/// What a person reads of a pull request whose commit names no gate.
const withoutGateWords = 'It comes from a task without a gate.';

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
