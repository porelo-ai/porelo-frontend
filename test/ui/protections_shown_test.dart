import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart'
    show BlockTask, protectionSentences, taskProtectionSentences, weakerProtectionWords;
import 'package:porelo_contracts_daemon/common.dart' as common;
import 'package:porelo_contracts_daemon/gate.dart' as gate;
import 'package:porelo_contracts_daemon/messaging.dart' as messaging;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/project_forge.dart' show waitingChangesOn;
import 'package:porelo_frontend/src/app/protections.dart' show withoutGateWords;
import 'package:porelo_frontend/src/app/push_trial.dart' show PushTrial;
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/vm_life.dart';
import 'package:porelo_frontend/src/ui/attention_view.dart' show WorkRow;
import 'package:porelo_frontend/src/ui/expandable_list_row.dart';
import 'package:porelo_frontend/src/ui/gate_view.dart';
import 'package:porelo_frontend/src/ui/log_view.dart';
import 'package:porelo_frontend/src/ui/operations.dart';
import 'package:porelo_frontend/src/ui/project_forge_view.dart';
import 'package:porelo_frontend/src/ui/protected_words.dart';
import 'package:porelo_frontend/src/ui/vm_life_dialog.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../features/step/i_agree_to_stop_everything.dart';
import '../features/step/every_project_on_the_machine_is_registered_on_it_alone.dart';
import '../features/step/i_agree_to_remove_it.dart';
import '../features/step/i_ask_to_remove_this_project.dart';
import '../features/step/i_ask_to_stop_everything.dart';
import '../features/step/i_ask_to_stop_everything_on_every_machine.dart';
import '../features/step/i_grant_from_what_needs_a_person.dart';
import '../features/step/i_open_the_waiting_push.dart';
import '../features/step/i_read_the_message_from.dart';
import '../features/step/i_review_what_is_waiting_at_the_gate.dart';
import '../features/step/i_start_work_in_this_project.dart';
import '../features/step/the_machine_says_needs_a_grant_for_in.dart';
import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/capabilities.dart';
import '../support/entry_process.dart';
import '../support/expand_list_rows.dart';
import '../support/said.dart';
import '../support/take_off_answers.dart';
import '../support/lima.dart';

const _shell = 'porelo-checkout-shell';
const _second = Machine(name: 'elsewhere', socketPath: '/unused/elsewhere.sock');

final _gate = protectionSentences['gate']!;
final _egress = protectionSentences['egress_enforced']!;
final _memory = protectionSentences['memory_limit']!;

/// A machine that can be asked anew what it protects a task with, as the connected one can.
class _Machine extends FakeBackend implements ReadsCapabilities {
  _Machine(super.tasks);

  int described = 0;

  @override
  String get label => 'this machine';

  @override
  Future<ContractCapabilities> capabilities() async {
    described++;
    return whatItIs.capabilities;
  }
}

/// Lets [machine] answer from now on that it keeps every protection but [missing], and names [also] beside them.
void _lacks(FakeBackend machine, Set<String> missing, {Set<String> also = const {}}) {
  final was = machine.whatItIs;
  machine.whatItIs = ServiceInfo(
    product: was.product,
    version: was.version,
    vendor: was.vendor,
    contracts: was.contracts,
    capabilities: ContractCapabilities(
      functions: was.capabilities.functions,
      protections: {...offersEverything.protections.difference(missing), ...also},
    ),
  );
}

Future<_Machine> _start(
  WidgetTester tester, {
  Set<String> missing = const {},
  Set<String> also = const {},
  List<Task>? tasks,
}) async {
  await World.startBackend(const []);
  final machine = _Machine(tasks ?? World.work);
  addTearDown(machine.stop);
  World.backend = machine;
  _lacks(machine, missing, also: also);
  await World.startApp(tester);
  return machine;
}

Future<void> _toThePage(WidgetTester tester) => toTheMachinesPage(tester, World.machines.current.name);

final _part = find.byKey(const Key('machine-protections'));
final _marks = find.byKey(const Key('protection-mark'));
final _signs = find.byKey(const Key('protection-sign'));

Finder _in(Finder where, Finder what) => find.descendant(of: where, matching: what);

/// What the marks and signs inside [where] say, the words as they are drawn and a sign's as its tooltip.
List<String> _said(WidgetTester tester, [Finder? where]) => [
  for (final text in tester.widgetList<Text>(
    where == null ? _in(_marks, find.byType(Text)) : _in(where, _in(_marks, find.byType(Text))),
  ))
    text.data!,
  for (final sign in tester.widgetList<Tooltip>(where == null ? _signs : _in(where, _signs))) sign.message!,
];

Future<void> _toRunning(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('work-view-running')));
  await World.settle(tester);
}

const _runtime = 'microsandbox';
const _project = 'checkout';

/// What a machine says of work under another runtime that lacks two protections, of ordinary work, and of none at all.
const _weaker = <String, Object?>{
  'weaker': true,
  'runtime': _runtime,
  'lacks': ['gate', 'egress_enforced'],
};
const _ordinary = <String, Object?>{'weaker': false, 'runtime': 'standard', 'lacks': <String>[]};
const _noRuntime = <String, Object?>{'weaker': true};
const _weakerLeftOut = <String, Object?>{'runtime': 'standard', 'lacks': <String>[]};

/// The words a person reads for [own], as a machine says it; null for ordinary work.
String? _wordsOf(Map<String, Object?> own) => weakerProtectionWords(
  weaker: own['weaker'] as bool?,
  runtime: own['runtime'] as String?,
  lacks: own['lacks'] as List<String>?,
);

/// A weaker task and the ordinary one beside it, which a place shows alike.
typedef _Pair = ({String weaker, String beside});

const _running = (weaker: _shell, beside: 'porelo-checkout-beside');
const _heldBack = (weaker: 'porelo-checkout-held', beside: 'porelo-checkout-held-beside');
const _notBack = (weaker: 'porelo-checkout-not-back', beside: 'porelo-checkout-not-back-beside');
const _ended = (weaker: 'porelo-checkout-ended', beside: 'porelo-checkout-ended-beside');

/// The removal of a project names these two, and no other.
const _removed = (weaker: _shell, beside: 'porelo-checkout-migrate');

/// The name within its project.
String _short(String task) => task.replaceFirst('porelo-$_project-', '');

/// The one weaker task of the machine, and what the machine says of it, of its push and of its messages.
var _theWeaker = _running.weaker;
var _ownOfTheWeaker = _weaker;

Map<String, Object?> _ownOf(String task) => task == _theWeaker ? _ownOfTheWeaker : _ordinary;

Task _task(String name, Map<String, Object?> own, [Map<String, Object?> more = const {}]) => Task.from(
  said(contract.Task.fromJson, {
    for (final MapEntry(:key, :value) in wire(World.aTask(name, _project, mode: 'UNATTENDED')).entries)
      if (!_ordinary.containsKey(key)) key: value,
    ...more,
    ...own,
  }),
);

/// Every pair's two tasks, and the one the removal of the project names. [of] says what the machine recorded of each.
List<Task> _everyTask([Map<String, Object?> Function(String task) of = _ownOf]) {
  Iterable<Task> both(_Pair pair, [Map<String, Object?> more = const {}]) => [
    for (final name in [pair.weaker, pair.beside]) _task(name, of(name), more),
  ];
  const file = HandedFile(name: 'notes.txt', bytes: 3, sha256: 'ab');
  return [
    for (final task in both(_running, const {'waiting': 1})) FakeBackend.withHandIn(task, files: const [file]),
    ...both(_heldBack, const {'running': false, 'afterRestart': 'HELD'}),
    ...both(_notBack, const {'running': false, 'afterRestart': 'NOT_BACK'}),
    ...both(_ended, const {
      'activity': 'ENDED',
      'agentEnded': {'at': '2026-10-03T12:57:30Z', 'finished': true, 'error': '', 'source': '', 'unpushed': 2},
    }),
    _task(_removed.beside, of(_removed.beside), const {'running': false}),
  ];
}

String _subjectOf(String task) => 'What ${_short(task)} made';

/// The pushes of the running pair, each with what the machine recorded of its task.
GateState _pushesOf(Iterable<String> tasks) => GateState.from(
  said(gate.PendingAnswer.fromJson, {
    'mode': 'gatekeeping',
    'pending': [
      for (final task in tasks)
        {
          'name': _short(task),
          'commit': (task == _running.weaker ? 'a' : 'b') * 40,
          'subject': _subjectOf(task),
          'waiting': '4 minutes',
          'at': '2026-09-07T14:12:00Z',
          ..._ownOf(task),
        },
    ],
  }),
);

/// A place a task is shown in.
class _Place {
  const _Place({
    required this.go,
    required this.named,
    this._marked,
    this._withTheMachine,
    this.pair = _running,
    this.phone = 390,
    this.restarted = false,
    this.saysTheMachine = true,
    this.ofAMessage = false,
    this.recorded = false,
  });

  /// How it is reached.
  final Future<void> Function(WidgetTester tester, String task) go;

  /// What shows that the task is there.
  final Finder Function(String task) named;
  final Finder Function(String task)? _marked;
  final Finder Function(String task)? _withTheMachine;

  /// The two tasks it shows.
  final _Pair pair;

  /// Whether the machine must have been restarted.
  final bool restarted;

  /// A phone's width; more where the test's own font, wider than the window's, makes a button alone fill it.
  final double phone;

  /// Whether an ordinary task is marked for what its machine lacks; a line of *Peers* marks its sender alone.
  final bool saysTheMachine;

  /// Whether what it shows is a message, whose sender is no task of the machine where `weaker` is left out.
  final bool ofAMessage;

  /// Whether what was recorded with a push stands there, whatever the machine lists now.
  final bool recorded;

  /// What holds the marks of the task alone.
  Finder marked(String task) => (_marked ?? named)(task);

  /// What holds them and, where that stands apart, what the machine lacks.
  Finder withTheMachine(String task) => (_withTheMachine ?? _marked ?? named)(task);
}

Finder _row(String start, [String task = '']) => find.byWidgetPredicate(
  (widget) => switch (widget) {
    ExpandableListRow(key: ValueKey<String>(:final value)) =>
      value.startsWith('attention-row $start ') && value.contains(task),
    _ => false,
  },
);

Finder _nearest(Type type, Finder of) => find.ancestor(of: of, matching: find.byType(type)).first;

/// The block [WeakerTasks] draws for [task].
Finder _blockOf(String task) => find.descendant(
  of: find.byType(WeakerTasks),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is Column &&
        switch (widget.children.firstOrNull) {
          Text(:final data) => data == task,
          _ => false,
        },
  ),
);

Finder _stoppedLine(String task) => find.byWidgetPredicate(
  (widget) =>
      widget is Text &&
      widget.key == const Key('stopped-task') &&
      (widget.data == task || (widget.data ?? '').startsWith('$task ')),
);

final _dialog = find.byWidgetPredicate((widget) => widget is AlertDialog || widget is SimpleDialog);

BuildContext _context(WidgetTester tester) => tester.element(find.byType(Scaffold).first);

Future<void> _toNeedsYou(WidgetTester tester) async {
  World.shell.goTo(Section.attention);
  await World.settle(tester);
}

Future<void> _asks(WidgetTester tester, String task) async {
  World.backend.asking.add(World.blocked('api.example.test:443', task: task));
  await World.settle(tester);
}

Future<void> _settles(WidgetTester tester, String task, String verdict) async {
  await _toNeedsYou(tester);
  await _asks(tester, task);
  World.backend.asking.add(World.settled(World.blocked('api.example.test:443', task: task), verdict));
  await World.settle(tester);
}

Future<void> _toItsTab(WidgetTester tester, String task) async {
  await _toRunning(tester);
  await tester.tap(find.byKey(ValueKey<String>('running-tab ${World.machines.current.name}/$task')));
  await World.settle(tester);
}

Future<void> _toTheGate(WidgetTester tester, String _) async {
  World.fleet.selectProject(_project);
  await World.settle(tester);
  await iReviewWhatIsWaitingAtTheGate(tester);
}

Future<void> _toItsReview(WidgetTester tester, String task) async {
  await _toTheGate(tester, task);
  await iOpenTheWaitingPush(tester, _subjectOf(task));
}

/// Runs what the row of [task] in Work offers as [id].
Future<void> _choose(WidgetTester tester, String task, String id) async {
  final row = tester
      .widgetList<WorkRow>(find.byType(WorkRow, skipOffstage: false))
      .singleWhere((each) => each.tile.task?.name == task);
  if (id == 'image') {
    row.onImageSettings!();
  } else {
    final command = row.actions.singleWhere((each) => each.id == id);
    expect(command.unavailable, isNull, reason: '$id of $task');
    command.run();
  }
  await World.settle(tester);
}

/// The dialogs opened from one task, by what its row offers.
const _dialogs = <String, String>{
  'the dialog that removes it': 'work.remove',
  'the dialog that recreates it': 'work.recreate',
  'the dialog that takes a file back': 'work.takeBack',
  'the choice of its logs': 'work.log',
  'the dialog that writes to its agent': 'work.tell',
  'the title of Peers': 'work.talk',
  'the dialog on a blocked connection': 'work.enforcement',
  'the dialog that lets it reach more': 'work.widen',
  'the dialog that takes something back': 'work.narrow',
  'the dialog on its image': 'image',
};

/// Opens *Peers* of [of] and lets one message be sent in its mailbox, of whose sender the machine says [sender].
Future<void> _sentIn(WidgetTester tester, String of, Map<String, Object?> sender) async {
  await _choose(tester, of, 'work.talk');
  World.backend.talking.add(
    TalkEvent.from(
      said(messaging.TalkAnswer.fromJson, {
        'task': of,
        'at': '2026-10-03T12:57:30Z',
        'event': 'sent',
        'message': 'm-1.json',
        'peer': 'reviewer',
        ...sender,
      }),
    ),
  );
  await World.settle(tester);
}

Future<void> _startsUnattended(WidgetTester tester, String task) async {
  final all = World.backend.tasksNow;
  World.backend.publish([
    for (final each in all)
      if (each.name != task) each,
  ]);
  await World.settle(tester);
  World.fleet.selectProject(_project);
  await iStartWorkInThisProject(tester);
  await World.toStartStep(tester, StartPage.task);
  World.starting
    ..chooseAgent('other-agent')
    ..chooseMode(Mode.unattended);
  await tester.enterText(find.byKey(const Key('start-name')), _short(task));
  await tester.enterText(find.byKey(const Key('start-prompt')), 'Check the change');
  await World.settle(tester);
  await World.pressStart(tester);
  World.backend.publish(all);
  await World.backend.launch.close();
  await World.settle(tester);
}

/// The VM's stop where this computer has none: the real dialog, its host's answer alone stood in for.
class _StandInVm extends VmLife {
  _StandInVm() : super(machines: World.machines, machine: _vm, start: false, record: (_, _, _) {});

  static Machine get _vm => Machine.lima(name: World.machines.current.name, vm: 'porelo', hostKey: '');

  @override
  Future<void> load() async {
    read = true;
    notifyListeners();
  }
}

/// Each place a task, its push or its message is shown in.
final _places = <String, _Place>{
  'its row of Work': _Place(go: (tester, task) async {}, named: tileFor),
  "its row of the machine's tasks": _Place(
    go: (tester, task) async {
      World.shell.choosePlace(
        ShellPlace(Section.machine, machine: World.machines.current, machineSection: MachineSection.tasks),
      );
      await World.settle(tester);
    },
    named: tileFor,
  ),
  'its question in Needs you': _Place(
    go: (tester, task) async {
      await _asks(tester, task);
      await _toNeedsYou(tester);
    },
    named: (task) => _row('question', task),
  ),
  'its end in Needs you': _Place(
    pair: _ended,
    go: (tester, task) => _toNeedsYou(tester),
    named: (task) => find.byKey(ValueKey<String>('attention-row ended ${World.machines.current.name}/$task')),
  ),
  'its waiting work in Needs you': _Place(
    go: (tester, task) => _toNeedsYou(tester),
    named: (task) => _row('gate', task),
  ),
  'its row of Needs you after a restart': _Place(
    pair: _notBack,
    restarted: true,
    go: (tester, task) => _toNeedsYou(tester),
    named: (task) => find.byKey(ValueKey<String>('attention-row after restart ${World.machines.current.name}/$task')),
  ),
  'its question that ran out': _Place(
    go: (tester, task) => _settles(tester, task, 'timeout'),
    named: (task) => _row('ran out', task),
  ),
  'its question once answered': _Place(
    go: (tester, task) => _settles(tester, task, 'allow'),
    named: (task) => _in(find.byKey(const Key('recently-resolved')), _row('question', task)),
  ),
  'its message in Needs you': _Place(
    ofAMessage: true,
    go: (tester, task) => _toNeedsYou(tester),
    named: (task) => _row('message', '/$task/'),
  ),
  'the dialog that reads its message': _Place(
    ofAMessage: true,
    go: (tester, task) async {
      await _toNeedsYou(tester);
      await iReadTheMessageFrom(tester, task);
    },
    named: (task) => find.byKey(const Key('held-message-dialog')),
  ),
  'the authorization it needs': _Place(
    go: (tester, task) async {
      await theMachineSaysNeedsAGrantForIn(tester, 'jira', task, _project);
      await _toNeedsYou(tester);
    },
    named: (task) => _row('authorization'),
  ),
  'the dialog that grants it': _Place(
    go: (tester, task) async {
      await theMachineSaysNeedsAGrantForIn(tester, 'jira', task, _project);
      await _toNeedsYou(tester);
      await iGrantFromWhatNeedsAPerson(tester, 'jira');
    },
    named: (task) => find.byKey(const Key('grant-dialog')),
  ),
  'its tab of Running': _Place(
    go: (tester, task) => _toRunning(tester),
    named: (task) => find.byKey(ValueKey<String>('running-tab ${World.machines.current.name}/$task')),
  ),
  'the bar of Running': _Place(go: _toItsTab, named: (task) => find.byKey(const Key('running-protection'))),
  'the card of the tasks held back': _Place(
    pair: _heldBack,
    restarted: true,
    go: (tester, task) => _toThePage(tester),
    named: (task) => find.byKey(ValueKey<String>('machine-held $task')),
    marked: (task) => _nearest(Row, find.byKey(ValueKey<String>('machine-held $task'))),
  ),
  'its own page': _Place(
    pair: _heldBack,
    restarted: true,
    go: (tester, task) async {
      await _toThePage(tester);
      await World.tapInView(tester, 'machine-held $task');
    },
    // Drawn with no height where there is nothing to say.
    named: (task) => find.byKey(const Key('work-protection'), skipOffstage: false),
  ),
  'what the emergency stop would stop': _Place(
    go: (tester, task) => iAskToStopEverything(tester),
    named: (task) => find.byKey(ValueKey<String>('would-stop $task')),
    marked: (task) => _nearest(Column, find.byKey(ValueKey<String>('would-stop $task'))),
  ),
  'what the emergency stop stopped': _Place(
    go: (tester, task) async {
      await iAskToStopEverything(tester);
      await iAgreeToStopEverything(tester);
    },
    named: _stoppedLine,
    marked: (task) => _nearest(Column, _stoppedLine(task)),
  ),
  'the stop on every machine': _Place(
    go: (tester, task) => iAskToStopEverythingOnEveryMachine(tester),
    named: (task) => _in(_dialog, find.textContaining(task)),
    marked: _blockOf,
    withTheMachine: (task) => find.byType(WeakerTasks),
  ),
  'the stop of its VM': _Place(
    go: (tester, task) async {
      unawaited(
        showDialog<void>(
          context: _context(tester),
          builder: (_) => VmLifeDialog(life: _StandInVm()),
        ),
      );
      await World.settle(tester);
    },
    named: (task) => _in(find.byKey(const Key('vm-dialog')), find.textContaining(task)),
    marked: _blockOf,
    withTheMachine: (task) => find.byType(WeakerTasks),
  ),
  'its console beside a page': _Place(
    go: (tester, task) async {
      World.openBoard();
      await World.settle(tester);
      final machine = World.machines.current;
      World.blocks!.frame!.showConsole(
        machine,
        BlockTask(machine: machine.name, project: _project, name: task),
        'An Agent',
      );
      await World.settle(tester);
    },
    named: (task) => find.byKey(const Key('console-panel-task')),
    phone: 500,
  ),
  'its log as a page': _Place(
    go: (tester, task) async {
      await _choose(tester, task, 'work.log');
      await tester.tap(inTheFinder('agent.log'));
      await World.settle(tester);
    },
    named: (task) => find.byType(LogView),
  ),
  'the page of its unattended run': _Place(go: _startsUnattended, named: (task) => find.byType(OperationOutputView)),
  'its push at the gate': _Place(
    recorded: true,
    go: _toTheGate,
    named: (task) => _in(find.byType(GateView), find.text(_subjectOf(task))),
    marked: (task) => find.byKey(ValueKey<String>('waiting-protection ${_short(task)}')),
  ),
  'the changes that wait for its project': _Place(
    recorded: true,
    go: (tester, task) async {
      unawaited(
        showWaitingChanges(
          _context(tester),
          waitingChangesOn(
            World.machines,
            World.machines.current,
            World.fleet,
            address: 'https://forge.example.org/acme/checkout.git',
            project: _project,
          ),
        ),
      );
      await World.settle(tester);
    },
    named: (task) => find.byKey(ValueKey<String>('change ${_short(task)}')),
    marked: (task) => find.byKey(ValueKey<String>('change-protection ${_short(task)}')),
  ),
  'the review of its push': _Place(
    recorded: true,
    go: _toItsReview,
    named: (task) => _in(find.byType(ReviewView), find.textContaining(_subjectOf(task))),
    marked: (task) => find.byKey(const Key('review-protection')),
  ),
  'a trial it holds': _Place(
    go: (tester, task) async {
      await _toItsReview(tester, task);
      World.gate.keepTrial(
        PushTrial(
          machine: World.machines.current.name,
          project: _project,
          push: World.gate.looking!.id,
          pushName: World.gate.looking!.name,
          task: task,
          commit: World.gate.reviewed!,
        ),
      );
      await World.settle(tester);
    },
    named: (task) => find.byKey(const Key('review-trial')),
  ),
  'a push it rejected': _Place(
    go: (tester, task) async {
      await _toTheGate(tester, task);
      World.backend
        ..theGate = _pushesOf(const [])
        ..pushEnds[_short(task)] = PushEnd(decision: 'REJECTED', rejectedBy: _short(task));
      await World.gate.lookAt(World.fleet.backend, World.gate.project!);
      await World.settle(tester);
    },
    named: (task) => find.byType(RejectedNotice),
  ),
  for (final MapEntry(key: place, value: id) in _dialogs.entries)
    place: _Place(go: (tester, task) => _choose(tester, task, id), named: (task) => _dialog),
  'its line in Peers': _Place(
    ofAMessage: true,
    saysTheMachine: false,
    go: (tester, task) => _sentIn(tester, task, _ownOf(task)),
    named: (task) => find.byKey(const ValueKey<String>('talk-event 0')),
  ),
  'its name among the peers of another': _Place(
    go: (tester, task) async {
      World.backend.peersOf[_removed.beside] = [
        TalkPeer(name: _short(task), address: 'inbox:', trust: 'vouched', perDay: 9, mode: 'allow', held: false),
      ];
      await _choose(tester, _removed.beside, 'work.talk');
    },
    named: (task) => find.byKey(ValueKey<String>('peer ${_short(task)}')),
  ),
  'the removal of its project': _Place(
    pair: _removed,
    go: (tester, task) async {
      World.fleet.selectProject(_project);
      await World.settle(tester);
      await iAskToRemoveThisProject(tester);
    },
    named: (task) => _in(_dialog, find.textContaining(task)),
    marked: (task) => _nearest(Padding, _in(_dialog, find.textContaining(task))),
  ),
};

/// Goes to [place] as it shows [task], on a machine that lacks [missing] and says [weaker] of the weaker task. Where
/// [gone], the machine lists [task] no more.
Future<void> _arrive(
  WidgetTester tester,
  _Place place,
  String task, {
  Set<String> missing = const {},
  Map<String, Object?> weaker = _weaker,
  bool gone = false,
}) async {
  _theWeaker = place.pair.weaker;
  _ownOfTheWeaker = weaker;
  await World.startBackend(const []);
  final machine = _Machine([
    for (final each in _everyTask())
      if (!gone || each.name != task) each,
  ]);
  addTearDown(machine.stop);
  World.backend = machine..theGate = _pushesOf([_running.weaker, _running.beside]);
  _lacks(machine, missing);
  for (final each in [_running.weaker, _running.beside]) {
    World.holdAMessage(
      task: each,
      peer: 'reviewer',
      text: 'Please review this change.',
      standing: 'held',
      reason: 'every message waits',
      sender: _ownOf(each),
    );
  }
  await everyProjectOnTheMachineIsRegisteredOnItAlone(tester);
  await World.startApp(tester);
  // High enough that a list builds each of its rows.
  tester.view.physicalSize = const Size(1280, 3000);
  if (place.restarted) {
    machine.sayHolds(_restarted);
    await World.fleet.refresh();
  }
  await World.settle(tester);
  await place.go(tester, task);
}

int _times(String sentence, List<String> words) => sentence.allMatches(words.join('\n')).length;

/// A host whose forge is forwarded to this computer.
final _forgeHost = Machine.fromHostCard(
  HostCardSsh(
    name: 'elsewhere',
    address: 'elsewhere.example.org',
    sshPort: 22,
    hostKey: _hostKey,
    login: 'hana',
    publicKey: _hostKey,
    webPort: 3000,
  ),
  socketPath: '/tmp/elsewhere.sock',
  sshConfig: '/tmp/elsewhere.config',
);

const _hostKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

HostHolds get _restarted => HostHolds(
  holds: const [StartsHold(kind: 'restart', id: 'r-1', since: '2026-12-07T10:00:00Z')],
  restartedAt: DateTime.utc(2026, 12, 7, 10),
);

void main() {
  group("a machine's page", () {
    // Harm: a person starts work on a machine that cannot hold it at the gate, and nothing ever said so.
    testWidgets('names each protection the machine lacks, in a phone window too', (tester) async {
      await _start(tester, missing: {'gate', 'memory_limit'});
      await _toThePage(tester);
      for (final width in [1280.0, 390.0]) {
        tester.view.physicalSize = Size(width, 1400);
        await World.settle(tester);
        expect(_in(_part, find.text(_gate)), findsOneWidget, reason: '$width');
        expect(_in(_part, find.text(_memory)), findsOneWidget, reason: '$width');
        expect(tester.getRect(_in(_part, find.text(_gate))).right, lessThanOrEqualTo(width));
      }
      expect(_in(_part, find.text(protectionSentences['private_network']!)), findsNothing);
      expect(tester.takeException(), isNull);
    });

    // Harm: a machine that lacks nothing is drawn as if something were wrong with it.
    testWidgets('has no such part where every protection is kept', (tester) async {
      await _start(tester);
      await _toThePage(tester);
      expect(find.byKey(const Key('machine-signal')), findsOneWidget);
      expect(_part, findsNothing);
    });

    // Harm: a protection newer than this window is dropped, or taken for one it knows.
    testWidgets('shows a word it does not know as it is, and lists nothing as missing for it', (tester) async {
      await _start(tester, also: {'moat'});
      await _toThePage(tester);
      expect(_in(_part, find.textContaining('moat')), findsOneWidget);
      expect(_in(_part, find.textContaining('missing')), findsNothing);
    });

    // Harm: a check that took too long once leaves a protection missing on screen for as long as the connection stands.
    testWidgets('asks anew when it is opened and at Check again, and the tasks follow', (tester) async {
      final machine = await _start(tester, missing: {'gate'});
      expect(_said(tester, tileFor(_shell)).single, contains(_gate));
      _lacks(machine, {'memory_limit'});
      final before = machine.described;
      await _toThePage(tester);
      expect(machine.described, greaterThan(before), reason: 'opened');
      expect(_in(_part, find.text(_gate)), findsNothing);
      expect(_in(_part, find.text(_memory)), findsOneWidget);

      _lacks(machine, const {});
      await World.tapInView(tester, 'machine-signal-action');
      expect(_part, findsNothing);
      World.shell.goTo(Section.work);
      await World.settle(tester);
      expect(tileFor(_shell), findsOneWidget);
      expect(_said(tester), isEmpty);
    });

    // Harm: what a machine said before it went away reads as how it stands now.
    testWidgets('says that it is the last known where the machine does not answer', (tester) async {
      await _start(tester, missing: {'gate'});
      await _toThePage(tester);
      expect(_part, findsOneWidget);
      expect(find.byKey(const Key('machine-protections-old')), findsNothing);
      World.backend.absent = const Disconnected('the line went away');
      World.backend.lose();
      await World.settle(tester);
      expect(_in(_part, find.text(_gate)), findsOneWidget);
      expect(find.byKey(const Key('machine-protections-old')), findsOneWidget);
    });

    // Harm: a machine nobody could ask is said to lack protection it may well have.
    testWidgets('claims nothing of a machine that never answered', (tester) async {
      await World.startBackend(World.work);
      World.backend.absent = const Disconnected('nobody there');
      _lacks(World.backend, {'gate'});
      await World.startApp(tester);
      await _toThePage(tester);
      expect(World.fleet.capabilities, isNull);
      expect(_part, findsNothing);
      expect(find.textContaining('Protection'), findsNothing);
    });
  });

  for (final MapEntry(key: where, value: place) in _places.entries) {
    final (:weaker, :beside) = place.pair;

    // Harm: a person meets the task only here, and takes it for as protected as any other.
    testWidgets('a weaker task is marked in $where with each protection it lacks', (tester) async {
      await _arrive(tester, place, weaker);
      expect(place.named(weaker), findsWidgets);
      final words = _said(tester, place.marked(weaker));
      expect(words, isNotEmpty);
      for (final each in words) {
        expect(each, allOf(contains(_gate), contains(_egress)));
      }
      expect(tester.takeException(), isNull);
    });

    // Harm: every task of a machine that lacks nothing carries a warning, and the real one is no longer seen.
    testWidgets('an ordinary task beside a weaker one has no mark in $where', (tester) async {
      await _arrive(tester, place, beside);
      expect(place.named(beside), findsWidgets);
      expect(_said(tester, place.marked(beside)), isEmpty);
    });

    // Harm: what the machine lacks hides what the task lacks, or the other way around.
    testWidgets('a weaker task on a machine that lacks another says all three once in $where', (tester) async {
      await _arrive(tester, place, weaker, missing: {'memory_limit'});
      final words = _said(tester, place.withTheMachine(weaker));
      for (final sentence in [_gate, _egress, _memory]) {
        expect(_times(sentence, words), 1, reason: '$sentence in $words');
      }
    });

    // Harm: a person meets the task only here, and never learns what its machine does not keep.
    testWidgets('an ordinary task is marked in $where with each protection its machine lacks', (tester) async {
      await _arrive(tester, place, beside, missing: {'gate', 'memory_limit'});
      expect(place.named(beside), findsWidgets);
      final words = _said(
        tester,
        place._withTheMachine == null ? place.marked(beside) : place.withTheMachine(beside),
      ).where((each) => !each.contains(_runtime));
      expect(words, place.saysTheMachine ? isNotEmpty : isEmpty);
      for (final each in words) {
        expect(each, allOf(contains(_gate), contains(_memory), contains(World.machines.current.name)));
      }
    });

    // Harm: a task nobody recorded the protection of passes for one that Porelo protects in full.
    for (final (said, own) in [
      ('without a recorded runtime', _noRuntime),
      if (!place.ofAMessage) ('whose machine does not say whether it is weaker', _weakerLeftOut),
    ]) {
      testWidgets('a task $said reads as the weakest in $where', (tester) async {
        await _arrive(tester, place, weaker, weaker: own);
        expect(_said(tester, place.marked(weaker)), isNotEmpty);
        expect(_said(tester, place.marked(weaker)), everyElement(contains(_wordsOf(own)!)));
      });
    }

    // Harm: a machine without SELinux or AppArmor marks every gVisor task, and the mark is no longer read.
    testWidgets('a gVisor task without the security label alone has no mark in $where', (tester) async {
      const own = {
        'weaker': false,
        'runtime': 'gvisor',
        'lacks': ['security_label'],
      };
      await _arrive(tester, place, weaker, weaker: own);
      expect(place.named(weaker), findsWidgets);
      expect(_said(tester, place.marked(weaker)), isEmpty);
    });

    // Harm: with everything missing the words push the task, or what is asked of it, out of a phone's window.
    testWidgets('every protection missing fits a phone window in $where', (tester) async {
      await _arrive(
        tester,
        place,
        weaker,
        missing: offersEverything.protections,
        weaker: {..._weaker, 'lacks': taskProtectionSentences.keys.toList()},
      );
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = Size(place.phone, 844);
      await World.settle(tester);
      expect(tester.takeException(), isNull);
      expect(_said(tester, place.marked(weaker)), isNotEmpty);
    });

    if (place.recorded) {
      // Harm: removing the task makes its push look like one that came through every protection.
      testWidgets('a push of a weaker task keeps its mark in $where once the task is removed', (tester) async {
        await _arrive(tester, place, weaker, gone: true);
        expect(World.fleet.tasks.map((each) => each.name), isNot(contains(weaker)));
        expect(_said(tester, place.marked(weaker)).single, allOf(contains(_gate), contains(_egress)));
      });
    }
  }

  // Harm: a mark at a message from outside claims something of a sender this machine knows nothing of.
  for (final (where, of) in [
    ('its row of Needs you', 'its message in Needs you'),
    ('the dialog that reads it', 'the dialog that reads its message'),
    ('a line in Peers', 'its line in Peers'),
  ]) {
    testWidgets('a message no task of the machine sent says nothing of its sender in $where', (tester) async {
      await _arrive(tester, _places[of]!, _running.weaker, missing: {'memory_limit'}, weaker: const {});
      expect(_places[of]!.named(_running.weaker), findsWidgets);
      expect(_said(tester, _places[of]!.named(_running.weaker)), isEmpty);
    });
  }

  for (final MapEntry(key: where, value: id) in _dialogs.entries) {
    // Harm: the person decides in a dialog that still shows the protection of the task that was replaced meanwhile.
    testWidgets('$where follows its task to a weaker runtime while it is open', (tester) async {
      final task = _running.beside;
      await _arrive(tester, _places[where]!, task);
      expect(_dialog, findsOneWidget, reason: id);
      expect(_said(tester, _dialog), isEmpty);
      World.backend.publish(_everyTask((each) => each == task ? _weaker : _ownOf(each)));
      await World.settle(tester);
      expect(_said(tester, _dialog).single, allOf(contains(_gate), contains(_egress)));
    });
  }

  // Harm: a question of a task the machine does not list is answered as one of a task that is protected in full.
  testWidgets('a task a question names that is not in the list reads as not known', (tester) async {
    const unlisted = 'porelo-checkout-unlisted';
    await _arrive(tester, _places['its question in Needs you']!, unlisted);
    expect(_row('question', unlisted), findsOneWidget);
    expect(
      _said(tester, _row('question', unlisted)).single,
      weakerProtectionWords(weaker: null, runtime: null, lacks: null),
    );
  });

  // Harm: a question that ran out forgets how its task was protected as soon as the task is removed.
  testWidgets('a question that ran out keeps its words once its task is removed', (tester) async {
    await _arrive(tester, _places['its question that ran out']!, _shell);
    World.backend.publish([
      for (final each in World.backend.tasksNow)
        if (each.name != _shell) each,
    ]);
    await World.settle(tester);
    expect(_row('ran out', _shell), findsOneWidget);
    expect(_said(tester, _row('ran out', _shell)).single, allOf(contains(_gate), contains(_egress)));
  });

  // Harm: a weaker task is replaced by one protected in full, and what the weaker one asked reads as asked by that one.
  testWidgets('a question that ran out keeps the words of the task that asked it', (tester) async {
    await _arrive(tester, _places['its question in Needs you']!, _shell);
    World.backend.publish(_everyTask((each) => _ordinary));
    await World.settle(tester);
    World.backend.asking.add(World.settled(World.blocked('api.example.test:443', task: _shell), 'timeout'));
    await World.settle(tester);
    expect(_said(tester, _row('ran out', _shell)).single, allOf(contains(_gate), contains(_egress)));
  });

  // Harm: the work of a task nobody knows anything of is judged as the work of one protected in full.
  for (final where in ['a trial it holds', 'a push it rejected']) {
    testWidgets('a task the machine does not list reads as not known in $where', (tester) async {
      await _arrive(tester, _places[where]!, _shell, gone: true);
      expect(
        _said(tester, _places[where]!.named(_shell)).single,
        weakerProtectionWords(weaker: null, runtime: null, lacks: null),
      );
    });
  }

  // Harm: a weaker task loses its mark the moment the person is told that it was removed.
  testWidgets('a removed task keeps its mark in what went with its project', (tester) async {
    final place = _places['the removal of its project']!;
    await _arrive(tester, place, _shell);
    await iAgreeToRemoveIt(tester);
    World.backend.publish(const []);
    await World.settle(tester);
    expect(find.text('What went'), findsOneWidget);
    expect(_said(tester, place.marked(_shell)).single, allOf(contains(_gate), contains(_egress)));
  });

  // Harm: a person answers from the notification and never learns that the task that asks lacks a protection.
  for (final (task, missing) in [(_running.weaker, true), (_running.beside, false)]) {
    testWidgets(
      'the notification of a question ${missing ? 'says the first' : 'claims no'} protection its task lacks',
      (tester) async {
        await _arrive(tester, _places['its question in Needs you']!, task);
        final body = World.notifier.raised.singleWhere((each) => each.id.startsWith('clearance/')).body;
        expect(body, contains(task));
        expect([
          for (final sentence in taskProtectionSentences.values)
            if (body.contains(sentence)) sentence,
        ], missing ? [_gate] : isEmpty);
      },
    );
  }

  // Harm: the last look at the tasks of a machine before Porelo goes shows a weaker one as any other.
  for (final (kind, machine) in [
    (
      'a machine',
      const Machine(
        name: 'elsewhere',
        socketPath: '/unused/elsewhere.sock',
        host: 'runner@elsewhere.example.org',
        remoteSocket: '/run/user/1000/porelo/porelod.sock',
      ),
    ),
    // Its account stands apart from its address.
    ('a Lima VM', Machine.lima(name: 'elsewhere', vm: 'elsewhere', hostKey: FakeLima.key, account: 'runner')),
  ]) {
    testWidgets('taking Porelo off $kind marks the weaker of the tasks that run there', (tester) async {
      if (machine.isLima) {
        final before = desk;
        desk = MacDesk({...Platform.environment, 'HOME': '/Users/alice', 'XDG_CACHE_HOME': '/Users/alice/.cache'});
        addTearDown(() => desk = before);
        // No Porelo in Lima's own account, or the window lists the VM under that one.
        World.lima =
            (FakeLima()
                  ..vms = {machine.vm: 'Running'}
                  ..withPorelo = {})
                .lima;
        addTearDown(() => World.lima = null);
      }
      await _start(tester);
      World.elsewhere.publish([_task(_running.weaker, _weaker), _task(_running.beside, _ordinary)]);
      await World.machines.add(machine);
      await World.settle(tester);
      World.startAsRoot = (command) async => EntryProcess(command)
        ..rawLine(
          takeOffAnswer(
            blocks: [
              for (final task in [_running.weaker, _running.beside])
                '{"kind":"task","account":"runner","name":"${_short(task)}"}',
            ].join(','),
          ),
        )
        ..end(0);
      await toTheMachinesPage(tester, 'elsewhere');
      await World.tapInView(tester, 'machine.takeDown');
      for (final task in [_running.weaker, _running.beside]) {
        expect(_in(_dialog, find.textContaining('task ${_short(task)}')), findsOneWidget);
      }
      expect(_said(tester, _dialog).single, allOf(contains(_gate), contains(_egress)));
    });
  }

  // Harm: a person merges the work of a task nobody could hold at a gate, as if it had passed one.
  testWidgets('a pull request is marked by the trailer of its commit alone', (tester) async {
    await _start(tester);
    World.elsewhere.theProjectsItHas = [
      Project.from(
        said(common.Project.fromJson, const {
          'name': 'foo',
          'file': '/srv/foo/project.yml',
          'repositories': [
            {'name': 'foo-1', 'own': true, 'upstream': 'http://127.0.0.1:3001/foo/foo-1.git', 'carriedHere': true},
          ],
        }),
      ),
    ];
    // What the machine lacks now says nothing of a pull request on its forge.
    _lacks(World.elsewhere, {'memory_limit'});
    await World.machines.add(_forgeHost);
    await World.settle(tester);
    await _toNeedsYou(tester);
    World.elsewhere.pullRequestWatches.single.answer([
      for (final (number, trailer) in [(1, 'Assisted-by: An Agent'), (2, 'Porelo-Gate: none')])
        HostPullRequest(
          repository: 'foo-1',
          number: number,
          title: 'Change $number',
          head: '$number' * 40,
          trailers: [trailer],
          state: 'open',
        ),
    ]);
    await World.settle(tester);
    Finder row(int number) => find.byKey(ValueKey('attention-row pull request elsewhere/foo/foo-1#$number'));
    for (final (number, words) in [(1, isEmpty), (2, everyElement(withoutGateWords))]) {
      expect(row(number), findsOneWidget);
      expect(_said(tester, row(number)), words, reason: 'the row of $number');
      await expandListRows(tester, within: row(number));
      await World.settle(tester);
      expect(_said(tester, row(number)), words, reason: 'the details of $number');
    }
    expect(_said(tester, row(2)), hasLength(2), reason: 'the sign of the row and the sentence of its details');
  });

  // Harm: on a machine that lacks everything the words leave no room for the console.
  testWidgets('every protection missing leaves the console its room in a small window', (tester) async {
    await _arrive(
      tester,
      _places['the bar of Running']!,
      _shell,
      missing: offersEverything.protections,
      weaker: {..._weaker, 'lacks': taskProtectionSentences.keys.toList()},
    );
    tester.view.physicalSize = const Size(390, 844);
    await World.settle(tester);
    final bar = find.byKey(const Key('running-protection'));
    expect(_said(tester, bar), isNotEmpty);
    expect(tester.getSize(bar).height, lessThan(100));
  });

  // Harm: the sign reads as switched off in one place and as a warning in all others.
  testWidgets('the sign in the bar of Running has the color it has in a tab', (tester) async {
    await _start(tester, missing: {'gate'});
    await _toRunning(tester);
    Color? of(Finder place) => tester.widget<Icon>(_in(place, find.byIcon(Icons.gpp_maybe_outlined)).first).color;
    final inTheBar = of(find.byKey(const Key('running-protection')));
    expect(inTheBar, isNotNull);
    expect(inTheBar, of(find.byKey(ValueKey<String>('running-tab ${World.machines.current.name}/$_shell'))));
  });

  // Harm: the emergency stop marks some of the tasks it names, and the others read as better protected.
  testWidgets('each task the emergency stop names has the sign, and the words stand once', (tester) async {
    await _start(tester, missing: {'gate'});
    await iAskToStopEverything(tester);
    final named = find.byWidgetPredicate(
      (widget) => switch (widget.key) {
        ValueKey<String>(:final value) => value.startsWith('would-stop '),
        _ => false,
      },
    );
    final dialog = find.byType(AlertDialog);
    expect(named, findsAtLeast(2));
    expect(_in(dialog, _signs), findsNWidgets(named.evaluate().length));
    expect(_in(dialog, _marks), findsOneWidget);
  });

  // Harm: a task is marked by the machine looked at last instead of its own.
  testWidgets('of two machines only the tasks of the one that lacks a protection are marked', (tester) async {
    await _start(tester);
    _lacks(World.elsewhere, {'gate'});
    await World.machines.add(_second);
    await World.settle(tester);
    final theirs = find.byKey(ValueKey<String>('tile ${_second.name} porelo-shared-shell'));
    await tester.ensureVisible(theirs);
    expect(_said(tester, theirs).single, allOf(contains(_gate), contains(_second.name)));
    expect(_said(tester, find.byKey(ValueKey<String>('tile ${World.machines.all.first.name} $_shell'))), isEmpty);

    await iAskToStopEverythingOnEveryMachine(tester);
    expect(_said(tester, find.byType(AlertDialog)).single, contains(_second.name));
  });
}
