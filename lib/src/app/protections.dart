import 'package:porelo_frontend/client.dart' show ContractCapabilities;

/// What it means for a task that its machine lacks a protection, one plain sentence for each word a machine's sign goes
/// over.
///
/// Each says no more than its contract does: what is not kept, never that something has happened.
const protectionSentences = <String, String>{
  'keeps_work_over_stop': 'The files a task wrote may be lost when its container stops.',
  'no_new_privileges': 'A program in a task may gain privileges it did not start with.',
  'capabilities_dropped': "A task's container may hold system capabilities beyond the few Porelo allows.",
  'private_network': 'A task has no network of its own, where its firewall is loaded.',
  'reaping_init': 'Processes left behind inside a task are not cleared away.',
  'memory_limit': 'A task has no memory limit.',
  'processor_limit': 'A task has no processor limit.',
  'process_limit': 'A task has no limit on its number of processes.',
  'egress_enforced': "The programs or hooks that block a task's network are missing.",
  'credentials_outside': "A real credential may be inside a task's container.",
  'gate': "A task's work cannot be held at the git gate for a person.",
};

/// What a task's own details say of a protection it lacks: each sentence of a machine's, and the one of the security
/// label, which a machine's sign leaves out, since tasks start without it too and a machine from before never names it.
const taskProtectionSentences = <String, String>{
  ...protectionSentences,
  'security_label': "The machine's SELinux or AppArmor does not confine this task.",
};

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
