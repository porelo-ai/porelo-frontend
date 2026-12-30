import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/ui/organization_dialogs.dart';

import '../features/support/world.dart' show World;
import '../support/organization_fixtures.dart';

const _repositories = [
  ProjectRepository(
    name: 'sluice',
    central: 'https://forge.example.org/acme/porelo-message-sluice.git',
    address: 'git@forge.example.org:acme/local-sluice.git',
  ),
  ProjectRepository(name: 'core', address: 'git@forge.example.org:acme/porelo-core.git'),
  ProjectRepository(name: 'docs', central: '', address: 'https://forge.example.org/acme/porelo-docs.git'),
  ProjectRepository(name: 'local'),
];

Finder _row(String key) => find.byKey(Key('organization-carry-repository $key'));
Finder _control(String key) => find.byKey(Key('organization-carry-$key'));
Finder _confirm() => find.byKey(const Key('organization-confirm'));

Future<void> _pump(WidgetTester tester) => World.settle(tester);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _pump(tester);
  await tester.tap(finder);
  await _pump(tester);
}

Future<FixtureOrganization> _open(
  WidgetTester tester, {
  bool carriedElsewhere = false,
  HostConnections? connections,
  void Function(FixtureOrganization source)? before,
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final source = FixtureOrganization(
    organizationFor(
      'hana',
      host: OrganizationHost(
        name: 'build',
        admins: const ['hana'],
        projects: carriedElsewhere ? const ['other'] : const [],
        repositories: carriedElsewhere
            ? const {
                'other': ['sluice'],
              }
            : const {},
      ),
    ),
  )..projects['other'] = const ProjectView(name: 'other', revision: 'p2', repositories: _repositories);
  before?.call(source);
  final organization = Organization(source);
  addTearDown(organization.dispose);
  await organization.refresh();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => unawaited(
              putProjectOnAMachine(context, organization: organization, project: 'other', connections: connections),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, find.text('Open'));
  await _tap(tester, find.byKey(const Key('organization-person')));
  await _tap(tester, find.text('build').hitTestable());
  await _tap(tester, _control('some'));
  return source;
}

/// Guards repository placement against sending a different selection than the person made.
void main() {
  // Harm: choosing by a full name sends the wrong repository or the whole project.
  testWidgets('searching by the full name sends only the checked repository key', (tester) async {
    final source = await _open(tester);
    expect(find.text('porelo-message-sluice'), findsOneWidget);
    expect(find.descendant(of: _row('sluice'), matching: find.text('sluice')), findsOneWidget);
    expect(find.text('porelo-core'), findsOneWidget);
    expect(find.text('porelo-docs'), findsOneWidget);
    expect(find.descendant(of: _row('local'), matching: find.text('local')), findsOneWidget);

    await tester.enterText(_control('search'), 'MESSAGE-SLUICE');
    await _pump(tester);
    expect(_row('sluice'), findsOneWidget);
    expect(_row('core'), findsNothing);
    await tester.enterText(_control('search'), 'sluice');
    await _pump(tester);
    expect(find.byType(CheckboxListTile), findsOneWidget);
    await _tap(tester, _row('sluice'));
    await _tap(tester, _confirm());
    expect(source.writes.single.change, OrganizationChange.addProjectToHost);
    expect(source.writes.single.input, {'host': 'build', 'project': 'other', 'repositories': 'sluice'});
  });

  // Harm: bulk selection silently adds or clears repositories hidden by a search.
  testWidgets('All and None change only visible rows and preserve hidden selections', (tester) async {
    final source = await _open(tester);
    await tester.enterText(_control('search'), 'CORE');
    await _pump(tester);
    expect(_row('core'), findsOneWidget);
    expect(_row('sluice'), findsNothing);
    await _tap(tester, _control('whole'));
    await _tap(tester, _control('some'));
    expect(find.text('CORE'), findsOneWidget);
    expect(_row('core'), findsOneWidget);
    expect(_row('sluice'), findsNothing);
    await _tap(tester, _control('all'));
    await tester.enterText(_control('search'), 'sluice');
    await _pump(tester);
    await _tap(tester, _control('all'));
    await _tap(tester, _control('none'));
    await tester.enterText(_control('search'), 'no-match');
    await _pump(tester);
    expect(find.text('No repositories match your search.'), findsOneWidget);
    await _tap(tester, _control('none'));
    await tester.enterText(_control('search'), '');
    await _pump(tester);
    expect(tester.widget<CheckboxListTile>(_row('core')).value, isTrue);
    expect(tester.widget<CheckboxListTile>(_row('sluice')).value, isFalse);
    expect(tester.widget<CheckboxListTile>(_row('docs')).value, isFalse);
    expect(tester.widget<CheckboxListTile>(_row('local')).value, isFalse);
    await _tap(tester, _confirm());
    expect(source.writes.single.input, {'host': 'build', 'project': 'other', 'repositories': 'core'});
  });

  // Harm: an already carried repository is sent to a second machine, or an empty choice is submitted.
  testWidgets('carried rows cannot be selected and an empty selection cannot be submitted', (tester) async {
    final source = await _open(tester, carriedElsewhere: true);
    expect(find.descendant(of: _row('sluice'), matching: find.textContaining('build')), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(_row('sluice')).onChanged, isNull);
    expect(tester.widget<ChoiceChip>(_control('whole')).onSelected, isNull);
    await _tap(tester, _row('sluice'));
    expect(tester.widget<FilledButton>(_confirm()).onPressed, isNull);
    expect(find.text('Choose at least one repository.'), findsOneWidget);
    await _tap(tester, _control('all'));
    expect(tester.widget<CheckboxListTile>(_row('sluice')).value, isFalse);
    expect(tester.widget<FilledButton>(_confirm()).onPressed, isNotNull);
    await _tap(tester, _control('none'));
    expect(tester.widget<FilledButton>(_confirm()).onPressed, isNull);
    expect(find.text('Choose at least one repository.'), findsOneWidget);
    await _tap(tester, _confirm());
    expect(source.writes, isEmpty);
    await _tap(tester, _row('core'));
    await _tap(tester, _confirm());
    expect(source.writes.single.input, {'host': 'build', 'project': 'other', 'repositories': 'core'});
  });

  // Harm: a placing the machine took ends with the dialog gone and nothing said, where the machine's read lags.
  testWidgets('a placing that was taken goes on in its own dialog, though the read does not show it yet', (
    tester,
  ) async {
    final source = await _open(tester, connections: FixtureConnections(['build']));
    await _tap(tester, _control('all'));
    await _tap(tester, _confirm());
    expect(source.writes, hasLength(1));
    expect(find.byKey(const Key('placing-project')), findsOneWidget);
  });

  // Harm: a refused placing closes onto a row, and the person never learns why it did not happen.
  testWidgets('a refused placing says why in the dialog it was asked from', (tester) async {
    final source = await _open(
      tester,
      connections: FixtureConnections(),
      before: (source) => source.refuseNext = const OrganizationRefused('The machine did not answer.'),
    );
    await _tap(tester, _control('all'));
    await _tap(tester, _confirm());
    expect(source.writes, hasLength(1));
    expect(find.text('The machine did not answer.'), findsOneWidget);
    expect(_confirm(), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    expect(_confirm(), findsNothing);
    expect(find.byKey(const Key('placing-project')), findsNothing, reason: 'a refused placing is not followed');
  });

  // Harm: a placing taken while a list is open over its dialog closes that list, and the dialog stays stuck.
  testWidgets('while the placing is asked for, its choices wait, and the answer closes the dialog itself', (
    tester,
  ) async {
    final held = Completer<void>();
    final source = await _open(
      tester,
      connections: FixtureConnections(['build']),
      before: (source) => source.holdWrites = held.future,
    );
    await _tap(tester, _control('all'));
    await tester.tap(_confirm());
    await tester.pump();
    expect(source.writes, hasLength(1));
    await tester.ensureVisible(find.byKey(const Key('organization-person')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('organization-person')), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.byKey(const Key('organization-person build')),
      findsOneWidget,
      reason: 'the chosen machine alone, no list over the asking',
    );
    held.complete();
    await _pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('organization-person')), findsNothing, reason: 'the choice is closed');
    expect(find.byKey(const Key('placing-project')), findsOneWidget);
  });

  /// The choice open for repository `sluice` alone, on machine `build`, with the organization it follows.
  Future<({FixtureOrganization source, Organization organization})> openForSluice(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = FixtureOrganization(
      organizationFor(
        'hana',
        host: const OrganizationHost(name: 'build', admins: ['hana']),
      ),
    )..projects['other'] = const ProjectView(name: 'other', revision: 'p2', repositories: _repositories);
    final organization = Organization(source);
    addTearDown(organization.dispose);
    await organization.refresh();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(
                putProjectOnAMachine(
                  context,
                  organization: organization,
                  project: 'other',
                  host: 'build',
                  repository: 'sluice',
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, find.text('Open'));
    expect(tester.widget<CheckboxListTile>(_row('sluice')).value, isTrue);
    expect(tester.widget<FilledButton>(_confirm()).onPressed, isNotNull);
    return (source: source, organization: organization);
  }

  // Harm: the one repository was placed elsewhere meanwhile, and the whole project or a second copy is signed instead.
  for (final (how, repositories) in [
    (
      'alone',
      const {
        'other': ['sluice'],
      },
    ),
    ('with its whole project', const <String, List<String>>{}),
  ]) {
    testWidgets('a repository placed elsewhere $how while its choice is open is dropped, with nothing in its place', (
      tester,
    ) async {
      final opened = await openForSluice(tester);
      opened.source.view = OrganizationView(
        name: 'acme',
        keptIn: 'the GitHub organization acme',
        vouchedBy: 'GitHub',
        revision: 'r2',
        me: 'hana',
        persons: opened.source.view.persons,
        projects: opened.source.view.projects,
        hosts: [
          const OrganizationHost(name: 'build', admins: ['hana']),
          OrganizationHost(
            name: 'attic',
            admins: const ['olive'],
            projects: const ['other'],
            repositories: repositories,
          ),
        ],
      );
      await opened.organization.refresh();
      await _pump(tester);
      expect(tester.widget<CheckboxListTile>(_row('sluice')).value, isFalse);
      expect(tester.widget<ChoiceChip>(_control('whole')).selected, isFalse);
      expect(tester.widget<FilledButton>(_confirm()).onPressed, isNull);
      await _tap(tester, _confirm());
      expect(opened.source.writes, isEmpty);
    });
  }

  // Harm: a person whose role was taken meanwhile signs a change of a machine that is no longer theirs.
  testWidgets('a machine this person administers no longer cannot be confirmed while the choice is open', (
    tester,
  ) async {
    final opened = await openForSluice(tester);
    opened.source.view = organizationFor(
      'hana',
      host: const OrganizationHost(name: 'build', admins: ['olive']),
    );
    await opened.organization.refresh();
    await _pump(tester);
    expect(tester.widget<FilledButton>(_confirm()).onPressed, isNull);
    expect(find.text('You are no longer a Machine Admin of build.'), findsOneWidget);
  });

  // Harm: a repository chosen in one organization is signed into another one that names its project and machine alike.
  testWidgets('a choice open while another organization is read writes nothing into that one', (tester) async {
    final opened = await openForSluice(tester);
    opened.source.view = OrganizationView(
      name: 'umbrella',
      keptIn: 'the GitHub organization umbrella',
      vouchedBy: 'GitHub',
      revision: 'u1',
      me: 'hana',
      persons: opened.source.view.persons,
      projects: opened.source.view.projects,
      hosts: opened.source.view.hosts,
    );
    await opened.organization.refresh();
    await _pump(tester);
    expect(tester.widget<FilledButton>(_confirm()).onPressed, isNull);
    await _tap(tester, _confirm());
    expect(opened.source.writes, isEmpty);
  });
}
