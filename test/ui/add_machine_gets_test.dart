import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/setup.dart' show OperatingSystem;
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/ui/add_machine_gets.dart';

/// The step *What it gets* of *Add a machine*.
void main() {
  Future<AddMachine> show(WidgetTester tester, OperatingSystem system, {MachineUse use = MachineUse.ownServer}) async {
    final adding = AddMachine()
      ..use = use
      ..system = system;
    addTearDown(adding.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: adding,
              builder: (context, _) => Column(children: getsPage(context, adding)),
            ),
          ),
        ),
      ),
    );
    return adding;
  }

  const ubuntu = OperatingSystem(id: 'ubuntu', version: '26.04', name: 'Ubuntu 26.04', processor: 'x86_64');
  const debian = OperatingSystem(id: 'debian', version: '13', name: 'Debian 13', processor: 'x86_64');
  CheckboxListTile part(WidgetTester tester, String name) =>
      tester.widget<CheckboxListTile>(find.byKey(Key('setup-part $name')));

  // Harm: a person who cannot see why a part is not to be had, or can tick it all the same.
  testWidgets('on Debian the parts that need Ubuntu are gray and say why', (tester) async {
    await show(tester, debian);
    for (final name in ['chat', 'forge', 'vms']) {
      expect(part(tester, name).onChanged, isNull, reason: name);
    }
    expect(find.text('Not possible here: it needs Ubuntu 26.04, and this machine runs Debian 13.'), findsNWidgets(3));
    expect(part(tester, 'gvisor').onChanged, isNotNull);
  });

  testWidgets('an agent has to be chosen, and the one ticked is wanted', (tester) async {
    final adding = await show(tester, ubuntu);
    expect(adding.whyNotGets, 'Choose at least one agent.');
    expect(find.text('Another agent. You need an account with its provider.'), findsNWidgets(4));
    await tester.tap(find.byKey(const Key('setup-agent porelo-agent-claude')));
    await tester.pump();
    expect((adding.whyNotGets, adding.wantedAgents.single), (null, 'porelo-agent-claude'));
  });

  // Harm: somebody who sets up a chat for several people that only the first can use.
  testWidgets('for several people without an organization the chat and the forge say who can use them', (tester) async {
    final adding = await show(tester, ubuntu);
    await tester.tap(find.byKey(const Key('setup-more-parts')));
    await tester.pump();
    expect(find.textContaining('only the first person'), findsNothing);
    adding.peopleTyped = '2';
    await tester.pump();
    expect(
      find.textContaining('Without an organization only the first person, who sets the server up, can use it.'),
      findsNWidgets(2),
    );
    expect(part(tester, 'chat').value, isFalse);
  });

  testWidgets('for an organization they do not, and the chat is proposed', (tester) async {
    await show(tester, ubuntu, use: MachineUse.organization);
    expect(find.textContaining('only the first person'), findsNothing);
    expect(part(tester, 'chat').value, isTrue);
  });
}
