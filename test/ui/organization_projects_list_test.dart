import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/src/ui/organization_project_pages.dart';
import 'package:porelo_frontend/src/ui/project_part_row.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

ProjectPartRow _row(WidgetTester tester, String key) => tester.widget<ProjectPartRow>(find.byKey(ValueKey(key)));

String _words(WidgetTester tester, String project) => _row(tester, 'organization-project-row $project').subtitle;

/// Counts the repositories only when asked, as Porelo does.
class _Counting extends FixtureOrganization implements CountsRepositories {
  _Counting(super.view);

  int asked = 0;
  late OrganizationView counted;

  @override
  Future<OrganizationView> readCounted() async {
    asked++;
    return counted;
  }
}

void main() {
  final switchKey = find.byKey(const Key('organization-only-mine'));

  Future<void> open(WidgetTester tester, OrganizationView view, {FixtureOrganization? source}) async {
    await World.startBackend(World.work);
    await World.startApp(tester, organizationSource: source ?? FixtureOrganization(view));
    await toTheOrganization(tester, section: OrganizationSection.projects);
  }

  // Harm: a person takes the few projects shown for all there are, or finds an empty page though there are some.
  testWidgets('the switch is on for a member of a project, and the line counts what is shown', (tester) async {
    await open(tester, organizationFor('mia'));
    expect(tester.widget<FilterChip>(switchKey).selected, isTrue);
    expect(find.text('1 of 2 projects'), findsOneWidget);
    expect(find.byKey(const ValueKey('organization-project-row other')), findsNothing);
    await tester.tap(switchKey);
    await World.settle(tester);
    expect(find.text('2 projects'), findsOneWidget);
    expect(_row(tester, 'organization-project-row other').chip, 'you are not a member');
  });

  testWidgets('the switch is off for a person who is in no project', (tester) async {
    await open(tester, organizationFor('olive'));
    expect(tester.widget<FilterChip>(switchKey).selected, isFalse);
    expect(find.text('2 projects'), findsOneWidget);
  });

  // Harm: a person loses their place in the organization, or a project they may read cannot be opened.
  testWidgets('a project opens inside the organization, for whoever is not in it too, and leads back there', (
    tester,
  ) async {
    await open(tester, organizationFor('olive'));
    await World.tapInView(tester, 'organization-project-row demo');
    expect(World.shell.place.section, Section.organization);
    expect(World.shell.place.project, 'demo');
    expect(find.byType(OrganizationProjectPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('organization-project-back')));
    await World.settle(tester);
    expect(World.shell.place.key, 'organization acme projects');
    expect(find.byKey(const ValueKey('organization-project-row demo')), findsOneWidget);
  });

  // Harm: a number that is not known reads as no repositories, or an old one as this moment's.
  testWidgets('a number of repositories that is old or not known says so and is never 0', (tester) async {
    final at = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
    await open(
      tester,
      organizationFor(
        'olive',
        forgeName: 'GitHub',
        moreProjects: [
          OrganizationProject(
            name: 'kept',
            admins: const [],
            repositories: 3,
            repositoriesReadAt: at,
            repositoriesCause: 'timeout',
          ),
          for (final cause in ['not-allowed', 'missing-or-not-allowed', 'a-later-word', 'not-read-yet'])
            OrganizationProject(name: cause, admins: const [], repositoriesCause: cause),
        ],
      ),
    );
    expect(_words(tester, 'kept'), startsWith('3 repositories at ${timeSaid(at)} · '));
    expect(_words(tester, 'kept'), endsWith('GitHub did not answer in time'));
    expect(_words(tester, 'not-allowed'), endsWith('you cannot read its repository list on GitHub'));
    expect(_words(tester, 'missing-or-not-allowed'), isNot(contains('you cannot read')));
    expect(_words(tester, 'a-later-word'), endsWith('GitHub was not reached'));
    for (final cause in ['not-allowed', 'missing-or-not-allowed', 'a-later-word', 'not-read-yet']) {
      expect(_words(tester, cause), isNot(contains(RegExp('[0-9]+ repositor'))), reason: cause);
    }
  });

  // Harm: the page shows the numbers of a read long ago for ever, since only the opening asks the forges.
  testWidgets('opening the page reads the numbers', (tester) async {
    final source = _Counting(organizationFor('mia'))
      ..counted = organizationFor(
        'mia',
        moreProjects: const [
          OrganizationProject(name: 'shop', admins: [], members: ['mia'], repositories: 5),
        ],
      );
    await World.startBackend(World.work);
    await World.startApp(tester, organizationSource: source);
    expect(source.asked, 0);
    await toTheOrganization(tester, section: OrganizationSection.projects);
    expect(source.asked, 1);
    expect(_words(tester, 'shop'), startsWith('5 repositories · '));
  });

  // Harm: a person puts a repository on a machine that another one carries, or waits for one that is on none.
  testWidgets("each repository of a project names its machine", (tester) async {
    await World.startBackend(World.work);
    await World.startApp(
      tester,
      organizationSource: FixtureOrganization(
        organizationFor(
          'olive',
          host: const OrganizationHost(
            name: 'build',
            admins: ['hana'],
            projects: ['demo'],
            repositories: {
              'demo': ['demo-docs'],
            },
          ),
        ),
      ),
    );
    await toTheOrganization(tester, section: OrganizationSection.projects);
    await World.tapInView(tester, 'organization-project-row demo');
    expect(_row(tester, 'repository demo-docs').chip, 'on build');
    expect(_row(tester, 'repository demo').chip, 'on no machine yet');
  });

  // Harm: a project divided among machines can be taken off none of them, or goes off another person's.
  testWidgets('a divided project is taken off the machine this person administers', (tester) async {
    final fixture = FixtureOrganization(
      organizationFor(
        'hana',
        moreProjects: const [
          OrganizationProject(name: 'divided', admins: ['hana']),
        ],
        host: const OrganizationHost(
          name: 'build',
          admins: ['hana'],
          projects: ['divided'],
          repositories: {
            'divided': ['api'],
          },
        ),
      ),
    );
    await open(tester, fixture.view, source: fixture);
    await World.tapInView(tester, 'organization-project-row divided');
    final commands = tester.widgetList<CommandMenu>(find.byType(CommandMenu)).expand((menu) => menu.commands);
    commands.singleWhere((command) => command.id == 'project.takeOffMachine').run();
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('organization-confirm')));
    await World.settle(tester);
    expect(fixture.writes.single.input, {'host': 'build', 'project': 'divided'});
  });

  // Harm: words or buttons are cut off on a phone.
  testWidgets('the list and a project stand on a phone without overflow', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester, organizationSource: FixtureOrganization(organizationFor('pat')));
    await toTheOrganization(tester, section: OrganizationSection.projects);
    tester.view.physicalSize = const Size(390, 844);
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    await World.tapInView(tester, 'organization-project-row demo');
    expect(tester.takeException(), isNull);
  });
}
