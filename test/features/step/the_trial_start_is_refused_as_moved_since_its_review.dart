import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the trial start is refused as moved since its review
///
/// As `porelo task start` refuses a place that moved: its refusal's name on stderr, exit 69, nothing made.
Future<void> theTrialStartIsRefusedAsMovedSinceItsReview(WidgetTester tester) async {
  World.terminals.last
    ..prints('porelo: PlaceUnreadable: MovedSinceReview (migrate is at b7e21d4 now)\r\n')
    ..prints('nothing was created\r\n');
  // What it printed reaches the terminal before its end, as a pty's output does.
  await World.settle(tester);
  World.terminals.last.endsWith(69);
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('unlock-done')));
  await World.settle(tester);
}
