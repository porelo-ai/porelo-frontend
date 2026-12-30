import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/egress.dart';
import 'package:porelo_frontend/src/ui/egress_view.dart';

import '../support/egress_machine.dart';

/// Harm: empty sections conceal a refusal, or hosts appear for an agent nobody chose.
void main() {
  Future<void> show(WidgetTester tester, Egress egress) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: egress,
            builder: (context, _) => EgressView(egress: egress, onClose: () {}),
          ),
        ),
      ),
    );
  }

  testWidgets('a refusal has no answer sections', (tester) async {
    final machine = EgressMachine()..refusal = const DaemonRefusal('Failed', {'message': 'No provider configured'});
    final egress = Egress();
    await egress.lookAt(machine, egressProject());
    await show(tester, egress);
    expect(find.textContaining('No provider configured'), findsOneWidget);
    expect(find.text('How to change it'), findsNothing);
    expect(find.byKey(const Key('egress-sets')), findsNothing);
    // Another agent may be answered, so the choice stays.
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
  });

  testWidgets('another agent is chosen, and the address of the one before goes', (tester) async {
    final egress = Egress();
    final machine = EgressMachine();
    await egress.lookAt(machine, egressProject());
    await show(tester, egress);
    final first = machine.installed.first.name;
    expect(find.text('$first.example.org'), findsOneWidget);
    final other = machine.installed.last;
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(other.label).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('${other.name}.example.org'), findsOneWidget);
    expect(find.text('$first.example.org'), findsNothing);
    expect(find.text('What ${other.label} itself needs'), findsOneWidget);
  });

  // Harm: a repository opens the network further than the project does, and nobody sees which address that is.
  testWidgets('an address only the repository names is marked, and the machine words stay to be read', (tester) async {
    final machine = EgressMachine()..installed = [egressAgent('claude')];
    final egress = Egress();
    await egress.lookAt(machine, egressProject(), repository: 'api');
    egress
      ..reachable = const [
        EgressHost(host: 'forge.example.org', origin: 'upstream'),
        EgressHost(host: 'packages.example.org', origin: 'set unknown-one'),
        EgressHost(host: 'own.example.org', origin: 'repository api'),
        EgressHost(host: 'later.example.org', origin: 'a source of a later version'),
      ]
      ..removed = const [RemovedSetting(key: 'egress.domains: x.example.org', by: 'porelo.yml')]
      ..locations = const ['/etc/groups'];
    await show(tester, egress);
    expect(find.text('own.example.org, named only here'), findsOneWidget);
    expect(find.text('forge.example.org, where its code comes from'), findsOneWidget);
    expect(find.text('packages.example.org, from unknown-one'), findsOneWidget);
    expect(find.text('later.example.org, from a source of a later version'), findsOneWidget);
    expect(find.textContaining('x.example.org  removed by porelo.yml'), findsOneWidget);
    expect(find.textContaining('egress'), findsOneWidget, reason: 'only the removed setting names it by its key');
    await tester.ensureVisible(find.byKey(const Key('egress-where-read')));
    await tester.tap(find.byKey(const Key('egress-where-read')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('own.example.org  (repository api)'), findsOneWidget);
    expect(find.text('/etc/groups'), findsOneWidget);
  });
}
