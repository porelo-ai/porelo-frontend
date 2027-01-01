import '../shown_text.dart';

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

/// What a person reads of a task that runs or ran with less protection than Porelo's own, from what its machine said of
/// it; null where [weaker] is false, the one answer that says it does not. Absent, [weaker] reads as true.
///
/// [runtime] and [lacks] are the machine's own words, null where it said none. What it left out is said as not known,
/// never as kept, and an empty [lacks] of a weaker task counts as left out. A word without words of its own here stands
/// there as the machine gave it, on one line and bounded.
String? weakerProtectionWords({required bool? weaker, required String? runtime, required List<String>? lacks}) {
  if (weaker == false) return null;
  if (runtime == null) return 'Its runtime is not known, so no protection is certain.';
  final under = runtime == 'gvisor' ? 'gVisor' : _word(runtime, 'a runtime the machine did not name');
  final missing = lacks == null || lacks.isEmpty
      ? 'it did not say what is missing, so no protection is certain.'
      : lacks
            .map((word) => taskProtectionSentences[word] ?? '${_word(word, 'a protection the machine did not name')}.')
            .join(' ');
  return 'Weaker protection under $under: $missing';
}

/// [word] as the machine gave it, on one line, or [unnamed] where it holds nothing.
String _word(String word, String unnamed) => word.trim().isEmpty ? unnamed : lineShownWithin(word, 64);
