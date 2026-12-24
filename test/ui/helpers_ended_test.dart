import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';
import '../support/real_letters.dart';

void main() {
  for (final width in const <double>[1280, 390]) {
    // Harm: the work runs on without its gate, and its row, which is what a person looks at, says nothing of it.
    testWidgets('the row of a task whose helpers ended for memory names them whole: $width', (tester) async {
      await loadRealLetters();
      await World.startBackend(const <Task>[
        Task(
          name: 'porelo-checkout-big',
          task: 'big',
          project: 'checkout',
          securityClass: 'guarded',
          state: 'Up 4 minutes',
          running: true,
          helpers: 3,
          mode: Mode.unattended,
          activity: Activity.working,
          since: '2026-11-10T08:00:00Z',
          helpersEnded: <HelperEnded>[HelperEnded('gate', 'person_memory_limit'), HelperEnded('mcp', 'memory')],
        ),
      ]);
      await World.startApp(tester);
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      World.shell.goTo(Section.work);
      await World.settle(tester);

      final said = find.byKey(const Key('tile-helpers-ended'));
      expect(tester.widget<Text>(said).data, 'Memory ended its gate and the helper that serves its MCP tools.');
      expect(
        tester
            .renderObject<RenderParagraph>(find.descendant(of: said, matching: find.byType(RichText)))
            .didExceedMaxLines,
        isFalse,
      );

      World.fleet
        ..selectProject('checkout')
        ..selectTask('porelo-checkout-big');
      tester.view.physicalSize = Size(width, 3000);
      await World.settle(tester);
      World.shell.openDetail();
      await World.settle(tester);
      expect(
        find.textContaining('Without it, nothing can be pushed.', skipOffstage: false),
        findsOneWidget,
        reason: 'its page says what does not work, beside how many helpers are alive',
      );
    });
  }
}
