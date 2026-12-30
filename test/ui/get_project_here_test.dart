import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/project_part_row.dart';

import '../features/support/explanations.dart';
import '../features/support/world.dart';
import '../support/organization_fixtures.dart';
import '../support/said.dart';

const _address = 'git@forge.example.org:acme/demo-project.git';

/// Project `demo` as this computer read it, with [repositories].
Project _demo(List<String> repositories, {String from = _address}) => Project.from(
  said(contract.Project.fromJson, {
    'name': 'demo',
    'file': '/srv/demo/project.yml',
    'repositories': [
      {'name': 'demo', 'own': true, 'upstream': from},
      for (final each in repositories) {'name': each},
    ],
  }),
);

/// The organization as [me] reads it, with machine `build` or with none.
OrganizationView _acme(String me, {bool machine = false}) {
  final view = organizationFor(me);
  return OrganizationView(
    name: view.name,
    keptIn: view.keptIn,
    vouchedBy: view.vouchedBy,
    revision: view.revision,
    me: me,
    persons: view.persons,
    owners: view.owners,
    projects: const [
      OrganizationProject(name: 'demo', admins: ['pat'], members: ['mia'], repositories: 4),
    ],
    hosts: [
      if (machine) const OrganizationHost(name: 'build', admins: ['pat']),
    ],
  );
}

/// The window of [me], this computer holding [here], while the organization's `demo` names four repositories.
Future<FixtureOrganization> _open(
  WidgetTester tester, {
  String me = 'pat',
  bool machine = false,
  required List<Project> here,
}) async {
  await World.startBackend(const []);
  World.backend.theProjectsItHas = here;
  final source = FixtureOrganization(_acme(me, machine: machine))
    ..projects = {
      'demo': ProjectView(
        name: 'demo',
        revision: 'p1',
        address: _address,
        roles: [me == 'pat' ? 'admin' : 'developer'],
        repositories: const [
          ProjectRepository(name: 'api'),
          ProjectRepository(name: 'docs'),
          ProjectRepository(name: 'shop'),
          ProjectRepository(name: 'web'),
        ],
      ),
    };
  await World.startApp(tester, organizationSource: source);
  return source;
}

Future<void> _goTo(WidgetTester tester, ShellPlace place, String row) async {
  World.shell.choosePlace(place);
  await World.settle(tester);
  await closeTheExplanations(tester);
  await World.tapInView(tester, row);
  await closeTheExplanations(tester);
}

Future<void> _onTheMachine(WidgetTester tester) => _goTo(
  tester,
  ShellPlace(Section.machine, machine: World.machines.current, machineSection: MachineSection.projects),
  'project ${World.machines.current.name}/demo',
);

Future<void> _inTheOrganization(WidgetTester tester) => _goTo(
  tester,
  const ShellPlace(Section.organization, organization: 'acme', organizationSection: OrganizationSection.projects),
  'organization-project-row demo',
);

Future<void> _openMenu(WidgetTester tester, String repository) async {
  final row = find.byKey(ValueKey('repository $repository'));
  await World.reach(tester, row);
  await tester.ensureVisible(row);
  await World.settle(tester);
  await tester.tap(find.descendant(of: row, matching: find.byIcon(Icons.more_vert)));
  await World.settle(tester);
}

Future<void> _closeMenu(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await World.settle(tester);
}

String get _here => World.machines.current.name;
final _button = find.byKey(const Key('project-read-again'));
final _came = find.byKey(const Key('project-came'));

/// The project was read, for real and once, and no work was started.
void _readOnce() {
  expect(World.backend.builds, [(project: 'demo', rebuild: null, preview: true)]);
  expect(World.fleet.tasks, isEmpty);
}

void main() {
  for (final (page, open) in [('its machine', _onTheMachine), ('the organization', _inTheOrganization)]) {
    for (final width in [1280.0, 390.0]) {
      testWidgets('a getting and its failure are visible at the missing rows on $page at $width without overflow', (
        tester,
      ) async {
        await _open(
          tester,
          here: [
            _demo(const ['api', 'web']),
          ],
        );
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        await open(tester);
        World.backend.theBuildEndsWith = 'FAILED';
        World.backend.projectsHeld = Completer<void>();
        await _openMenu(tester, 'docs');
        await tester.tap(find.text('Get it on this machine').last);
        await World.settle(tester);
        final presentRow = find.byKey(const ValueKey('repository api'));
        await World.reach(tester, presentRow);
        final present = tester.widget<ProjectPartRow>(presentRow);
        expect([present.chip, present.subtitle], isNot(contains('Getting it…')));
        for (final name in ['docs', 'shop']) {
          final row = find.byKey(ValueKey('repository $name'));
          await World.reach(tester, row);
          final state = find.descendant(of: row, matching: find.text('Getting it…'));
          expect(state.hitTestable(), findsOneWidget, reason: 'every missing repository comes with the project');
        }
        World.backend.projectsHeld!.complete();
        await World.settle(tester);
        final row = find.byKey(const ValueKey('repository docs'));
        await World.reach(tester, row);
        final refusal = find.descendant(of: row, matching: find.byKey(const ValueKey('repository-get-refused docs')));
        expect(refusal.hitTestable(), findsOneWidget);
        final words = tester.widget<Text>(refusal);
        expect(words.data, contains(World.backend.theBuildFailsWith));
        expect(find.text(words.data!), findsOneWidget, reason: 'said in the row, not a second time above');
        expect(words.style!.color, Theme.of(tester.element(refusal)).colorScheme.error);
        expect(find.byKey(const ValueKey('repository-get-refused shop')), findsNothing);
        World.backend.projectsHeld = Completer<void>();
        await _openMenu(tester, 'shop');
        await tester.tap(find.text('Get it on this machine').last);
        await World.settle(tester);
        expect(find.byKey(const ValueKey('repository-get-refused docs')), findsNothing);
        World.backend.theProjectsItHas = [
          _demo(const ['api', 'docs', 'shop', 'web']),
        ];
        World.backend.projectsHeld!.complete();
        await World.settle(tester);
        await World.reach(tester, find.byKey(const ValueKey('repository docs')));
        expect(find.byKey(const ValueKey('repository-get-refused docs')), findsNothing);
        expect(find.byKey(const ValueKey('repository-get-refused shop')), findsNothing);
        expect(find.text('Getting it…'), findsNothing);
        if (page == 'the organization') {
          final arrived = tester.widget<ProjectPartRow>(find.byKey(const ValueKey('repository docs')));
          expect(arrived.chip, contains('this machine'));
        } else {
          final arrived = find.descendant(
            of: find.byKey(const Key('project-repositories')),
            matching: find.byKey(const ValueKey('repository docs')),
          );
          expect(arrived, findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Harm: a getting that failed says so nowhere once which repositories are missing is no longer known.
  testWidgets('a failed getting is still said when the missing repositories are not known any more', (tester) async {
    final source = await _open(
      tester,
      here: [
        _demo(const ['api', 'web']),
      ],
    );
    await _onTheMachine(tester);
    World.backend.theBuildEndsWith = 'FAILED';
    await _openMenu(tester, 'docs');
    await tester.tap(find.text('Get it on this machine').last);
    await World.settle(tester);
    expect(find.textContaining(World.backend.theBuildFailsWith), findsOneWidget);
    source.projects = {
      'demo': const ProjectView(name: 'demo', revision: 'p2', repositoriesProblem: 'The forge did not answer.'),
    };
    await tester.tap(find.text('Refresh'));
    await World.settle(tester);
    expect(find.byKey(const ValueKey('repository docs')), findsNothing, reason: 'which are missing is not known now');
    expect(find.textContaining(World.backend.theBuildFailsWith), findsOneWidget);
  });

  // Harm: a person cannot get what was added to a project, or starts work to get it, or is told it came when it did not.
  testWidgets('what this computer lacks of a project comes at one press, and the window says what came', (
    tester,
  ) async {
    await _open(
      tester,
      here: [
        _demo(const ['api', 'web']),
      ],
    );
    await _onTheMachine(tester);
    expect(find.text('Repositories here (2 of 4)'), findsOneWidget);
    expect(find.descendant(of: _button, matching: find.text('Get these 2 on this machine')), findsOneWidget);
    World.backend.theProjectsItHas = [
      _demo(const ['api', 'docs', 'shop', 'web']),
    ];
    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await World.settle(tester);
    _readOnce();
    expect(tester.widget<Text>(_came).data, 'docs and shop are on $_here now.');
    expect(find.text('Repositories here (4 of 4)'), findsOneWidget);
    expect(_button, findsNothing);
  });

  for (final (page, open) in [('its machine', _onTheMachine), ('the organization', _inTheOrganization)]) {
    testWidgets('the menu of a missing repository gets it here too, on the page of $page', (tester) async {
      await _open(
        tester,
        here: [
          _demo(const ['api', 'web']),
        ],
      );
      await open(tester);
      await _openMenu(tester, 'docs');
      expect(find.text('With every other one missing here'), findsOneWidget);
      World.backend.theProjectsItHas = [
        _demo(const ['api', 'docs', 'shop', 'web']),
      ];
      await tester.tap(find.text('Get it on this machine').last);
      await World.settle(tester);
      _readOnce();
      expect(tester.widget<Text>(_came).data, 'docs and shop are on $_here now.');
    });
  }

  testWidgets('one missing repository is named alone', (tester) async {
    await _open(
      tester,
      here: [
        _demo(const ['api', 'shop', 'web']),
      ],
    );
    await _onTheMachine(tester);
    expect(find.descendant(of: _button, matching: find.text('Get it on this machine')), findsOneWidget);
    await _inTheOrganization(tester);
    await _openMenu(tester, 'docs');
    expect(find.text('Get it on this machine'), findsOneWidget);
    expect(find.text('With every other one missing here'), findsNothing);
    await _closeMenu(tester);
    await _openMenu(tester, 'api');
    expect(find.text('Get it on this machine'), findsNothing, reason: 'it is here');
  });

  // Harm: a reading that brought nothing, or failed, passes for one that did.
  testWidgets('a reading that brings nothing says so in red, with the reason the machine gave', (tester) async {
    await _open(
      tester,
      here: [
        _demo(const ['api', 'web']),
      ],
    );
    await _onTheMachine(tester);
    for (final (ends, words) in [
      ('PREPARED', '$_here read demo again, and it is as before.'),
      ('FAILED', '$_here could not read demo: STEP 4/6: RUN apt-get install -y git returned 100'),
    ]) {
      World.backend.theBuildEndsWith = ends;
      await tester.ensureVisible(_button);
      await tester.tap(_button);
      await World.settle(tester);
      expect(_came, findsNothing);
      expect(tester.widget<Text>(find.byKey(const Key('project-not-read-again'))).data, words);
    }
  });

  // Harm: a machine is offered where there is none, or the entry is gone and nobody learns why.
  testWidgets('a machine for a repository is locked with its reason while the organization has none', (tester) async {
    await _open(
      tester,
      here: [
        _demo(const ['api', 'web']),
      ],
    );
    await _inTheOrganization(tester);
    await _openMenu(tester, 'docs');
    expect(find.text('Put it on a machine…'), findsOneWidget);
    expect(find.textContaining('acme has no machine yet'), findsOneWidget);
    await tester.tap(find.text('Put it on a machine…'), warnIfMissed: false);
    await World.settle(tester);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('with a machine of the organization the same entry opens its dialog', (tester) async {
    await _open(
      tester,
      machine: true,
      here: [
        _demo(const ['api', 'web']),
      ],
    );
    await _inTheOrganization(tester);
    await _openMenu(tester, 'docs');
    await tester.tap(find.text('Put it on a machine…'));
    await World.settle(tester);
    expect(find.byType(Dialog), findsOneWidget);
  });

  // Harm: a project of the organization cannot be got at all but by a start.
  testWidgets('a project never here comes from its page, and work can start in it then', (tester) async {
    await _open(tester, me: 'mia', here: const []);
    await _inTheOrganization(tester);
    World.backend.theProjectsItHas = [
      _demo(const ['api', 'docs', 'shop', 'web']),
    ];
    await World.tapInView(tester, 'project-get-here');
    _readOnce();
    expect(tester.widget<Text>(_came).data, 'demo is on $_here now.');
    expect(find.byKey(const Key('project-get-here')), findsNothing);
  });

  // Harm: the organization's project is read over the person's own of that name.
  testWidgets('an own project of the same name is never replaced', (tester) async {
    await _open(
      tester,
      here: [
        _demo(const ['api'], from: 'git@forge.example.org:pat/demo.git'),
      ],
    );
    await _inTheOrganization(tester);
    final button = tester.widget<OutlinedButton>(find.byKey(const Key('project-get-here')));
    expect(button.onPressed, isNull);
    expect(find.text('$_here has another project called demo.'), findsOneWidget);
  });

  // Harm: a person in no part of the project is offered what the forge refuses them.
  testWidgets('who does not work in the project is not offered it', (tester) async {
    await _open(tester, me: 'olive', here: const []);
    await _inTheOrganization(tester);
    expect(find.byKey(const Key('project-get-here')), findsNothing);
  });

  // Harm: a login inside an address a machine names is shown to whoever looks at the screen.
  testWidgets('a refusal names no login of an address in it', (tester) async {
    await _open(
      tester,
      here: [
        _demo(const ['api', 'web']),
      ],
    );
    await _onTheMachine(tester);
    World.backend.theBuildFailsWith = 'fatal: https://pat:not-a-secret@forge.example.org/demo.git is gone';
    World.backend.theBuildEndsWith = 'FAILED';
    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await World.settle(tester);
    final words = tester.widget<Text>(find.byKey(const Key('project-not-read-again'))).data!;
    expect(words, contains('forge.example.org/demo.git'));
    expect(words, isNot(contains('not-a-secret')));
  });

  // Harm: a project nobody can say is the organization's is read over.
  testWidgets('a project here whose owner is not known is not read again', (tester) async {
    await _open(
      tester,
      here: [
        _demo(const ['api'], from: ''),
      ],
    );
    await _inTheOrganization(tester);
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('project-get-here'))).onPressed, isNull);
  });

  testWidgets('who does not work in the project is not offered what is missing on its machine page', (tester) async {
    await _open(
      tester,
      me: 'olive',
      here: [
        _demo(const ['api', 'web']),
      ],
    );
    await _onTheMachine(tester);
    expect(find.text('Not on this machine (2)'), findsOneWidget);
    expect(_button, findsNothing);
  });

  // Harm: after one failed look at the machine nothing can be asked again.
  testWidgets('a machine that then refuses its list says why, and can be asked again', (tester) async {
    await _open(
      tester,
      here: [
        _demo(const ['api', 'web']),
      ],
    );
    await _onTheMachine(tester);
    World.backend.listingProjectsFails = const DaemonRefusal('Failed', <String, dynamic>{
      'message': 'the list is locked',
    });
    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await World.settle(tester);
    World.backend.listingProjectsFails = null;
    await World.fleet.refresh();
    await World.settle(tester);
    expect(tester.widget<OutlinedButton>(_button).onPressed, isNotNull);
    expect(find.textContaining('the list is locked'), findsWidgets);
  });
}
