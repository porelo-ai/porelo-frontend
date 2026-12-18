import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/planning_fake.dart';
import 'package:porelo_planning/src/plans.dart';

import 'world.dart';

/// An independently mutable snapshot, with the exact design story set.
///
/// ST291 waits in Backlog with all its issues there, as the planner derives an open story's state from its issues: the
/// scenarios that start its work or move it need a waiting story. [storyBuilt] puts the story under building instead,
/// its first two issues in Implementing, for the scenarios that move those issues.
Map<String, dynamic> planningFixture({bool storyBuilt = false}) {
  final board = mockPlanningBoard();
  // The Reworking rule names the agents a rework may run with, as a planner's project file gives them; the screen's
  // board names none, which leaves its Rework dialog nothing to send.
  for (final rule in planningMaps(board, 'work').where((rule) => rule['state'] == 'Reworking')) {
    rule['models'] = <String, dynamic>{'pi': 'z-ai/glm-5.3-flash'};
  }
  final story = planningMaps(board, 'stories').singleWhere((story) => story['id'] == 'ST291');
  story['state'] = storyBuilt ? 'Implementing' : 'Backlog';
  for (final issue in planningMaps(story, 'issues').where((issue) => {'B540', 'B541'}.contains(issue['id']))) {
    issue['state'] = storyBuilt ? 'Implementing' : 'Backlog';
  }
  return board;
}

/// Puts the story [id] of [board] and every issue of it in [state], as the planner serves a story that stands where
/// all its issues do.
void planningStoryStands(Map<String, dynamic> board, String id, String state) {
  final story = planningMaps(board, 'stories').singleWhere((story) => story['id'] == id);
  story['state'] = state;
  for (final issue in planningMaps(story, 'issues')) {
    issue['state'] = state;
  }
}

/// The planning one machine serves: the screen's stand-in, which also warns of a story's running work before a move
/// and, once the move is confirmed, stops that run and names its tasks at work, as the planner does.
class WindowPlanningSource extends MockPlanningSource {
  /// Takes the machine's name.
  WindowPlanningSource(super.label);

  final _givenWork = <String, Map<String, Map<String, dynamic>>>{};
  final _givenIssueWork = <String, Map<String, Map<String, dynamic>>>{};

  /// Answers [work] as the recorded run of [story] of [project] from now on, beside the board and never on it: to an
  /// event `work`, sent at once where a window follows the project, and to a read of the story's work.
  void giveStoryWork(String project, String story, Map<String, dynamic> work) {
    (_givenWork[project] ??= {})[story] = work;
    if (watchWork(project).value == null) return;
    pushWork(project, {
      'stories': [
        {'story': story, 'work': work},
      ],
    });
  }

  /// Answers the facts [work] names as the work of [issue] of [project] from now on, beside the board and never on it:
  /// to an event `work`, sent at once where a window follows the project, and to a read of the issue's work; a fact
  /// given before and not named stays.
  void giveIssueWork(String project, String issue, Map<String, dynamic> work) {
    final given = ((_givenIssueWork[project] ??= {})[issue] ??= {})..addAll(work);
    if (watchWork(project).value == null) return;
    // The planner sends an issue's whole work each time, so the facts its board item keeps go with the ones given.
    final item = [
      for (final story in planningMaps(board(project), 'stories'))
        if (story['issues'] is List) ...planningMaps(story, 'issues'),
      if (board(project)['issues'] is List) ...planningMaps(board(project), 'issues'),
    ].where((each) => each['id'] == issue).firstOrNull;
    pushWork(project, {
      'issues': [
        ?mockIssueWork({...?item, 'id': issue, ...given}),
      ],
    });
  }

  /// The recorded run of [story] of [project] as the planner answers it now, or null where it has none.
  Map<String, dynamic>? storyWorkOf(String project, String story) =>
      planningMaps(
            _withRuns(project, board(project)),
            'stories',
          ).where((each) => each['id'] == story).firstOrNull?['work']
          as Map<String, dynamic>?;

  /// [board] in the form the stand-in decides about runs in: a copy with the runs given here on its items.
  Map<String, dynamic> _withRuns(String project, Map<String, dynamic> board) {
    final (stories, issues) = (_givenWork[project], _givenIssueWork[project]);
    if (stories == null && issues == null) return board;
    List<Map<String, dynamic>> joined(Object? listed) => [
      for (final issue in (listed as List).cast<Map<String, dynamic>>()) {...issue, ...?issues?[issue['id']]},
    ];
    return {
      ...board,
      'stories': [
        for (final story in planningMaps(board, 'stories'))
          {...story, if (story['issues'] is List) 'issues': joined(story['issues']), 'work': ?stories?[story['id']]},
      ],
      if (board['issues'] is List) 'issues': joined(board['issues']),
    };
  }

  @override
  WorkRead workTold(String project, Map<String, dynamic> board) => super.workTold(project, _withRuns(project, board));

  /// The stand-in's decisions on the runs given here. What it decides it keeps and tells itself, so the runs given
  /// before end with it.
  @override
  MockStoryWork get work => _work;
  late final MockStoryWork _work = _GivenStoryWork(board, (project) => _withRuns(project, board(project)), (
    project,
    decided,
  ) {
    _givenWork.remove(project);
    _givenIssueWork.remove(project);
    push(project, decided);
  });

  /// What the planner's list of projects counts for each project, as GET /projects answers it without a board:
  /// the items asking the person and the runs at work; a project without an entry has no count known.
  final Map<String, int> needsYouOf = {};
  final Map<String, int> atWorkOf = {};

  /// The change streams open now, by project: an open stream is what makes the planner load and poll a project.
  final Map<String, int> following = {};

  /// How often a change stream of each project was opened, the first one included.
  final Map<String, int> opened = {};

  /// The projects at least one change stream follows now.
  Set<String> get followed => {
    for (final entry in following.entries)
      if (entry.value > 0) entry.key,
  };

  @override
  Stream<BoardSnapshot> watchStories(String project) {
    final inner = super.watchStories(project);
    StreamSubscription<BoardSnapshot>? listened;
    late final StreamController<BoardSnapshot> outer;
    outer = StreamController<BoardSnapshot>(
      onListen: () {
        following.update(project, (open) => open + 1, ifAbsent: () => 1);
        opened.update(project, (times) => times + 1, ifAbsent: () => 1);
        listened = inner.listen(outer.add, onError: outer.addError, onDone: outer.close);
      },
      onCancel: () {
        following.update(project, (open) => open - 1);
        return listened?.cancel();
      },
    );
    return outer.stream;
  }

  /// Each discussion the planner was asked for, by the agent and model the person chose, in order; the planner starts
  /// the task itself.
  final List<({String? agent, String? model})> discussionsAsked = [];

  @override
  Future<PlanningDiscussion> discussIdea(
    String project,
    String idea, {
    String? agent,
    String? model,
    String? requestKey,
  }) async {
    discussionsAsked.add((agent: agent, model: model));
    final discussion = await super.discussIdea(project, idea, agent: agent, model: model, requestKey: requestKey);
    final offer = discussion.start.offer;
    // Read as the screen reads the planner's answer, so a start the planner could not send is refused here too.
    final start = switch ((discussionRefusal, discussionWaits)) {
      (final (String, String) refusal?, _) => {
        'offer': offer,
        'key': offer,
        'state': PlanningStartState.refused.name,
        'refusal': {'name': refusal.$1, 'parameters': <String, String>{}, 'detail': refusal.$2},
      },
      (_, final waits?) => {
        'offer': offer,
        'key': offer,
        'state': PlanningStartState.waiting.name,
        'waitsOn': waits.name,
      },
      _ => null,
    };
    return start == null ? discussion : PlanningDiscussion(discussion.task, PlanningStartedTask.from(start));
  }

  /// The name and words Porelo refuses every discussion's start with from now on, as the planner answers it; checked
  /// before [discussionWaits]; null leaves the start as the planner's stand-in answers it.
  (String, String)? discussionRefusal;

  /// What every discussion's start waits for in Porelo from now on, as the planner answers it, asking again by
  /// itself; null leaves the start as the planner's stand-in answers it.
  PlanningStartWait? discussionWaits;

  /// Stops the task of a container on the machine, as the planner stops a task through Porelo itself; null leaves the
  /// machine's tasks as they are.
  void Function(String container)? stopsContainer;

  @override
  Future<StoryWorkStatus> stopStoryWork(String project, String story, {String? run}) async {
    if (storyWorkOf(project, story) case final work?) {
      for (final task in _atWork(work)) {
        stopsContainer?.call(task['containerId'] as String);
      }
    }
    return super.stopStoryWork(project, story, run: run);
  }

  /// Each run a confirmed save stopped, as the save named it.
  final List<Map<String, dynamic>> stopped = [];

  /// Each resend and drop of a held save this planner was asked for, as `resend <save>` or `drop <save>`, in order.
  final List<String> heldSaveCalls = [];

  /// What the planner refuses the next resend of a held save with, keeping the save; null where it resends it.
  PlanningRefusal? resendRefusal;

  /// The items each save the planner queued moves, by the save, in the order queued.
  final Map<String, Set<String>> _itemsQueued = {};

  /// The save last seen held for a change to each item, by the item.
  final Map<String, String> _heldFor = {};

  /// The oldest save queued for a move of [item] that the planner has not ended yet; fails where there is none.
  String queuedSaveOf(String item) {
    final queued = queuedSaves.where((save) => _itemsQueued[save]?.contains(item) ?? false);
    if (queued.isEmpty) fail('no save of $item waits in the planner; queued: $queuedSaves');
    return queued.first;
  }

  /// The id of the save the planner last held for a change to [item]: a queued save of it now on a board's held
  /// saves, else the last one seen there or put there by [holdSave], kept once it is resent or dropped; fails where
  /// none was held.
  String heldSaveIdOf(String item) {
    for (final board in boards.values) {
      for (final save in (board['heldSaves'] as List? ?? const <Object>[]).cast<Map<String, dynamic>>()) {
        final id = save['id'] as String;
        if (_itemsQueued[id]?.contains(item) ?? false) _heldFor[item] = id;
      }
    }
    return _heldFor[item] ?? fail('the planner held no save of $item');
  }

  /// Keeps [save] held on [project]'s board, as the planner's outbox keeps a group it could not write, and tells the
  /// screen with a new board. A save whose details a queued save cannot carry (its commands, tries and the forge's
  /// answer) is put here whole, beside those the stand-in ends held itself. A save that changes no item, such as a
  /// create, is named [as] by the steps.
  void holdSave(String project, Map<String, dynamic> save, {String? as}) {
    for (final change in (save['changes'] as List? ?? const <Object>[]).cast<Map<String, dynamic>>()) {
      _heldFor[change['target'] as String] = save['id'] as String;
    }
    if (as != null) _heldFor[as] = save['id'] as String;
    final next = Map<String, dynamic>.of(board(project));
    next['heldSaves'] = [...?(next['heldSaves'] as List?), save];
    next['revision'] = '${next['revision']}:held';
    push(project, next);
  }

  /// Answers [project]'s board without the held save [id], as the planner does once the tracker holds what the save
  /// would write, and tells the screen with a new board.
  void settleSave(String project, String id) {
    final next = Map<String, dynamic>.of(board(project));
    next['heldSaves'] = [
      for (final save in (next['heldSaves'] as List?) ?? const <Object>[])
        if ((save as Map)['id'] != id) save,
    ];
    next['revision'] = '${next['revision']}:settled';
    push(project, next);
  }

  /// Renames the story [id] of [project] as another window does, so the planner holds it at a version other than the
  /// one the board shows; no watch tells the screen.
  void changeElsewhere(String project, String id) {
    final next = jsonDecode(jsonEncode(boards[project])) as Map<String, dynamic>;
    final story = planningMaps(next, 'stories').firstWhere((story) => story['id'] == id);
    story['title'] = '${story['title']} (renamed elsewhere)';
    boards[project] = next;
  }

  /// Puts a story [id] on [project]'s board whose page is [link], shaped as the board's first story, and tells the
  /// screen with a new board.
  void addStory(String project, String id, String link) {
    final next = Map<String, dynamic>.of(board(project));
    final stories = [...(next['stories'] as List)].cast<Map<String, dynamic>>();
    stories.add({...stories.first, 'id': id, 'title': 'A story of its own', 'link': link, 'issues': <Object>[]});
    next['stories'] = stories;
    next['revision'] = '${next['revision']}:story';
    push(project, next);
  }

  /// Takes [save], one [holdSave] put there, off [project]'s board, as the outbox does once the group is written or
  /// dropped, with a new revision.
  String _release(String project, String save) {
    final next = Map<String, dynamic>.of(board(project));
    final held = [...?(next['heldSaves'] as List?)].cast<Map<String, dynamic>>();
    if (!held.any((each) => each['id'] == save)) throw mockRefusal('NoSuchSave', {'save': save});
    next['heldSaves'] = [
      for (final each in held)
        if (each['id'] != save) each,
    ];
    next['revision'] = '${next['revision']}:released';
    push(project, next);
    return next['revision'] as String;
  }

  /// A save the stand-in queued itself is queued again under its id, as the stand-in does; one [holdSave] put on the
  /// board leaves it.
  @override
  Future<String> resendSave(String project, String save) async {
    heldSaveCalls.add('resend $save');
    if (resendRefusal case final refusal?) throw refusal;
    if (_itemsQueued.containsKey(save)) return super.resendSave(project, save);
    return _release(project, save);
  }

  /// A save the stand-in queued itself leaves its held saves, as the stand-in drops it; one [holdSave] put on the
  /// board leaves it too.
  @override
  Future<void> dropSave(String project, String save) async {
    heldSaveCalls.add('drop $save');
    if (_itemsQueued.containsKey(save)) return super.dropSave(project, save);
    _release(project, save);
  }

  @override
  Future<MovePreview> previewMoves(String project, List<BoardMove> moves) async {
    final preview = await super.previewMoves(project, moves);
    final running = [
      for (final MapEntry(key: story, value: work) in _running(project, moves).entries)
        MoveWarning.from({
          'kind': MoveWarning.runningWork,
          'item': story,
          'run': work['run'],
          'tasks': [for (final task in _atWork(work)) task['task']],
        }),
    ];
    return MovePreview(
      revision: preview.revision,
      digest: preview.digest,
      targets: preview.targets,
      issues: preview.issues,
      warnings: [...preview.warnings, ...running],
    );
  }

  @override
  Future<SaveQueued> saveMoves(
    String project,
    List<BoardMove> moves,
    Map<String, String> seen, {
    required String digest,
    bool confirm = false,
    String? requestKey,
  }) async {
    final running = _running(project, moves);
    if (running.isNotEmpty && !confirm) {
      throw mockRefusal('org.fuin.porelo.Tasks1.WorkRunning', {
        'story': running.keys.first,
        'detail': 'Work is running; a move that stops it must be confirmed.',
      });
    }
    final reply = await super.saveMoves(project, moves, seen, digest: digest, confirm: confirm, requestKey: requestKey);
    // A save that changes nothing names no save and queues nothing to remember.
    if (reply.save case final save?) _itemsQueued[save] = {for (final move in moves) move.id};
    if (running.isEmpty) return reply;
    final named = [
      for (final MapEntry(key: story, value: work) in running.entries)
        {
          'story': story,
          'run': work['run'],
          'tasks': [
            for (final task in _atWork(work)) {'task': task['task'], 'containerId': task['containerId']},
          ],
        },
    ];
    // Each run stops, as the planner stops the runs once the confirmed save is queued.
    for (final MapEntry(key: story, value: work) in running.entries) {
      giveStoryWork(project, story, stoppedWork(work));
    }
    for (final run in named) {
      for (final task in (run['tasks'] as List).cast<Map<String, dynamic>>()) {
        stopsContainer?.call(task['containerId'] as String);
      }
    }
    stopped.addAll(named);
    return SaveQueued.from({
      'save': reply.save,
      'items': [
        for (final item in reply.items) {'id': item.id, 'state': 'QUEUED'},
      ],
      'stopped': named,
    });
  }

  /// The run at work of each story [moves] moves, by story.
  Map<String, Map<String, dynamic>> _running(String project, List<BoardMove> moves) {
    final ids = {
      for (final move in moves)
        if (move is StoryMove) move.story,
    };
    return {
      for (final story in ids)
        if (storyWorkOf(project, story) case final work? when work['atWork'] == true && _atWork(work).isNotEmpty)
          story: work,
    };
  }

  static List<Map<String, dynamic>> _atWork(Map<String, dynamic> work) => [
    for (final task in (work['tasks'] as List? ?? const []).cast<Map<String, dynamic>>())
      if (task['atWork'] == true) task,
  ];
}

/// The stand-in's decisions about runs, taken on a board joined with the runs a scenario gave beside it.
class _GivenStoryWork extends MockStoryWork {
  _GivenStoryWork(this._shown, super.boardFor, super.changed);

  /// The board as the screen is shown it, without the runs given.
  final Map<String, dynamic> Function(String project) _shown;

  /// The versions a decision saw are of the board shown; each that still stands there is named as the joined board
  /// has it, so only an item that changed is refused as changed.
  @override
  Map<String, dynamic> call(String method, Map<String, dynamic> parameters) {
    final seen = parameters['seen'];
    final project = parameters['project'];
    if (seen is! Map || project is! String) return super.call(method, parameters);
    final (shown, joined) = (mockItemVersions(_shown(project)), mockItemVersions(boardFor(project)));
    return super.call(method, {
      ...parameters,
      'seen': {for (final MapEntry(:key, :value) in seen.entries) key: shown[key] == value ? joined[key] : value},
    });
  }
}

/// [work] as the planner answers it once its tasks have stopped.
Map<String, dynamic> stoppedWork(Map<String, dynamic> work) => {
  ...work,
  'atWork': false,
  'tasks': [
    for (final task in (work['tasks'] as List? ?? const []).cast<Map<String, dynamic>>()) {...task, 'atWork': false},
  ],
};

/// Pushes one complete answer for the scenario's known project.
Future<void> pushPlanning(WidgetTester tester, Map<String, dynamic> snapshot) async {
  World.planning.push('checkout', snapshot);
  await World.settle(tester);
}

/// The list of maps held by a snapshot.
List<Map<String, dynamic>> planningMaps(Map<String, dynamic> board, String field) =>
    (board[field] as List<dynamic>).cast<Map<String, dynamic>>();

/// A named planning element, required to exist before reading it.
Finder planningElement(String key) => find.byKey(Key('planning-$key'));

/// Opens the board's search, which the screen shows only once its search button is pressed.
Future<void> openPlanningSearch(WidgetTester tester) async {
  if (planningElement('search').evaluate().isNotEmpty) return;
  final open = planningElement('search-open');
  await tester.ensureVisible(open);
  await tester.tap(open);
  await World.settle(tester);
  expect(planningElement('search'), findsOneWidget);
}

/// The plain text below one known planning element.
String planningText(WidgetTester tester, Finder finder) {
  expect(finder, findsOneWidget);
  return tester
      .widgetList<Text>(find.descendant(of: finder, matching: find.byType(Text), matchRoot: true))
      .map((text) => text.data ?? '')
      .join(' ');
}

/// The pointer held over a planning drop target until a scenario releases it.
TestGesture? planningDrag;
