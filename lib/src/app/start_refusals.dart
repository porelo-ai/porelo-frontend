import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'agent_sign_in.dart';
import 'fleet_backend.dart';
import 'shown_address.dart';
import 'shown_text.dart';

/// Start refused because the agent's model credential is missing on the machine; nothing was made. Carries what to
/// call the agent where the window knows it, so every path that says it names the agent alike.
class SignInNeeded implements Exception {
  /// Constructor taking the agent as the machine named it, the sign-in that runs there (`""` while one is being
  /// prepared, null where none runs), and what to call the agent.
  const SignInNeeded(this.agent, {this.running, this.label = ''});

  /// The agent, as the machine named it.
  final String agent;

  /// The container of this agent's sign-in that runs on the machine, `""` while it is prepared; null where none runs.
  final String? running;

  /// What to call the agent for a person, as the machine's `Agents` answer labels it; empty where it is not known.
  final String label;

  /// What to call the agent for a person.
  String get who => label.isNotEmpty ? label : (agent.isEmpty ? 'The agent' : agent);

  /// The same refusal, its agent called [label] where that says more than what it has.
  SignInNeeded labelled(String label) =>
      label.isEmpty || this.label.isNotEmpty ? this : SignInNeeded(agent, running: running, label: label);

  @override
  String toString() => startRefusalWords(this, machine: 'the machine');
}

/// One of `Start`'s named refusals as the exception that says it in words, or [error] as it came: the typed form is
/// what every start path receives from the machine, so each says it alike.
Object startRefusalSaid(Object error) => switch (error) {
  VarlinkException(simpleName: 'NoSuchDestination') => NoSuchDestination('${error.parameters['name'] ?? ''}'),
  VarlinkException(simpleName: 'EarlierWorkWaits') => EarlierWorkWaits(
    '${error.parameters['task'] ?? ''}',
    commit: '${error.parameters['commit'] ?? ''}',
    subject: '${error.parameters['subject'] ?? ''}',
  ),
  VarlinkException(simpleName: 'UpstreamUnreadable') => UpstreamUnreadable(
    '${error.parameters['cause'] ?? ''}',
    detail: '${error.parameters['detail'] ?? ''}',
    fix: '${error.parameters['fix'] ?? ''}',
  ),
  VarlinkException(simpleName: 'SourcesRefused' || 'CheckoutRefused') => sourceRefusal(error),
  VarlinkException(simpleName: 'SignInNeeded') => SignInNeeded(
    '${error.parameters['agent'] ?? ''}',
    running: switch (error.parameters['running']) {
      final String running => running,
      _ => null,
    },
  ),
  _ => error,
};

/// What a refused start on [machine] says to a person, whichever way it was refused: each of `Start`'s refusals in
/// its own words, any other error of the machine by what it says, **never by the wire's type name alone**. Also safe
/// for an operation that is no start: the refusals only `Start` answers are the only ones worded as a start's.
String startRefusalWords(Object error, {required String machine}) {
  final said = startRefusalSaid(error);
  String text(String key) => switch (said) {
    VarlinkException(:final parameters) when parameters[key] is String => (parameters[key] as String).trim(),
    _ => '',
  };
  String sentence(String words) => words.isEmpty || '.!?'.contains(words[words.length - 1]) ? words : '$words.';
  return switch (said) {
    SignInNeeded(:final who, running: null) =>
      '$who is not signed in on $machine, so nothing was started. Sign it in there, then start again.',
    SignInNeeded(:final who) =>
      '$who is not signed in on $machine, so nothing was started. A sign-in to it already runs there: finish it, '
          'then start again.',
    VarlinkException(simpleName: 'StartsHeld', :final parameters) => _heldWords(parameters['holds'], machine),
    VarlinkException(simpleName: 'VaultLocked') =>
      'The vault on $machine is locked, so nothing was done. Unlock it, then try again.',
    VarlinkException(simpleName: 'FirstStartRefused') => switch ((text('detail'), text('reason'))) {
      (final detail, _) when detail.isNotEmpty =>
        '$machine did not take the yes to the first start: ${sentence(detail)}',
      (_, final reason) => '$machine did not take the yes to the first start${reason.isEmpty ? '' : ' ($reason)'}.',
    },
    VarlinkException(simpleName: 'UnknownHostKey') =>
      '$machine has never met ${text('host').isEmpty ? 'the repository\'s host' : text('host')}, so nothing was '
          'started.${text('detail').isEmpty ? '' : ' ${sentence(text('detail'))}'}',
    VarlinkException(simpleName: 'BranchTaken') =>
      '${_task(text('task'))} was not started: its branch${text('branch').isEmpty ? '' : ' ${text('branch')}'} is '
          'taken.${text('detail').isEmpty ? '' : ' ${sentence(text('detail'))}'} Name another branch.',
    VarlinkException(simpleName: 'ContainerNameTaken') when text('blocking').isNotEmpty =>
      '${_task(text('task'))} was not started: its container ${text('container')} is held by '
          '${lineShownWithin(text('blocking'), 64)} on $machine, which Porelo does not recognize. '
          "'porelo doctor' there says how to clear it.",
    VarlinkException(simpleName: 'ContainerNameTaken') =>
      '${_task(text('task'))} was not started: its container ${text('container')} is held by '
          '${text('ownerTask').isEmpty ? 'something $machine cannot name' : 'the task ${text('ownerTask')}${text('ownerProject').isEmpty ? '' : ' of ${text('ownerProject')}'}'}. '
          'Choose another task name.',
    VarlinkException(simpleName: 'AlreadyStarting') =>
      '${_task(text('task'))} is being started on $machine already; nothing more was started.',
    VarlinkException(simpleName: 'MadeWithAnother') =>
      '${_task(text('task'))} was made with ${text('agent').isEmpty ? 'another agent' : text('agent')}'
          '${text('model').isEmpty ? '' : ' (${text('model')})'} and starts again only with it; nothing was started.',
    SourcesRefused(:final checks) => switch ([
      for (final check in checks)
        if (!check.ready) '${saidShown(check.directory)}: ${sentence(saidShown(check.detail))}',
    ]) {
      final held when held.isNotEmpty => 'Nothing was started on $machine. ${held.join(' ')}',
      _ => '$machine refused the repositories of the start and did not say which; nothing was started.',
    },
    CheckoutRefused(:final reason, :final detail) =>
      'Nothing was started on $machine: ${checkoutRefusedWords(reason, saidShown(detail))}',
    VarlinkException(simpleName: 'NoSuchTask') =>
      '$machine has no task${text('task').isEmpty ? '' : ' ${text('task')}'}.',
    VarlinkException(simpleName: 'RightsChanged') =>
      '$machine refused: a task keeps the workspace, equipment and rights it was started with. Start a new task '
          'for others.',
    VarlinkException(simpleName: 'StartRuleBroken') =>
      '$machine refused the start: ${startRuleWords(text('rule'))}.'
          '${switch (shownName(text('detail'), most: 200)) {
            '' => '',
            final part => ' What breaks it: $part.',
          }}',
    VarlinkException(isMethodNotFound: true) => '$machine does not offer this; it needs a newer Porelo.',
    VarlinkException(:final simpleName, :final parameters) => switch ([
      text('detail'),
      text('message'),
      text('reason'),
    ].where((each) => each.isNotEmpty).firstOrNull) {
      final words? => '$machine refused: ${sentence(words)}',
      null =>
        '$machine refused ($simpleName'
            // The keys alone: a value the machine sent may be anything, a secret among them, and is never shown.
            '${parameters.isEmpty ? '' : ': ${parameters.keys.join(', ')}'}).',
    },
    _ => '$said',
  };
}

/// Why a new checkout cannot be made where it was asked for, in words, with the machine's own [detail] for a reason
/// this build does not know and for a taken name, which the folder, a repository or a kept gate may hold.
String checkoutRefusedWords(String reason, String detail) => switch (reason) {
  'FOLDER_MISSING' => 'the folder for the checkout is not there. Choose another.',
  'NOT_WRITABLE' => 'the folder for the checkout cannot be written. Choose another.',
  'NAME_TAKEN' when detail.isNotEmpty => detail.endsWith('.') ? detail : '$detail.',
  'NAME_TAKEN' => 'the folder already holds something of that name. Give the checkout another name.',
  'NAME_REFUSED' => 'the checkout cannot have that name${detail.isEmpty ? '.' : ': $detail'}',
  _ => detail.isEmpty ? 'the checkout cannot be made there.' : detail,
};

/// Whether [error] is a refusal Start answered, named or typed, rather than a fault on the way to the machine.
bool isStartRefusal(Object error) =>
    error is VarlinkException ||
    error is SignInNeeded ||
    error is NoSuchDestination ||
    error is EarlierWorkWaits ||
    error is UpstreamUnreadable ||
    error is StartRefused;

/// Porelo's name and parameters of a refusal Start answered, as the machine gave them; null for anything else, such as
/// a connection lost on the way, after which nobody knows whether Start made the task.
(String, Map<String, Object?>)? poreloStartRefusal(Object error) => switch (error) {
  VarlinkException(:final simpleName, :final parameters) => (simpleName, parameters),
  SignInNeeded(:final agent, :final running) => ('SignInNeeded', {'agent': agent, 'running': ?running}),
  NoSuchDestination(:final credential) => ('NoSuchDestination', {'name': credential}),
  EarlierWorkWaits(:final task, :final commit, :final subject) => (
    'EarlierWorkWaits',
    {'task': task, 'commit': commit, 'subject': subject},
  ),
  UpstreamUnreadable(:final cause, :final detail, :final fix) => (
    'UpstreamUnreadable',
    {'cause': cause, 'detail': detail, 'fix': fix},
  ),
  StartRefused(:final action) => ('StartRefused', {'action': action.name}),
  _ => null,
};

String _task(String task) => task.isEmpty ? 'The task' : task;

/// Why `StartsHeld` refused a start on [machine], from the holds it named, each with the way it is lifted: an emergency
/// stop's by Let it run on on the machine's page, a restart's by Go on there, the host's only by the host. A refusal
/// that names none of them is said as a hold of an unnamed kind, never as a restart.
String _heldWords(Object? holds, String machine) {
  final kinds = [
    if (holds case final List<Object?> listed)
      for (final each in listed)
        if (StartsHold.from(each) case final hold?) hold.kind,
  ];
  final page = "Open $machine's page";
  final ways = [
    if (kinds.contains('emergency'))
      'an emergency stop holds back everything that runs with nobody attending there, your own unattended starts '
          'included ($page and press Let it run on)',
    if (kinds.contains('restart'))
      '$machine was restarted and work that starts by itself waits there until you let it go on ($page and press Go '
          'on)',
    if (kinds.contains('host')) 'the host holds back work that starts by itself there (only the host lifts it)',
    for (final kind in kinds.where((kind) => !const {'emergency', 'restart', 'host'}.contains(kind)).toSet())
      'it holds back work that starts by itself: ${shownName(kind)}',
  ];
  if (ways.isEmpty) {
    return '$machine holds back work that starts by itself, so nothing was started. $page to see why.';
  }
  return 'Nothing was started on $machine: ${ways.join('; and ')}. A start you attend in its terminal still runs.';
}

/// What each right of a task allows, in plain words that follow "the right to"; the names are the machine's.
/// No call of the machine answers a missing right: a task meets one in the refusal of what it handed in and in
/// its gate's log, so the words serve the page that lists a task's rights.
const rightLabels = <String, String>{
  'push': 'push work to the gate',
  'reply': 'reply in threads',
  'openThreads': 'open threads',
  'resolveThreads': 'resolve threads',
  'start': 'start tasks',
  'stop': 'stop the tasks it started',
  'done': 'report its own end',
  'report': 'hand back a result',
  'reject': 'reject a waiting push',
};

/// The plain words of the right the machine names [right], or that name itself where the window does not know it:
/// a right a newer machine added is still said, **never left out**.
String rightLabel(String right) =>
    rightLabels[right] ??
    switch (shownName(right)) {
      '' => 'do this',
      final name => name,
    };

const _startRules = <String, String>{
  'foreignWorkLeadsOut':
      "a task reading another task's work cannot hold project services, the right to push, extra credentials or an "
      'open clearance',
  'foreignWorkNamesNoRights': "a task reading another task's work must be started with its rights named",
  'rejectWithPush': 'a task cannot hold the right to reject a waiting push together with the right to push',
  'rejectOverOwnWork': 'a task cannot reject its own work',
  'pushWithoutOwnWork': 'only a task on its own work can hold the right to push',
  'exceedsParent': 'a started task cannot hold more than the task that started it',
};

/// The rule of Porelo's a refused start broke, in plain words, or the machine's own name for one the window does not
/// know.
String startRuleWords(String rule) =>
    _startRules[rule] ??
    switch (shownName(rule)) {
      '' => 'it breaks a rule the machine did not name',
      final name => 'it breaks the rule $name',
    };

/// A name the machine sent, as it is shown: nothing but its printable characters, and never longer than [most],
/// which is as long as a name is unless the caller knows a longer one.
String shownName(String name, {int most = 64}) {
  final printable = name.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
  return printable.length <= most ? printable : '${printable.substring(0, most)}…';
}

/// The sign-ins a start refused for, one per agent and machine, each offered under *Needs you* until the machine says
/// its agent is signed in there.
class SignInsNeeded extends ChangeNotifier {
  final _needed = <(String, String), SigningIn>{};

  /// Each sign-in still needed, in the order the starts were refused.
  List<SigningIn> get all => List.unmodifiable(_needed.values);

  /// Keeps the sign-in of [agent] on [machine], made by [make] where none is kept yet: a start refused again for it
  /// adds no second. Answers whether its row stands now, so nothing says it is offered where it is not.
  bool need(String machine, String agent, SigningIn Function() make) {
    if (_needed.containsKey((machine, agent))) return true;
    final signingIn = make();
    _needed[(machine, agent)] = signingIn;
    void follow() {
      if (!signingIn.signedIn || !identical(_needed[(machine, agent)], signingIn)) return;
      signingIn.removeListener(follow);
      _drop((machine, agent));
    }

    signingIn.addListener(follow);
    notifyListeners();
    follow();
    return identical(_needed[(machine, agent)], signingIn);
  }

  /// Drops every sign-in kept for a machine [watched] no longer says is watched; a sign-in that runs goes on there.
  void keepOnly(bool Function(String machine) watched) {
    final gone = [
      for (final key in _needed.keys)
        if (!watched(key.$1)) key,
    ];
    for (final key in gone) {
      _drop(key);
    }
  }

  void _drop((String, String) key) {
    final signingIn = _needed.remove(key);
    if (signingIn == null) return;
    // Left, not disposed: its row is still drawn as resolved, and a sign-in that runs goes on on the machine.
    signingIn.leave();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final signingIn in _needed.values) {
      signingIn
        ..leave()
        ..dispose();
    }
    _needed.clear();
    super.dispose();
  }
}
