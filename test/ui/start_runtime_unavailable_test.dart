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
}
