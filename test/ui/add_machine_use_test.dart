import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/setup.dart' show OperatingSystem;
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/ui/add_machine_use.dart';

/// The step *Its use* of *Add a machine*.
void main() {
  const ubuntu = OperatingSystem(id: 'ubuntu', version: '26.04', name: 'Ubuntu 26.04', processor: 'x86_64');
  const debian = OperatingSystem(id: 'debian', version: '13', name: 'Debian 13', processor: 'x86_64');
  const people = Key('machine-people');

  Future<AddMachine> show(WidgetTester tester, OperatingSystem system, {OrganizationHere? organization}) async {
    final adding = AddMachine()
      ..system = system
      ..organization = organization;
    addTearDown(adding.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: adding,
              builder: (context, _) => Column(children: usePage(context, adding)),
            ),
          ),
        ),
      ),
    );
    return adding;
  }

  Future<void> choose(WidgetTester tester, MachineUse use) async {
    await tester.tap(find.byKey(Key('machine-use ${use.name}')));
    await tester.pump();
  }

  // Harm: a number asked for that has no effect, or memory shared out on a machine somebody works on.
  testWidgets('the number of people is asked on a server with Ubuntu 26.04 alone', (tester) async {
    final adding = await show(tester, ubuntu);
    expect((find.byKey(people).evaluate().length, adding.people), (1, 1));
    for (final refused in ['', '0', '-1', '1.5', 'two']) {
      await tester.enterText(find.byKey(people), refused);
      expect((adding.people, adding.whyNotUse), (null, 'Give the number of people, 1 or more.'), reason: refused);
    }
    await tester.enterText(find.byKey(people), '5');
    expect((adding.people, adding.whyNotUse), (5, null));
    await choose(tester, MachineUse.workedOn);
    expect(find.byKey(people), findsNothing);
    expect((adding.people, adding.whyNotUse), (null, null));
  });

  testWidgets('on Debian it is not asked, and a server for an organization is refused with the reason', (tester) async {
    final adding = await show(
      tester,
      debian,
      organization: const OrganizationHere(name: 'Example Orchard', machines: ['orchard']),
    );
    expect(find.byKey(people), findsNothing);
    expect(adding.whyNotUse, isNull);
    await choose(tester, MachineUse.organization);
    adding.organizationMachine = 'orchard';
    expect(adding.whyNotUse, 'A server for an organization needs Ubuntu 26.04, and this machine runs Debian 13.');
  });

  // Harm: a server set up as a machine of the organization that nobody chose, or that is another person's.
  testWidgets('a server for an organization names which of its machines it is', (tester) async {
    final adding = await show(
      tester,
      ubuntu,
      organization: const OrganizationHere(name: 'Example Orchard', machines: ['orchard', 'meadow']),
    );
    await choose(tester, MachineUse.organization);
    expect(adding.whyNotUse, 'Choose which of its machines this is.');
    await tester.tap(find.byKey(const Key('machine-of-organization')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('orchard').last);
    await tester.pumpAndSettle();
    expect((adding.organizationMachine, adding.whyNotUse), ('orchard', null));
    adding.organization = const OrganizationHere(name: 'Example Orchard', whyNone: 'orchard is being set up.');
    expect((adding.organizationMachine, adding.whyNotUse), (null, 'orchard is being set up.'));
  });

  testWidgets('without an organization on this computer that use says so', (tester) async {
    final adding = await show(tester, ubuntu);
    await choose(tester, MachineUse.organization);
    expect(adding.whyNotUse, 'This computer knows no organization whose Machine Admin you are.');
  });
}
