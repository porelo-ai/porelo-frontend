// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/shell_rail.dart';
import 'package:porelo_frontend/src/ui/work_page.dart';
import 'package:porelo_planning/src/board.dart';
import 'package:porelo_planning/src/plans.dart' show RunsOfBoard;

import '../features/support/world.dart';
import '../support/said.dart';

Future<WorkView> _queuedPlanning(WidgetTester tester) async {
  await World.startBackend(World.work);
  World.backend.theProjectsItHas = [
    Project.from(said(contract.Project.fromJson, {'name': 'checkout'})),
  ];
  World.planning.boards['checkout'] = {
    'states': [
      {'name': 'Ready', 'kind': 'WAITING'},
      {'name': 'Done', 'kind': 'CLOSED'},
    ],
    'phases': [
      {
        'name': 'Work',
        'states': ['Ready', 'Done'],
      },
    ],
    'stories': [
      // A closed story, reopened by the move: an open one follows its issues and is moved only to close it.
      {
        'id': 'StoryOne',
        'sortKey': 'StoryOne',
        'shortName': 'StoryOne',
        'title': 'A queued story',
        'state': 'Done',
        'issues': <Map<String, dynamic>>[],
      },
    ],
    'revision': 'initial',
    'pendingSaves': <Map<String, dynamic>>[],
  };
  // The planner answers the move as queued and writes it later, whether the window shows Planning or not.
  World.planning.queueMoves = true;
  await World.startApp(tester);
  final work = tester.widget<WorkPage>(find.byType(WorkPage)).view;
  World.openBoard();
  await World.settle(tester);
  final board = tester.widget<BoardPages>(find.byType(BoardPages)).boards.selected!;
  unawaited(board.move('StoryOne', 'Ready'));
  await World.settle(tester);
  expect(World.planning.queuedSaves, hasLength(1), reason: 'the move waits in the planner');
  return work;
}

void main() {
  // Harm: a move the planner holds keeps the person on Planning, or leaving keeps the work filter it should clear.
  testWidgets('rail navigation over a queued move leaves at once and clears the work filter', (tester) async {
    final work = await _queuedPlanning(tester);
    work.search.text = 'keep-this-filter';
    final rail = tester.widget<ShellRail>(find.byType(ShellRail));
    rail.onGo(Section.work);
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(WorkPage), findsOneWidget);
    expect(work.search.text, isEmpty);
    expect(World.planning.queuedSaves, hasLength(1));
  });

  // Harm: opening a task from Planning waits on a move the planner holds, or loses the requested detail.
  testWidgets('opening planning work over a queued move changes selection and opens detail at once', (tester) async {
    await _queuedPlanning(tester);
    final view = tester.widget<BoardPages>(find.byType(BoardPages));
    final board = view.boards.selected!;
    board.runs.taskChanges!.open(board, 'porelo-checkout-migrate');
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(World.shell.section, Section.work);
    expect(World.shell.detailOpen, isTrue);
    expect(World.machines.fleet.selectedTask!.name, 'porelo-checkout-migrate');
    expect(World.planning.queuedSaves, hasLength(1));
  });

  // Harm: a finder selection waits on a move the planner holds, or loses its highlighted command.
  testWidgets('a finder navigation over a queued move opens and highlights the selected command at once', (
    tester,
  ) async {
    await _queuedPlanning(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('command-query')), 'Stop everything on this machine');
    await World.settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Stop everything on this machine'));
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(BoardPages), findsNothing);
    final highlighted = find.byKey(const Key('highlighted'));
    expect(highlighted, findsOneWidget);
    expect(find.descendant(of: highlighted, matching: find.text('Stop everything…')), findsOneWidget);
  });
}
