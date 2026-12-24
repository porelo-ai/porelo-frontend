import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';
import '../support/real_letters.dart';

void main() {
  for (final width in const <double>[1280, 390]) {
    // Harm: the row ends before the limit's figure or the machine, and the person raises the limit of another one.
    testWidgets('the row of an end by memory is drawn to its last word: $width', (tester) async {
      await loadRealLetters();
      await World.startBackend(const <Task>[
        Task(
          name: 'porelo-checkout-big',
          task: 'big',
          project: 'checkout',
          securityClass: 'guarded',
          state: 'Up 4 minutes',
          running: true,
          helpers: 0,
          mode: Mode.unattended,
          activity: Activity.ended,
          since: '2026-11-10T08:00:00Z',
          agentEnded: AgentEnded(
            at: '2026-11-10T09:00:00Z',
            finished: false,
            error: 'its memory limit of 8g was reached',
            source: 'porelo',
          ),
          endedBy: 'memory_limit',
        ),
      ]);
      await World.startApp(tester);
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      World.shell.goTo(Section.attention);
      await World.settle(tester);

      final said = find.textContaining(RegExp(r'limit of 8g.* · on ', dotAll: true));
      expect(said, findsOneWidget);
      expect(tester.renderObject<RenderParagraph>(said).didExceedMaxLines, isFalse, reason: 'cut before its end');
    });
  }
}
