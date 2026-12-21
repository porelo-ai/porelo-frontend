import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/planning_details.dart';
import '../support/planning.dart';
import '../support/world.dart';

/// Usage: I hold planning story {id} over {state}
///
/// A waiting or closed state is entered through its box pinned at the top of its phase, `Reopen` through the box that
/// reopens a closed story; a working state through its heading.
Future<void> iHoldPlanningStoryOver(WidgetTester tester, String id, String state) =>
    holdPlanningStory(tester, id, state);

/// Holds the card of story [id] over [state]'s box, or over its heading where it has none or [heading] is set.
Future<void> holdPlanningStory(WidgetTester tester, String id, String state, {bool heading = false}) async {
  final source = planningElement('card $id');
  final box = planningElement(state == 'Reopen' ? 'box reopen' : 'box $state');
  final boxed = !heading && box.evaluate().isNotEmpty;
  // A working state's heading is where a card is dropped; the state's whole group is a sliver without a box.
  final target = boxed ? box : planningElement('drop $state');
  // Removing a card or target from the board makes these fail before the gesture.
  await revealPlanning(tester, target);
  await revealPlanning(tester, source);
  expect(source, findsOneWidget);
  expect(target, findsOneWidget);
  // Until a card is held over it, a heading names its state; a box says what it does instead.
  if (!boxed) expect(find.descendant(of: target, matching: find.text(state)), findsOneWidget);
  // A box stands pinned at the top of its column, which the card's own column brings into view; scrolling to it would
  // scroll the board as if it stood where its column's content starts.
  if (!boxed) {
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
  if (!boxed) {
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
  // A box is itself part of the pinned strip; a heading scrolled under the strip is covered by it.
  final over = boxed
      ? tester.getRect(target).intersect(tester.getRect(planningElement('board-scroll')))
      : _uncovered(tester, target);
  expect(over.width > 20 && over.height > 10, isTrue, reason: '$state is out of view beside the card $id');
  await planningDrag!.moveTo(over.center);
  await tester.pump();
}

/// The part of [element] the board shows, less what the boxes pinned at the top of its column cover.
Rect _uncovered(WidgetTester tester, Finder element) {
  var visible = tester.getRect(element).intersect(tester.getRect(planningElement('board-scroll')));
  final pinned = find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith('planning-boxes ');
  });
  for (final boxes in pinned.evaluate()) {
    final strip = tester.getRect(find.byWidget(boxes.widget));
    if (strip.overlaps(visible) && strip.bottom > visible.top) {
      visible = Rect.fromLTRB(visible.left, strip.bottom, visible.right, visible.bottom);
    }
  }
  return visible;
}
