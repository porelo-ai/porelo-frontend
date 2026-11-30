import '../wire/varlink_exception.dart';

/// Why words for the agent of the task shown as [shown] were not written, as the machine's [refusal] says it.
String tellRefusalWords(String shown, VarlinkException refusal) => switch (refusal.simpleName) {
  'NoSuchTask' => '$shown is not on this machine any more, so nothing was written.',
  // A trial container, started to build or test a push, has a shell and no agent to read an inbox.
  'NoAgent' => '$shown was started without an agent, so nothing reads its inbox: nothing was written.',
  _ => 'The machine refused to write it: ${refusal.simpleName}.',
};
