import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/host_progress.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/project_here.dart';
import 'package:porelo_frontend/src/app/project_origin.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/src/ui/machine_project_page.dart';
import 'package:porelo_frontend/src/ui/machine_projects_list.dart';
import 'package:porelo_frontend/src/ui/project_part_row.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';
import '../support/said.dart';

/// `build` carries two repositories of `shop`, `attic` a third; `docs` is on no machine.
OrganizationView _organization(String me, {bool stale = false}) {
  final view = organizationFor(me);
  return OrganizationView(
    name: view.name,
    keptIn: view.keptIn,
    vouchedBy: view.vouchedBy,
    revision: view.revision,
    me: me,
    forgeName: 'GitHub',
    stale: stale,
    persons: view.persons,
    owners: view.owners,
    projects: const [
      OrganizationProject(name: 'shop', admins: ['hana'], members: ['mia']),
    ],
    hosts: [
      OrganizationHost(
        name: 'build',
        address: buildHost.address,
        port: buildHost.port,
        hostKey: buildHost.hostKey,
        admins: const ['hana'],
        projects: const ['shop'],
        repositories: const {
          'shop': ['api', 'web'],
        },
      ),
      const OrganizationHost(
        name: 'attic',
        admins: ['olive'],
        projects: ['shop'],
        repositories: {
          'shop': ['payments'],
        },
      ),
    ],
  );
}

Project _project(String name, List<Map<String, Object?>> repositories, {bool carried = true}) => Project.from(
  said(contract.Project.fromJson, {
    'name': name,
    'file': '/srv/$name/project.yml',
    if (carried) 'hostState': 'carried',
    'repositories': [
      {'name': name, 'own': true},
      ...repositories,
    ],
  }),
);

final _shop = _project('shop', [
  {'name': 'api', 'carriedHere': true, 'central': 'ahead', 'ahead': 2, 'aheadMeasured': '2026-11-09T08:00:00Z'},
  {'name': 'docs', 'carriedHere': false},
  {'name': 'payments', 'carriedHere': false},
  {'name': 'web', 'carriedHere': true, 'central': 'up-to-date'},
]);

/// Connections that know which machine the organization names `build` now, by its address and key.
class _Connections extends FixtureConnections {
  _Connections() : super(['build']);

  String address = buildHost.address!;

  @override
  Object? machineOf(String host) => (address: address, port: buildHost.port!, hostKey: buildHost.hostKey!);
}

/// The window with machine `build` of the organization, read as [me], its Projects page open.
Future<({Machine build, FixtureOrganization source})> _open(
  WidgetTester tester, {
  String me = 'hana',
  bool stale = false,
  List<Project>? projects,
  FixtureConnections? connections,
}) async {
  await World.startBackend(World.work);
  World.backend.theProjectsItHas =
      projects ??
      [
        _shop,
        _project('ledger', [
          {'name': 'books', 'carriedHere': true},
        ]),
        _project('recipes', [
          {'name': 'book'},
        ], carried: false),
      ];
  final source = FixtureOrganization(_organization(me, stale: stale))
    ..projects['shop'] = const ProjectView(
      name: 'shop',
      revision: 'p1',
      repositories: [
        ProjectRepository(name: 'api'),
        ProjectRepository(name: 'docs'),
        ProjectRepository(name: 'payments'),
        ProjectRepository(name: 'web'),
      ],
    );
  await World.startApp(
    tester,
    organizationSource: source,
    hostConnections: (connections ?? FixtureConnections(['build']))
      ..hostProgress = HostProgress.read('{"projects":[{"project":"shop","state":"carried"}]}'),
  );
  final build = Machine.fromHostCard(
    host.HostCardSsh(
      name: 'build',
      address: buildHost.address!,
      sshPort: buildHost.port!,
      hostKey: buildHost.hostKey!,
      login: me,
      publicKey: buildHost.hostKey!,
    ),
    socketPath: '/unused',
  );
  await World.machines.add(build);
  World.shell.choosePlace(ShellPlace(Section.machine, machine: build, machineSection: MachineSection.projects));
  await World.settle(tester);
  return (build: build, source: source);
}

Future<void> _openProject(WidgetTester tester, String project) => World.tapInView(tester, 'project build/$project');

Finder _repository(String name) => find.byKey(Key('repository $name'));
Finder _putHere(String name) => find.byKey(Key('project-put-here $name'));

String _line(WidgetTester tester, Finder row) => tester.widget<ProjectPartRow>(row).subtitle;

void main() {
  // Harm: a person cannot tell what of a project the machine lacks, or takes another's project for their own; and the
  // machine's Default is reached from nowhere.
  testWidgets("a machine's Projects say what of each is here and whose it is, with Default last", (tester) async {
    final opened = await _open(tester);
    final rows = [for (final row in tester.widgetList<ProjectPartRow>(find.byType(ProjectPartRow))) row.title];
    expect(rows, ['shop', 'ledger', 'recipes', 'Default']);
    String line(String project) => _line(tester, find.byKey(ValueKey('project build/$project')));
    expect(line('shop'), 'Of acme · 2 of its 4 repositories: api, web');
    expect(line('ledger'), startsWith('Of an organization this computer does not read'));
    expect(line('recipes'), startsWith('Your own, in no organization'));

    final other = World.machines.all.firstWhere((each) => each != opened.build);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: other, machineSection: MachineSection.projects));
    await World.settle(tester);
    expect(find.byKey(ValueKey('project ${other.name}/default')), findsOneWidget);
  });

  // Harm: a repository nobody said is here reads as here, and a person looks for its work on the wrong machine.
  test('a repository the machine does not say is here is never counted', () {
    const machine = Machine(name: 'build', socketPath: '/unused');
    String words(List<Map<String, Object?>> repositories) => projectHereWords(
      ProjectOrigin.otherOrganization,
      projectHere(
        machine: machine,
        project: ProjectOnScreen(project: _project('ledger', repositories), tasks: const []),
        origin: ProjectOrigin.otherOrganization,
        view: null,
      ),
    );
    expect(
      words([
        {'name': 'books', 'carriedHere': true},
        {'name': 'plans'},
      ]),
      endsWith('here: books; not known of plans'),
    );
    expect(
      words([
        {'name': 'books'},
        {'name': 'plans'},
      ]),
      endsWith('which repositories are here is not known'),
    );
  });

  // Harm: a repository on another machine is offered here, and its placing is refused after the person signed it.
  testWidgets('the page tells what is here, what is elsewhere, and offers only what is on no machine', (tester) async {
    await _open(tester);
    await _openProject(tester, 'shop');
    expect(find.text('Repositories here (2 of 4)'), findsOneWidget);
    expect(find.text('Not on this machine (2)'), findsOneWidget);
    expect(_line(tester, _repository('api')), 'main has 2 approved commits that are not on GitHub yet');
    expect(_line(tester, _repository('web')), 'main is the same as on GitHub');
    expect(_line(tester, _repository('payments')), startsWith('On attic.'));
    expect(_line(tester, _repository('docs')), 'On no machine yet');
    expect(_putHere('docs'), findsOneWidget);
    expect(_putHere('payments'), findsNothing);
  });

  // Harm: the whole project is signed onto the machine where one repository was asked for.
  testWidgets('"Put it here…" asks for that one repository on this machine, never the whole project', (tester) async {
    final opened = await _open(tester);
    await _openProject(tester, 'shop');
    await World.tapInView(tester, 'project-put-here docs');
    final whole = tester.widget<ChoiceChip>(find.byKey(const Key('organization-carry-whole')));
    expect((whole.selected, whole.onSelected), (false, null));
    await World.tapInView(tester, 'organization-confirm');
    expect(opened.source.writes.single.change, OrganizationChange.addProjectToHost);
    expect(opened.source.writes.single.input, {'host': 'build', 'project': 'shop', 'repositories': 'docs'});
  });

  // Harm: a person who may not change the machine is offered what the store refuses.
  testWidgets('a person who is not the Machine Admin sees no "Put it here…"', (tester) async {
    await _open(tester, me: 'mia');
    await _openProject(tester, 'shop');
    expect(_line(tester, _repository('docs')), 'On no machine yet');
    expect(_putHere('docs'), findsNothing);
  });

  // Harm: an act on a machine that does not answer looks possible and fails, or its last rows read as unreadable.
  testWidgets('while the machine does not answer, menus and "Put it here…" are locked and the rows keep their color', (
    tester,
  ) async {
    await _open(tester);
    await _openProject(tester, 'shop');
    World.backend.absent = const Disconnected('gone');
    World.backend.lose();
    await World.settle(tester);
    expect(find.text('build does not answer.'), findsOneWidget);
    expect(find.byKey(const Key('machine-section-retry')), findsOneWidget);
    for (final key in ['project-menu', 'repository-menu api', 'repository-menu web']) {
      expect(tester.widget<CommandMenu>(find.byKey(Key(key))).enabled, isFalse, reason: key);
    }
    expect(tester.widget<OutlinedButton>(_putHere('docs')).onPressed, isNull);
    final faded = find.ancestor(of: _repository('api'), matching: find.byType(Opacity)).evaluate();
    expect(faded.where((each) => (each.widget as Opacity).opacity < 1), isEmpty);

    World.backend.absent = null;
    await World.tapInView(tester, 'machine-section-retry');
    await World.settle(tester);
    expect(find.text('build does not answer.'), findsNothing);
    expect(tester.widget<OutlinedButton>(_putHere('docs')).onPressed, isNotNull);
  });

  // Harm: a person is led to a page of an organization that is not this project's, and changes the wrong one.
  testWidgets('a project of an organization this computer does not read says so and leads to no whole project', (
    tester,
  ) async {
    await _open(tester);
    await _openProject(tester, 'ledger');
    expect(find.textContaining('an organization this computer does not read'), findsOneWidget);
    expect(find.byKey(const Key('project-general-page')), findsNothing);
  });

  // Harm: work that never reached the central forge reads as kept there, and the machine is cleared.
  testWidgets('a repository whose state the machine cannot say never reads as the same as on the forge', (
    tester,
  ) async {
    await _open(
      tester,
      projects: [
        _project('shop', [
          {'name': 'api', 'carriedHere': true, 'central': 'cannot-say', 'centralWhy': 'unreachable'},
          {'name': 'web', 'carriedHere': true},
          {'name': 'later', 'carriedHere': true, 'central': 'diverged'},
        ]),
      ],
    );
    await _openProject(tester, 'shop');
    for (final name in ['api', 'web', 'later']) {
      expect(_line(tester, _repository(name)), 'how main stands on GitHub is not known', reason: name);
    }
  });

  // Harm: pull requests waiting for a person are missed, or one its forge refused to confirm counts as open now.
  testWidgets('open pull requests stand on their repository, those not confirmed since as last read', (tester) async {
    await _open(tester);
    await _openProject(tester, 'shop');
    expect(_line(tester, _repository('api')), isNot(contains('pull request')), reason: 'the watch said nothing yet');
    final watch = World.backend.pullRequestWatches.lastWhere((each) => each.project == 'shop')
      ..answer(const [HostPullRequest(repository: 'api', number: 7, title: 'One', head: 'abc', state: 'open')]);
    await World.settle(tester);
    expect(_line(tester, _repository('api')), endsWith('1 open pull request'));
    expect(_line(tester, _repository('web')), isNot(contains('pull request')));
    watch.answer(
      const [],
      refused: const [HostPullRequestRefusal(repository: 'api', reason: 'forge-access')],
    );
    await World.settle(tester);
    expect(_line(tester, _repository('api')), endsWith('1 open pull request when last read'));
  });

  // Harm: an old answer of the organization is taken for how it stands, and a repository placed since is placed again.
  testWidgets('an organization read only as kept says its places as last known', (tester) async {
    await _open(tester, stale: true);
    await _openProject(tester, 'shop');
    expect(_line(tester, _repository('docs')), 'On no machine yet, as last known');
    expect(_line(tester, _repository('payments')), startsWith('On attic as last known.'));
  });

  // Harm: on a phone a repository's button runs off the page and cannot be pressed.
  testWidgets("both pages fit a phone's width", (tester) async {
    await _open(tester);
    tester.view.physicalSize = const Size(390, 800);
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    await _openProject(tester, 'shop');
    expect(tester.takeException(), isNull);
    await World.reach(tester, _putHere('docs'));
    expect(tester.takeException(), isNull);
    expect(tester.getBottomRight(_putHere('docs')).dx, lessThanOrEqualTo(390));
  });

  // Harm: a repository is put on another machine of the same name than the one whose page is open.
  testWidgets('"Put it here…" is offered and confirmed only on the very machine the organization names', (
    tester,
  ) async {
    final connections = _Connections();
    final opened = await _open(tester, connections: connections);
    await _openProject(tester, 'shop');
    await World.tapInView(tester, 'project-put-here docs');
    final confirm = find.byKey(const Key('organization-confirm'));
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
    connections.address = '198.51.100.9';
    await tester.widget<MachineProjectPage>(find.byType(MachineProjectPage)).organization!.refresh();
    await World.settle(tester);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    expect(opened.source.writes, isEmpty);
    await tester.tapAt(const Offset(5, 5));
    await World.settle(tester);
    expect(_line(tester, _repository('docs')), 'On no machine yet');
    expect(_putHere('docs'), findsNothing);
  });

  ProjectHere here(List<Map<String, Object?>> repositories, OrganizationView view, {String? said}) => projectHere(
    machine: Machine.fromHostCard(
      host.HostCardSsh(
        name: 'build',
        address: buildHost.address!,
        sshPort: buildHost.port!,
        hostKey: buildHost.hostKey!,
        login: 'hana',
        publicKey: buildHost.hostKey!,
      ),
      socketPath: '/unused',
    ),
    project: ProjectOnScreen(project: _project('shop', repositories), tasks: const []),
    origin: ProjectOrigin.organization,
    view: view,
    said: said == null ? null : HostProgress.read(said).of('shop'),
  );
  List<String> names(List<Repository> repositories) => [for (final each in repositories) each.name];

  // Harm: a word of a later host reads as absence, and work that is there is looked for elsewhere.
  test('a repository state this window does not know is not counted as absent', () {
    final at = here(
      [
        {'name': 'api', 'carriedHere': true},
        {'name': 'docs'},
        {'name': 'payments', 'carriedHere': false},
        {'name': 'web', 'carriedHere': true},
      ],
      _organization('hana'),
      said:
          '{"projects":[{"project":"shop","state":"carried","repositories":[{"repository":"docs","state":"moving"}]}]}',
    );
    expect(names(at.away), ['payments']);
    expect(names(at.unknown), ['docs']);
  });

  // Harm: a repository the project no longer has is counted, and stands on the machine that has it no more.
  test('a repository only an old placing names is neither here nor in the count', () {
    final at = here([
      {'name': 'api', 'carriedHere': true},
    ], _organization('hana'));
    expect(names(at.here), ['api'], reason: 'web is on the card of build alone');
    expect(names(at.unknown), ['web']);
    expect(at.total, isNull);
  });

  // Harm: a machine that has the whole project reads as if nobody knew it.
  test('the machine the project itself names holds its repositories', () {
    final view = _organization('hana');
    final at = here(
      [
        {'name': 'docs'},
      ],
      OrganizationView(
        name: view.name,
        keptIn: view.keptIn,
        vouchedBy: view.vouchedBy,
        revision: view.revision,
        me: view.me,
        projects: const [
          OrganizationProject(name: 'shop', admins: ['hana'], host: 'build'),
        ],
        hosts: const [
          OrganizationHost(name: 'build', admins: ['hana']),
        ],
      ),
    );
    expect(names(at.here), ['docs']);
  });
}
