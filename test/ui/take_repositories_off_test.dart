import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/commands.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/src/ui/machine_details_page.dart';
import 'package:porelo_frontend/src/ui/machine_projects_list.dart';

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

/// A host that carries one repository of `demo` alone, with hana as its Machine Admin.
const _host = OrganizationHost(
  name: 'build',
  admins: ['hana'],
  projects: ['demo'],
  repositories: {
    'demo': ['api'],
  },
);

void main() {
  /// What the project's row on the machine offers [person] to take off it.
  Future<List<Command>> offered(WidgetTester tester, String person, {String project = 'demo'}) async {
    final organization = Organization(FixtureOrganization(organizationFor(person, host: _host)));
    addTearDown(organization.dispose);
    await organization.refresh();
    late List<Command> commands;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              commands = takeRepositoriesOffCommands(
                context,
                organization: organization,
                host: 'build',
                project: project,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    return commands;
  }

  // Harm: a repository put on a machine alone can be taken off it nowhere, or goes at the first press.
  testWidgets('a Machine Admin takes a repository off the machine from the project there, and is asked', (
    tester,
  ) async {
    final commands = await offered(tester, 'hana');
    expect(commands.map((command) => command.label), ['Take api off this machine…']);
    expect(commands.single.danger, isTrue);
    commands.single.run();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
  });

  // Harm: what takes a repository off is built and stands on no row, so no person finds it.
  testWidgets("a project's row on its machine offers what takes something off it, last", (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final machine = World.machines.current;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              for (final row in machineProjectRows(
                machine: machine,
                machines: World.machines,
                organization: null,
                onProject: (_) {},
                projectCommands: (_) => const [],
                takeOff: (project) => [
                  Command(id: 'takeOff/${project.name}', label: 'Take it off', group: 'Organization', run: () {}),
                ],
              ))
                row.row,
            ],
          ),
        ),
      ),
    );
    await World.settle(tester);
    final menu = tester.widget<CommandMenu>(find.byKey(ValueKey('projects-menu ${machine.name}/checkout')));
    expect(menu.commands.last.label, 'Take it off');
  });

  // Harm: a person who may not manage the host is offered what the store refuses.
  testWidgets('a member is offered no repository to take off', (tester) async {
    expect(await offered(tester, 'mia'), isEmpty);
  });
}
