import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/support/world.dart';

const _unavailable = Readiness(
  ready: false,
  outcome: StartOutcome('RUNTIME_UNAVAILABLE'),
  agent: 'an-agent',
  provider: 'a-provider',
  credential: '',
  detail: 'The project asks for gVisor, which is not installed here. Install it: porelo install gvisor',
);

void main() {
  // Harm: a start the machine refuses in any case is offered, or a person looks for a credential nobody misses.
  for (final mode in const [Mode.shell, Mode.agent, Mode.unattended]) {
    testWidgets('a runtime the machine lacks holds the start and says the reason alone, in $mode', (tester) async {
      tester.view.physicalSize = const Size(1400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final machine = FakeBackend(const <Task>[])..nextReadiness = _unavailable;
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting
        ..chooseAgent('an-agent')
        ..chooseMode(mode)
        ..callIt('work')
        ..ask('look at it');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StartWorkDialog(starting: starting, onStart: () => true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await World.toStartStep(tester, StartPage.task);
      expect(starting.refusedOutright, isTrue);
      expect(starting.ready, isFalse);
      expect(tester.widget<Text>(find.byKey(const Key('not-ready'))).data, _unavailable.detail);
      expect(find.byKey(const Key('not-ready-detail')), findsNothing, reason: 'the reason stands there once');
      expect(find.textContaining('authenticate'), findsNothing);
      expect(find.byKey(const Key('what-it-would-cost')), findsNothing);
    });
  }

  // Harm: what the machine refuses is hidden or turned around by a character nobody sees, or the command that mends it
  // is copied in part. A secret in an address reaches the screen.
  for (final outcome in const ['UPSTREAM_KEY_REFUSED', 'MEMORY_SHORT', 'RUNTIME_UNAVAILABLE']) {
    testWidgets('the words of a start refused as $outcome are written out, their lines and command whole', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final command =
          'porelo upstream key --project ${'a-long-name/' * 6000}shop --replace git@forge.example.org:acme/core.git';
      final machine = FakeBackend(const <Task>[])
        ..nextReadiness = Readiness(
          ready: false,
          outcome: StartOutcome(outcome),
          agent: 'an-agent',
          provider: 'a-provider',
          credential: '',
          detail:
              'refused${String.fromCharCode(0x202e)} here. Run\n$command ssh://git:s3cret@forge.example.org/a?token=s3cret',
        );
      final starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      starting
        ..chooseAgent('an-agent')
        ..callIt('work');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StartWorkDialog(starting: starting, onStart: () => true),
          ),
        ),
      );
      await World.settle(tester);
      await World.toStartStep(tester, StartPage.task);
      // A reason this window has no words of its own for stands in their place.
      final at = find.byKey(Key(outcome == 'RUNTIME_UNAVAILABLE' ? 'not-ready' : 'not-ready-detail'));
      final shown = switch (tester.widget(at)) {
        SelectableText(:final data) || Text(:final data) => data,
        _ => null,
      };
      expect(shown, 'refused\\u{202e} here. Run\n$command ssh://git@forge.example.org/a');
      // The line beside the buttons says it too.
      for (final each in tester.widgetList<RichText>(find.byType(RichText))) {
        final words = each.text.toPlainText();
        expect(words, isNot(anyOf(contains(String.fromCharCode(0x202e)), contains('s3cret'))));
      }
    });
  }
}
