import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/planning_details.dart';
import '../support/planning.dart';
import '../support/world.dart';

/// Usage: I hold planning story {id} over {state}
///
/// A state is entered through its box pinned at the top of its phase, `Reopen` through the box that reopens a closed
/// story.
Future<void> iHoldPlanningStoryOver(WidgetTester tester, String id, String state) =>
    holdPlanningStory(tester, id, state);

/// Holds the card of story [id] over [state]'s box, or over its heading where [heading] is set.
Future<void> holdPlanningStory(WidgetTester tester, String id, String state, {bool heading = false}) async {
  final source = planningElement('card $id');
  final target = heading ? planningHeading(state) : planningBox(state);
  // Removing a card or target from the board makes these fail before the gesture.
  await revealPlanning(tester, target);
  await revealPlanning(tester, source);
  expect(source, findsOneWidget);
  expect(target, findsOneWidget);
  // A heading names its state; a box says what it does instead.
  if (heading) expect(find.descendant(of: target, matching: find.text(state)), findsOneWidget);
  // A box stands pinned at the top of its column: scrolling to it would scroll the column as if the box stood where
  // its content starts.
  if (heading) {
    await Scrollable.ensureVisible(
      target.evaluate().single,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  }
  await Scrollable.ensureVisible(
    source.evaluate().single,
    alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
  );
  // A tall card kept visible at the end pushes a heading above it out of the column, which then no longer builds it:
  // the heading is brought back to the top, the card's own top beneath it.
  if (heading) {
    await tester.pump();
    final view = tester.getRect(planningElement('board-scroll'));
    if (target.evaluate().isEmpty || tester.getRect(target).bottom <= view.top) {
      await revealPlanning(tester, target);
      await Scrollable.ensureVisible(
        target.evaluate().single,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
      await tester.pump();
    }
  }
  // Keeping a card visible at the end leaves one in a column left of the view there, as after a reopen into the
  // first phase, so the board is scrolled sideways to its column.
  final board = tester.state<ScrollableState>(
    find.descendant(of: planningElement('board-scroll'), matching: find.byType(Scrollable)).first,
  );
  final view = tester.getRect(planningElement('board-scroll'));
  final card = tester.getRect(source);
  final sideways = card.left < view.left
      ? card.left - view.left
      : card.right > view.right
      ? card.right - view.right
      : 0.0;
  if (sideways != 0) {
    board.position.jumpTo(
      (board.position.pixels + sideways).clamp(board.position.minScrollExtent, board.position.maxScrollExtent),
    );
  }
  await World.settle(tester);
  addTearDown(() async {
    final held = planningDrag;
    planningDrag = null;
    await held?.cancel();
  });
  // Once a move is staged, the pending list shortens the board, so the grip is the card's visible part.
  final visible = _uncovered(tester, source);
  // A card and a target too far apart for one view would put the grip on whatever card stands there instead.
  expect(visible.width > 40 && visible.height > 40, isTrue, reason: 'the card $id is out of view beside $state');
  planningDrag = await tester.startGesture(visible.topLeft + const Offset(20, 20));
  await planningDrag!.moveBy(const Offset(0, -20));
  await tester.pump();
  if (!heading) await _turnBoardTo(tester, target);
  // A box is itself part of the pinned strip; a heading scrolled under the strip is covered by it.
  final over = !heading
      ? tester.getRect(target).intersect(tester.getRect(planningElement('board-scroll')))
      : _uncovered(tester, target);
  expect(over.width > 20 && over.height > 10, isTrue, reason: '$state is out of view beside the card $id');
  await planningDrag!.moveTo(over.center);
  await tester.pump();
}

/// Turns the mouse wheel sideways while a card is held, until [box] is in the board's view: its column can
/// be too far from the card's for one view, as Reopen's is from a closed story.
Future<void> _turnBoardTo(WidgetTester tester, Finder box) async {
  final view = tester.getRect(planningElement('board-scroll'));
  final rect = tester.getRect(box);
  final sideways = rect.left < view.left
      ? rect.left - view.left
      : rect.right > view.right
      ? rect.right - view.right
      : 0.0;
  if (sideways == 0) return;
  final wheel = TestPointer(tester.nextPointer, PointerDeviceKind.mouse);
  await tester.sendEventToBinding(wheel.hover(view.center));
  await tester.sendEventToBinding(wheel.scroll(Offset(sideways, 0)));
  await tester.pump();
}

/// The part of [element] the board shows, less what the boxes pinned at the top of its column cover.
Rect _uncovered(WidgetTester tester, Finder element) {
  var visible = tester.getRect(element).intersect(tester.getRect(planningElement('board-scroll')));
  for (final strip in planningPinned(tester)) {
    if (strip.overlaps(visible) && strip.bottom > visible.top) {
      visible = Rect.fromLTRB(visible.left, strip.bottom, visible.right, visible.bottom);
    }
  }
  return visible;
}
