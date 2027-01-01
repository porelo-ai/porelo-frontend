import 'package:porelo_frontend/client.dart';

import 'shown_text.dart';

/// What a `Stop` did, in words.
///
/// Every action reports its outcome and nothing silently appears to succeed — so every value the
/// contract can send has a sentence here, and one it cannot is rendered rather than swallowed.
/// `Outcome` gains entries without that being a breaking change.
String stopWords(String task, Stopped result) {
  final surviving = switch (result.surviving) {
    null => ' Surviving helpers: not reported.',
    0 => '',
    1 => ' One helper outlived the stop and has to be killed on the machine by hand.',
    final count => ' $count helpers outlived the stop and have to be killed on the machine by hand.',
  };
  final names = result.survivors.isEmpty ? '' : ' Still running: ${result.survivors.join(', ')}.';
  final said = _detail(result.detail);
  return switch (result.outcome) {
    Outcome.stopped =>
      '$task was stopped. It is kept, workspace and all, and can be started again.$surviving$names$said',
    Outcome.notATask => '$task is not a task Porelo created. Nothing was touched.$said',
    Outcome.nothingToStop => 'There was nothing of $task to stop.$said',
    _ => '$task: ${result.outcome.label}.$surviving$names$said',
  };
}

/// What a `Remove` did, or why it did not, in words named by the consequence.
String removeWords(String task, Removed result) {
  final rescued = result.rescuedRef.isEmpty ? '' : ' What it held was pushed to ${result.rescuedRef}.';
  // Nothing else records what the container held beyond its image, so a removal that does not say
  // is the last chance to know that anything went. A count of paths, not a size.
  final discarded = switch (result.discarded) {
    null when result.removed => ' How many files only the task held could not be counted.',
    null => '',
    0 => '',
    1 => ' One path only it held went with it.',
    final count => ' $count paths only it held went with it.',
  };
  final said = _detail(result.detail);
  return switch (result.outcome) {
    Outcome.removed => '$task was removed.$rescued$discarded$said',
    Outcome.holdsWork => '$task holds work that never reached the gate, so nothing was touched.$said',
    Outcome.nothingKnows => 'Nothing could say whether $task holds work, so it was left as it was.$said',
    Outcome.stillRunning => '$task is still running, so nothing was removed.$said',
    Outcome.notATask => '$task is not a task Porelo created. Nothing was touched.$said',
    Outcome.rescueNeedsItRunning => '$task is already down, so what it holds cannot be read out of it.$said',
    Outcome.rescueFailed => 'Rescuing $task failed, so nothing was removed.$said',
    _ => '$task: ${result.outcome.label}.$rescued$discarded$said',
  };
}

/// What each word the machine gives as the cause of a start that ended without a task says, for a person: the contract's
/// own explanation of it. A word not here is shown by itself ([startReasonWords]).
const startReasonSentences = <String, String>{
  'wrong_use': 'The options, names or values given cannot go together or are not allowed.',
  'not_set_up': 'This machine is not set up for tasks yet.',
  'project_refused': 'The project file cannot be read, or the project refuses the start.',
  'central_behind': "A task given work needs central's newest main, and this copy is behind.",
  'settings_refused': "The repository's own settings or its image cannot be used.",
  'agent_refused': 'The agent or provider asked for cannot run this start.',
  'machine_unsupported':
      'Podman, OpenSSH or the commit hooks are below what a task needs, or the runtime its project asks for cannot '
      'run here.',
  'tool_settings_refused': 'The tool repositories cannot be matched to a credential or set up.',
  'name_taken': "Another task already holds the container's name.",
  'caller_key_used': 'A task of the project has or had the key this start was given, so no second one was made.',
  'no_certified_key': 'The project has no key certified ahead for this purpose, so no task was made.',
  'not_released': 'The keys certified ahead for this purpose are released for other repositories, so no task was made.',
  'leftover_not_deleted': 'What an earlier start left under the name could not be deleted.',
  'vault_locked': 'The vault is shut and the start needs it open.',
  'vault_needed': "The vault is shut and the task's messages or shell are not allowed without it.",
  'sign_in_needed': "The agent's provider needs a sign-in first.",
  'task_running': "The task is running, or its agent's run still goes.",
  'task_kept_as_made': 'The task was made another way than this start asks, and stays so.',
  'task_of_another_project': 'The task belongs to another project than the one named.',
  'parts_broken': "What the task may do, as it recorded it, breaks a rule of Porelo's own.",
  'rights_changed': "This start's parts or place are not the ones the task recorded.",
  'last_run_not_kept': "What the task's last run left could not be kept.",
  'last_run_just_ended': "The task's last run ended just now and how cannot be read yet.",
  'run_place_not_reached': "The task's workspace could not be moved to where its run begins.",
  'starts_held': 'Unattended starts are held on this machine since it restarted, so nothing was made.',
  'task_predates_restart': 'The machine restarted since the task ran, and it cannot come back.',
  'helpers_not_up': "The task's helpers did not all come up.",
  'online_refused': 'The task cannot be online, so nothing was made.',
  'credential_refused': 'A credential the task needs is missing, cannot be lent, or goes nowhere.',
  'host_never_met': 'This machine has never met the host the repository is at.',
  'upstream_unreadable': "The repository's upstream cannot be read, and no mirror stands in.",
  'agent_missing': 'No agent is installed to attach to or to run the prompt.',
  'agent_unavailable': "The task's agent cannot be chosen, asked or built.",
  'sources_refused': "A repository chosen for the task's checkout cannot take part.",
  'checkout_refused': 'The new checkout cannot be made at the place named for it.',
  'branch_taken': "Another task of this machine works on the task's branch.",
  'earlier_work': "Earlier work under the task's name waits at its gate.",
  'landed_moved':
      'The landed work the task was to start from is another commit than the one named, so nothing was made.',
  'pull_request_ended': 'The pull request the task was to go on in is merged or closed, so nothing was made.',
  'pull_request_moved': 'The branch of the pull request the task was to go on in is not at the commit its forge named, so nothing was made.',
  'secrets_found': 'What the task would be given holds a secret.',
  'gate_not_open': 'The task needs its gate, and the gate did not open.',
  'conversations_unreachable': "The task cannot take part in its project's conversations.",
  'nothing_to_read': 'No repository the task was to read could be read.',
  'gvisor_being_taken_out': 'gVisor, which the project asks for, is being taken out of this machine.',
  'conversation_being_taken_out': "A part of Porelo the task's conversation needs is being taken out of this machine, so the task was not put into it.",
  'host_refused': 'The Porelo host refused the task.',
  'host_unreachable': "The Porelo host's helper could not be run.",
  'certification_refused': 'The task would run without a certificate or a key to sign with, and that is not allowed.',
  'certificates_refused': 'The certificates the task is handed cannot be read or placed.',
  'broker_down': 'The credential broker the task asked for did not come up.',
  'mcp_missing': "The task's MCP endpoint needs something this machine does not have or reach.",
  'mcp_failed': "The task's MCP endpoint did not come up.",
  'profile_not_kept': 'The session end chosen for the task cannot be recorded.',
  'command_failed': 'A command the start ran failed.',
  'setup_failed': 'A file or helper the task needs could not be set up.',
  'start_failed': 'The start failed for a reason no other word names.',
  'start_stopped': 'The start was stopped before its task was up.',
  'no_prompt': 'The task was started without a prompt, so its agent has nothing to run.',
  'binary_refused': "The agent's binary in the task cannot be trusted or checked.",
  'run_not_begun': 'The run could not begin.',
  'effort_gone': 'The task was started with an effort its agent no longer takes.',
  'container_gone': "The task's container is gone, so there is nothing to bring back.",
  'network_block_open':
      'A check from inside the task reached what its network block must keep out, so its agent was not started.',
  'network_block_unreadable':
      'A check from inside the task could not show that its network block holds, so its agent was not started.',
  'record_unreadable': "The task's record or the runtime's listing of it could not be read.",
  'given_withheld': 'The message filter withheld a file the task was to be given.',
  'given_unscreened': 'A file the task was to be given could not be screened: the message filter could not judge it or could not be reached.',
  'filter_being_taken_out': 'The message filter is being taken out of this machine, so nothing was made.',
  'forge_being_taken_out': "This machine's forge is being taken out, so nothing was made.",
  'organization_refused': "The organization's project refused the start.",
  'task_not_chosen': 'The checkout already has tasks of the project, and none was chosen to go into.',
  'host_answer_unreadable':
      'The machine the task was to start on gave an answer that cannot be read as a start or a refusal.',
  'host_not_certified': 'The machine the task was to start on asked for a certificate this computer does not give.',
  'host_key_mismatch':
      "The machine the task was to start on showed another SSH host key than the one the organization's card names.",
  'egress_rules_differ':
      'The network rules loaded for the task differ from the ones the start prepared, or could not be checked.',
  'memory_short': 'Too little of your memory on this machine is free for one more task. Stop a task, then start again.',
};

/// The cause a start's final reply named, as one sentence; null where it named none. A word this window does not know
/// is shown by itself on one line, never dropped and never read as another word's sentence.
///
/// [ofAReview] says that a review was to start, which gives neither parts nor a place of its own; [inANamedChat] that
/// the person named the task's chat, so they can change it.
String? startReasonWords(String? reason, {bool ofAReview = false, bool inANamedChat = false}) {
  if (reason == null || reason.isEmpty) return null;
  if (ofAReview && reason == 'rights_changed') {
    return 'No review was started: the task that reviews it was removed, replaced or changed in between.';
  }
  if (inANamedChat && reason == 'conversations_unreachable') {
    return 'The task cannot take part in the chat you named. Use Try again to change or empty the name.';
  }
  return startReasonSentences[reason] ?? 'The machine named the cause "${oneLineShown(reason, most: 60)}".';
}

/// What a `Start` did to a listed task, or the refusal it answered with.
///
/// [afterARestart] is what the task said before it was started: a `RESUME` with a reason is one a
/// restart of its machine took down, and bringing it back restores its records, its egress and
/// its tokens. Read from that structured answer, never from the lines the start printed.
String startWords(String task, StartProgress result, {bool afterARestart = false}) {
  final drift = result.imageDrift.isEmpty ? '' : ' The image it was built from has changed since: ${result.imageDrift}';
  final problems = result.problems.isEmpty ? '' : ' ${result.problems.join('; ')}.';
  final started = result.helpersStarted;
  final recorded = result.helpersRecorded;
  final action = result.action;
  final restored =
      '$task is back after the machine restarted: its records, its egress and its '
      'tokens were restored';
  return switch (action) {
    // A start that worked answers with no action at all, measured on Porelo 199.1: what the task
    // said before it was started is what tells a restart's return from any other.
    null when afterARestart && (result.exitCode ?? 0) == 0 => '$restored.$drift',
    null =>
      (result.exitCode ?? 0) == 0
          ? '$task was started.${_fromTheMirror(result.output)}'
          : switch (startReasonWords(result.reason)) {
              null => 'Starting $task failed with exit code ${result.exitCode}.${_reasonIn(result.output)}',
              final cause => 'Starting $task failed: $cause (exit code ${result.exitCode}).${_reasonIn(result.output)}',
            },
    // Fewer started than recorded is a partial start, and saying "running again" would be a lie.
    StartAction.resume when started != null && recorded != null && started < recorded =>
      '$task is running again, but only $started of $recorded helpers came back.'
          '$problems$drift',
    StartAction.resume when afterARestart => '$restored${started == null ? '' : ', with $started helpers'}.$drift',
    StartAction.resume => '$task is running again${started == null ? '' : ' with $started helpers'}.$drift',
    StartAction.rerun => 'The agent of $task is running again.$drift',
    StartAction.create => '$task was created and started.',
    StartAction.running => '$task is already running. Nothing was started.',
    StartAction.needsVault => '$task was not started: the vault is locked. Unlock it, then start it again.',
    StartAction.supersededName => '$task is from before one container per task, so it cannot be started. Remove it.',
    StartAction.notReady => '$task was not started: its project is not ready.',
    StartAction.predatesRestart =>
      '$task was started before this machine restarted, so it cannot be started again. '
          'Copy its workspace out, then remove it.',
    _ => '$task: ${action.label}.',
  };
}

/// Which branch work started from and why, as the machine settled it.
///
/// [sent] is the branch this window told the machine, a checkout's here: the machine says that one was named, and
/// for the person it is the checkout's. A word a later Porelo adds says only the branch.
String startedFromWords(String branch, String? source, {String? sent}) => switch (source) {
  'CHECKOUT' => 'The work starts from $branch, the branch your checkout is on.',
  'FROM' when branch == sent => 'The work starts from $branch, the branch your checkout on this computer is on.',
  'FROM' => 'The work starts from $branch, the branch named for it.',
  'PROJECT' => 'The work starts from $branch, the base branch the project\u2019s file names.',
  'DEFAULT' => 'The work starts from $branch, the repository\u2019s default branch.',
  _ => 'The work starts from $branch.',
};

/// Which branch resumed work is on: the one it started from, as the machine recorded it, whatever named it then.
String resumedFromWords(String branch) => 'The work goes on from $branch, the branch it started from.';

/// What a failed launch said last, as one sentence: its last unindented line and the indented lines
/// that continue it. What came before is the plan it printed on the way, not why it stopped.
String _reasonIn(List<String> printed) {
  final start = printed.lastIndexWhere((line) => line.trim().isNotEmpty && !line.startsWith(' '));
  if (start < 0) return '';
  final said = printed.sublist(start).map((line) => line.trim()).where((line) => line.isNotEmpty);
  return ' It said: ${said.join(' ')}';
}

/// The warning a start printed when it went on from the mirror because the upstream could not be
/// read, as a sentence after the rest, or nothing. The final reply has no field for it, and without
/// it a start that cannot send approved work back reads as one that went well.
String _fromTheMirror(List<String> printed) {
  final warning = printed
      .map((line) => line.trim())
      .where((line) => line.startsWith('porelo:') && line.contains('starts from what the mirror holds'))
      .firstOrNull;
  return warning == null ? '' : ' ${warning.substring('porelo:'.length).trim()}';
}

/// A byte count as a person reads it.
String size(int bytes) {
  const units = <String>['bytes', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return unit == 0 ? '$bytes bytes' : '${value.toStringAsFixed(value < 10 ? 1 : 0)} ${units[unit]}';
}

/// What the machine added in its own words, as a sentence after the rest, or nothing.
String _detail(String detail) {
  final said = detail.trim();
  if (said.isEmpty) return '';
  return ' ${said.endsWith('.') ? said : '$said.'}';
}
