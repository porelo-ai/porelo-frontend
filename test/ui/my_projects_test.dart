import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/organization_fixtures.dart';
import '../support/said.dart';

const _second = Machine(name: 'elsewhere', socketPath: '/unused');

/// Project [name] as a machine lists it, [carried] for an organization or lying there on its own, its own repository at
/// [address] where the machine names one.
Project _listed(String name, {bool carried = false, List<String> repositories = const ['app'], String? address}) =>
    Project.from(
      said(contract.Project.fromJson, {
        'name': name,
        'file': carried ? '' : '/srv/$name/project.yml',
        'carried': carried,
        'repositories': [
          if (address != null) {'name': name, 'own': true, 'upstream': address},
          for (final each in repositories) {'name': each},
        ],
      }),
    );

/// The window at My projects, this computer holding [here] and, where given, a second machine holding [there].
Future<void> _open(
  WidgetTester tester, {
  required List<Project> here,
  List<Project>? there,
  OrganizationSource? organization,
  List<Task>? work,
}) async {
  await World.startBackend(work ?? const []);
  World.backend.theProjectsItHas = here;
  await World.startApp(tester, organizationSource: organization);
  if (there != null) {
    World.elsewhere.theProjectsItHas = there;
    await World.machines.add(_second);
  }
  World.shell.goTo(Section.projects);
  await World.settle(tester);
}

/// The rows shown, as `<machine>/<project>`.
Set<String> _rows() => {
  for (final row
      in find
          .byWidgetPredicate(
            (widget) => switch (widget.key) {
              ValueKey<String>(:final value) => value.startsWith('projects-row '),
              _ => false,
            },
          )
          .evaluate())
    (row.widget.key! as ValueKey<String>).value.substring('projects-row '.length),
};

void _railCounts(String number) => expect(
  find.descendant(of: find.byKey(const ValueKey<String>('rail projects')), matching: find.text(number)),
  findsOneWidget,
  reason: 'the navigation says how many rows the page shows',
);

String get _here => World.machines.all.first.name;

void main() {
  // Harm: a person takes the organization's project, or the machine's Default, for their own and clears it.
  testWidgets('a person in an organization finds their own project alone', (tester) async {
    await _open(
      tester,
      here: [_listed('notes'), _listed('demo', carried: true), _listed(defaultProject)],
      organization: FixtureOrganization(organizationFor('pat')),
    );
    expect(_rows(), {'$_here/notes'});
    _railCounts('1');
  });

  // Harm: without an organization a person's own projects are out of reach, or Default reads as one of them.
  testWidgets('a person without an organization finds their own projects', (tester) async {
    await _open(tester, here: [_listed('notes'), _listed('recipes'), _listed(defaultProject)]);
    expect(_rows(), {'$_here/notes', '$_here/recipes'});
    _railCounts('2');
  });

  // Harm: of two projects of one name only one is shown, or opening one acts on the other machine's.
  testWidgets('two machines with an own project of one name show two rows, each opening its own', (tester) async {
    await _open(tester, here: [_listed('notes')], there: [_listed('notes')]);
    expect(_rows(), {'$_here/notes', 'elsewhere/notes'});
    _railCounts('2');
    for (final machine in [_here, 'elsewhere']) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('project $machine/notes')),
          matching: find.text('1 repository · on $machine'),
        ),
        findsOneWidget,
      );
    }
    await tester.enterText(find.byKey(const Key('list-filter projects')), 'elsewhere');
    await World.settle(tester);
    expect(_rows(), {'elsewhere/notes'}, reason: 'the filter finds the machine');
    await World.tapInView(tester, 'project elsewhere/notes');
    expect(World.shell.itemMachine, _second);
    expect(find.byKey(const ValueKey('own-project elsewhere/notes')), findsOneWidget);
  });

  // Harm: a person's own project is hidden, or shown as the organization's, for its name alone.
  testWidgets("an own project named as the organization's stands here, and the organization's there", (tester) async {
    await _open(
      tester,
      here: [_listed('demo', address: 'git@forge.example.org:pat/demo.git')],
      organization: FixtureOrganization(organizationFor('pat')),
    );
    expect(_rows(), {'$_here/demo'});
    await World.tapInView(tester, 'project $_here/demo');
    expect(find.byKey(ValueKey('own-project $_here/demo')), findsOneWidget);
    await toTheOrganization(tester, section: OrganizationSection.projects);
    await World.settle(tester);
    expect(organizationProjectInList('demo'), findsOneWidget);
  });

  // Harm: a project the organization's machine never carried passes for the person's own, who then clears it.
  testWidgets("the organization's project read on this computer is not the person's own", (tester) async {
    await _open(
      tester,
      here: [_listed('demo', address: 'ssh://git@forge.example.org/acme/demo-project')],
      organization: FixtureOrganization(organizationFor('pat')),
    );
    expect(_rows(), isEmpty);
    _railCounts('0');
    expect(find.text('No projects outside your organization.'), findsOneWidget);
  });

  // Harm: a machine that does not say where a project comes from makes the organization's pass for the person's own.
  testWidgets('a project of an organization name without an address is named as not known', (tester) async {
    await _open(tester, here: [_listed('demo')], organization: FixtureOrganization(organizationFor('pat')));
    expect(_rows(), isEmpty);
    expect(find.byKey(ValueKey('projects-not-known $_here/demo')), findsOneWidget);
    expect(find.text('No projects outside your organization.'), findsNothing);
  });

  // Harm: with the organization never read its projects pass for the person's own, or theirs vanish without a word.
  testWidgets('with the organization unreachable no project is called own, and each is named', (tester) async {
    await _open(
      tester,
      here: [_listed('notes'), _listed('demo', carried: true)],
      organization: FixtureOrganization(organizationFor('pat'))
        ..refuseReads = const OrganizationRefused('The organization could not be read.'),
    );
    expect(_rows(), isEmpty);
    expect(
      find.descendant(
        of: find.byKey(ValueKey('projects-not-known $_here/notes')),
        matching: find.textContaining('the organization could not be read'),
      ),
      findsOneWidget,
    );
    expect(find.descendant(of: find.byKey(const ValueKey('rail projects')), matching: find.text('0')), findsNothing);
  });

  // Harm: projects of a machine that is away are missing without a word, and read as lost.
  testWidgets('a machine that is not connected is named, and its projects return with it', (tester) async {
    await _open(tester, here: [_listed('notes')], there: [_listed('recipes')]);
    final notShown = find.byKey(const ValueKey('projects-not-shown elsewhere'));
    expect(_rows(), {'$_here/notes', 'elsewhere/recipes'});
    expect(notShown, findsNothing);

    World.elsewhere.absent = const Disconnected('gone');
    World.elsewhere.lose();
    await World.settle(tester);
    expect(_rows(), {'$_here/notes'});
    _railCounts('1');
    expect(find.descendant(of: notShown, matching: find.textContaining('elsewhere is not connected.')), findsOneWidget);

    World.elsewhere.absent = null;
    await World.machines.of(_second).connect();
    await World.settle(tester);
    expect(_rows(), {'$_here/notes', 'elsewhere/recipes'});
    _railCounts('2');
    expect(notShown, findsNothing);
  });

  // Harm: projects read before the connection was lost pass for what the machine has now.
  testWidgets('a machine connected again shows no project before it lists them anew', (tester) async {
    await _open(tester, here: [_listed('notes')], there: [_listed('recipes')]);
    World.elsewhere
      ..absent = const Disconnected('gone')
      ..lose();
    await World.settle(tester);
    World.elsewhere
      ..absent = null
      ..listingProjectsFails = const UnreadableAnswer('not understood');
    await World.machines.of(_second).connect();
    World.elsewhere.publish(World.elsewhere.tasksNow);
    await World.settle(tester);
    expect(_rows(), {'$_here/notes'});
    expect(find.text('elsewhere is still being read.'), findsOneWidget);

    World.elsewhere.listingProjectsFails = null;
    World.elsewhere.publish(World.elsewhere.tasksNow);
    await World.settle(tester);
    expect(_rows(), {'$_here/notes', 'elsewhere/recipes'});
  });

  // Harm: a machine whose projects are not read yet passes for one without any, though its work is known already.
  testWidgets('a machine still being read is named so, and nothing is counted before one was read', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [_listed('notes')];
    World.backend.listingProjectsFails = const UnreadableAnswer('not understood');
    await World.startApp(tester);
    World.shell.goTo(Section.projects);
    await World.settle(tester);
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    expect(_rows(), isEmpty);
    expect(find.textContaining('0 projects'), findsNothing);
    expect(
      find.descendant(of: find.byKey(const ValueKey('rail projects')), matching: find.text('0')),
      findsNothing,
      reason: 'not read is not none',
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey('projects-not-shown $_here')),
        matching: find.textContaining('still being read'),
      ),
      findsOneWidget,
    );
    World.backend.listingProjectsFails = null;
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    expect(_rows(), {'$_here/notes'});
    _railCounts('1');
  });

  // Harm: work left of a project the machine no longer has offers that project as if it were there.
  testWidgets('a project the machine does not list is no row, though work names it', (tester) async {
    await _open(tester, here: [_listed('notes')], work: [World.aTask('porelo-stray-shell', 'stray')]);
    expect(World.fleet.projects.map((each) => each.name), contains('stray'), reason: 'the work is known');
    expect(_rows(), {'$_here/notes'});
    _railCounts('1');
  });

  // Harm: a machine that does not say what a project holds makes it read as empty.
  testWidgets('a project whose repositories the machine does not say never reads as having none', (tester) async {
    await _open(tester, here: [_listed('notes', repositories: const [])]);
    final row = find.byKey(ValueKey('project $_here/notes'));
    expect(find.descendant(of: row, matching: find.textContaining('not known')), findsOneWidget);
    await World.tapInView(tester, 'project $_here/notes');
    expect(find.textContaining('(0)'), findsNothing);
    expect(find.textContaining('does not say which repositories'), findsOneWidget);
  });

  // Harm: on a phone a project's name or its machine is cut, and two projects cannot be told apart.
  testWidgets('names and machines stand whole at a phone\'s width', (tester) async {
    const long = 'a-project-of-my-own-with-a-name-longer-than-a-phone-is-wide';
    const server = 'a-rented-server-with-a-name-longer-than-a-phone-is-wide';
    await _open(tester, here: [_listed(long)]);
    await World.machines.add(const Machine(name: server, socketPath: '/unused'));
    tester.view.physicalSize = const Size(390, 844);
    await World.settle(tester);
    for (final (place, words) in [
      ('project $server/$long', [long, 'on $server']),
      ('own-project $server/$long', [long, 'on $server']),
    ]) {
      final within = find.byKey(ValueKey(place));
      expect(within, findsOneWidget);
      for (final each in words) {
        final said = tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.descendant(of: within, matching: find.textContaining(each)),
            matching: find.byType(RichText),
          ),
        );
        expect(said, isNotEmpty, reason: '$place says $each');
        for (final text in said) {
          expect(text.didExceedMaxLines, isFalse, reason: '$place cuts $each');
        }
      }
      expect(tester.takeException(), isNull);
      if (place.startsWith('project ')) await World.tapInView(tester, place);
    }
  });
}
