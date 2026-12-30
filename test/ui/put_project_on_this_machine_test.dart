import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/host_progress.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_host/porelo_host.dart' as host;
import 'package:porelo_frontend/src/ui/organization_page.dart';

import '../features/step/i_choose_the_command.dart';
import '../features/step/i_open_the_command_finder.dart';
import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

const _label = 'Put a project on it…';
final _button = find.byKey(const Key('projects.putOnThisMachine'));
final _goOn = find.byKey(const Key('machine-project-go-on'));
final _confirm = find.byKey(const Key('organization-confirm'));

/// A second host hana administers, so a flow that takes another machine than the page's shows.
const _attic = OrganizationHost(name: 'attic', admins: ['hana']);

/// The organization as [me] reads it, with [attic] beside the fixture's hosts, `other` carried by [otherOn], and `bare`
/// with no Git repository yet.
OrganizationView _view(String me, {String? otherOn, OrganizationHost attic = _attic}) {
  final view = organizationFor(me);
  return OrganizationView(
    name: view.name,
    keptIn: view.keptIn,
    vouchedBy: view.vouchedBy,
    revision: view.revision,
    me: me,
    persons: view.persons,
    owners: view.owners,
    projects: [
      for (final project in view.projects)
        project.name == 'other' ? OrganizationProject(name: 'other', admins: const ['hana'], host: otherOn) : project,
      const OrganizationProject(name: 'bare', admins: ['hana'], opened: false),
    ],
    hosts: [...view.hosts, attic],
  );
}

Machine _hostMachine(String name, String login) => Machine.fromHostCard(
  host.HostCardSsh(
    name: name,
    address: name == 'build' ? '203.0.113.7' : '203.0.113.9',
    sshPort: 22,
    hostKey: buildHost.hostKey!,
    login: login,
    publicKey: buildHost.hostKey!,
  ),
  socketPath: '/unused-$name',
);

/// The window with this computer, `attic` and `build`, the Projects page of `build` open and `attic` the current
/// machine.
Future<({FixtureOrganization source, Machine build, Machine attic, Machine own})> _open(
  WidgetTester tester, {
  String me = 'hana',
  OrganizationView? view,
  bool read = true,
  List<String> waiting = const [],
}) async {
  await World.startBackend(World.work);
  final source = FixtureOrganization(view ?? _view(me));
  source.projects['other'] = const ProjectView(
    name: 'other',
    revision: 'p2',
    repositories: [ProjectRepository(name: 'core', address: 'git@forge.example.org:acme/core.git')],
  );
  if (!read) source.refuseReads = const OrganizationRefused('The forge did not answer.');
  await World.startApp(
    tester,
    organizationSource: source,
    hostConnections: FixtureConnections(['build', 'attic'])
      ..hostProgress = HostProgress.read(
        '{"projects":[${[for (final name in waiting) '{"project":"$name","state":"waiting-for-token"}'].join(',')}]}',
      ),
  );
  final own = World.machines.current;
  final attic = _hostMachine('attic', me);
  final build = _hostMachine('build', me);
  await World.machines.add(attic);
  await World.machines.add(build);
  World.machines.select(attic);
  await _show(tester, build);
  return (source: source, build: build, attic: attic, own: own);
}

Future<void> _show(WidgetTester tester, Machine machine) async {
  World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
  await World.settle(tester);
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await World.settle(tester);
}

/// Chooses `other` in the open choice and goes on.
Future<void> _chooseOther(WidgetTester tester) async {
  await _press(tester, find.byKey(const Key('machine-project')));
  expect(find.byKey(const Key('machine-project demo')), findsNothing, reason: 'demo is carried whole already');
  await _press(tester, find.text('other').hitTestable());
  await _press(tester, _goOn);
}

Future<void> _expectNothingOffered(WidgetTester tester, String why) async {
  expect(find.byKey(const Key('leaf-title')), findsOneWidget, reason: 'the Projects page is drawn');
  expect(_button, findsNothing, reason: why);
  expect(find.textContaining('Put a project on'), findsNothing, reason: why);
  await iOpenTheCommandFinder(tester);
  await tester.enterText(find.byKey(const Key('command-query')), 'Put a project');
  await World.settle(tester);
  expect(
    find.descendant(of: find.byType(Dialog), matching: find.text(_label)),
    findsNothing,
    reason: why,
  );
}

void main() {
  // Harm: the project is signed onto the current machine, or another of this person's, instead of the page's.
  testWidgets("a project chosen on a machine's Projects page is put on that machine and followed there", (
    tester,
  ) async {
    final opened = await _open(tester);
    expect(World.machines.current, opened.attic);
    await _press(tester, _button);
    await _chooseOther(tester);
    expect(find.byKey(const Key('organization-person build')), findsOneWidget, reason: 'build is chosen already');
    expect(find.byKey(const Key('organization-person attic')), findsNothing);
    await _press(tester, _confirm);
    final write = opened.source.writes.single;
    expect(write.change, OrganizationChange.addProjectToHost);
    expect(write.input, {'host': 'build', 'project': 'other'});
    expect(find.byKey(const Key('placing-project')), findsOneWidget, reason: 'the placing is followed');
    expect(World.machines.current, opened.attic);
  });

  // Harm: a project with no repository is signed onto a machine that can fetch nothing of it.
  testWidgets('a project with no Git repository yet is not in the choice', (tester) async {
    await _open(tester);
    await _press(tester, _button);
    await _press(tester, find.byKey(const Key('machine-project')));
    expect(find.byKey(const Key('machine-project other')), findsWidgets);
    expect(find.byKey(const Key('machine-project bare')), findsNothing);
  });

  // Harm: a placing that waits for the token is left waiting, or one on another machine is followed from this page.
  testWidgets('a placing that waits on this machine is followed again, one on another is not in the choice', (
    tester,
  ) async {
    final opened = await _open(
      tester,
      view: _view(
        'hana',
        otherOn: 'attic',
        attic: const OrganizationHost(name: 'attic', admins: ['hana'], projects: ['other']),
      ),
      waiting: ['demo', 'other'],
    );
    await _press(tester, _button);
    await _press(tester, find.byKey(const Key('machine-project')));
    expect(find.byKey(const Key('machine-project other')), findsNothing, reason: 'it waits on attic');
    await _press(tester, find.text('demo').hitTestable());
    await _press(tester, _goOn);
    expect(find.byKey(const Key('placing-project')), findsOneWidget);
    expect(find.textContaining('attic').hitTestable(), findsNothing, reason: 'attic is not what is followed');
    expect(opened.source.writes, isEmpty, reason: 'it is on the machine already');
  });

  // Harm: the token is given to another machine from this machine's page.
  testWidgets("a part that waits on another machine is not acted on from this machine's page", (tester) async {
    await _open(
      tester,
      view: _view(
        'hana',
        attic: const OrganizationHost(
          name: 'attic',
          admins: ['hana'],
          projects: ['other'],
          repositories: {
            'other': ['core'],
          },
        ),
      ),
      waiting: ['other'],
    );
    await _press(tester, _button);
    await _chooseOther(tester);
    expect(_confirm, findsOneWidget, reason: 'the choice of what goes on build is open');
    expect(find.byKey(const ValueKey('organization-carry-give-token attic')), findsNothing);
    expect(find.byKey(const ValueKey('organization-carry-give-token build')), findsNothing);
  });

  // Harm: the finder opens another machine's page, or puts the project there.
  testWidgets("the finder leads to the button of the page's machine while another is current", (tester) async {
    final opened = await _open(tester);
    await iChooseTheCommand(tester, _label);
    expect(World.shell.place.machine, opened.build);
    expect(World.shell.place.machineSection, MachineSection.projects);
    await _chooseOther(tester);
    await _press(tester, _confirm);
    expect(opened.source.writes.single.input['host'], 'build');
  });

  // Harm: a person is offered a change of a machine that is not theirs to make.
  for (final (me, who) in [('mia', 'a member of its project'), ('olive', 'an Organization Admin not its admin')]) {
    testWidgets('$who is offered no project to put on the machine', (tester) async {
      await _open(tester, me: me);
      await _expectNothingOffered(tester, '$me does not administer build');
    });
  }

  // Harm: an organization not read counts as one that lets this person change the machine.
  testWidgets('a machine whose organization is not read offers nothing', (tester) async {
    await _open(tester, read: false);
    await _expectNothingOffered(tester, 'the organization is not read');
  });

  // Harm: a project of the organization is put on a machine no card of it names.
  testWidgets("a machine of one's own offers nothing", (tester) async {
    final opened = await _open(tester);
    World.machines.select(opened.own);
    await _show(tester, opened.own);
    await _expectNothingOffered(tester, 'no card names it');
  });

  // Harm: an empty list leaves the person unable to tell whether anything was read, or lets nothing be asked for.
  testWidgets('where every project is carried, the choice says so and goes nowhere', (tester) async {
    final opened = await _open(tester, view: _view('hana', otherOn: 'attic'));
    await _press(tester, _button);
    expect(find.byKey(const Key('machine-project-none')), findsOneWidget);
    expect(find.byKey(const Key('machine-project')), findsNothing);
    expect(_goOn, findsNothing);
    expect(opened.source.writes, isEmpty);
  });

  // Harm: a second signed change is asked for against a state the first one is about to replace.
  testWidgets('while another change is asked for, the button cannot be pressed and the finder says why', (
    tester,
  ) async {
    final opened = await _open(tester);
    final held = Completer<void>();
    opened.source.holdWrites = held.future;
    World.shell.choosePlace(
      const ShellPlace(Section.organization, organization: 'acme', organizationSection: OrganizationSection.projects),
    );
    await World.settle(tester);
    final organization = tester.widget<OrganizationPage>(find.byType(OrganizationPage)).organization;
    await _show(tester, opened.build);
    expect(tester.widget<FilledButton>(_button).onPressed, isNotNull);
    unawaited(organization.write(OrganizationChange.removeProjectFromHost, const {'host': 'build', 'project': 'demo'}));
    await World.settle(tester);
    expect(tester.widget<FilledButton>(_button).onPressed, isNull);
    await iOpenTheCommandFinder(tester);
    await tester.enterText(find.byKey(const Key('command-query')), 'Put a project');
    await World.settle(tester);
    final entry = find.descendant(of: find.byType(Dialog), matching: find.widgetWithText(ListTile, _label));
    expect(entry, findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.textContaining('Another change is still being asked for.')),
      findsOneWidget,
    );
    held.complete();
    await World.settle(tester);
    expect(tester.widget<FilledButton>(_button).onPressed, isNotNull, reason: 'offered again once answered');
  });

  // Harm: the button of a machine that does not answer looks alive and does nothing.
  testWidgets('a machine that does not answer still has a project put on it, as from the project', (tester) async {
    await _open(tester);
    World.backend.absent = const Disconnected('gone');
    World.backend.lose();
    await World.settle(tester);
    expect(find.text('build does not answer.'), findsOneWidget);
    await _press(tester, _button);
    expect(find.byKey(const Key('machine-project')), findsOneWidget);
  });
}
