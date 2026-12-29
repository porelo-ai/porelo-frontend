import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

void main() {
  // Harm: a window opened again shows another project, or none, where a project of the organization stood.
  test("the place of an organization's project is kept and marks its list", () {
    final shell = ShellModel();
    const place = ShellPlace(
      Section.organization,
      organization: 'acme',
      organizationSection: OrganizationSection.projects,
      project: 'web shop',
    );
    shell.choosePlace(place);
    expect(shell.navigation['project'], 'web shop');
    expect(place.list.key, 'organization acme projects');
    expect(place.key, isNot(place.list.key));
    expect(place.kind, isNot(contains('web')));
  });

  // Harm: a page left on another machine can show one target while commands act on the current one.
  test('legacy and finder navigation release explicit item selection', () {
    final shell = ShellModel();
    addTearDown(shell.dispose);
    const machine = Machine(name: 'first', socketPath: '/first');
    shell.openProject(machine, 'checkout');
    shell.goTo(Section.project);
    expect(shell.itemMachine, isNull);
    expect(shell.itemProject, isNull);
    shell.openProject(machine, 'checkout');
    shell.show('project.messages', section: Section.project);
    expect(shell.itemMachine, isNull);
    expect(shell.itemProject, isNull);
  });

  // Harm: a window opened again shows another project, or none, where one stood.
  test('the page of a project stands again after a restart', () {
    const machine = Machine(name: 'first', socketPath: '/first');
    ShellModel reopened(ShellModel before) => ShellModel()..restoreNavigation(before.navigation, [machine], machine);
    for (final onMachine in [true, false]) {
      final again = reopened(ShellModel()..openProject(machine, 'checkout', onMachine: onMachine));
      expect(again.section, Section.project);
      expect(again.itemProject, 'checkout');
      expect(again.place.machineSection, onMachine ? MachineSection.projects : null);
    }
    const place = ShellPlace(
      Section.organization,
      organization: 'acme',
      organizationSection: OrganizationSection.projects,
      project: 'web shop',
    );
    final again = reopened(ShellModel()..choosePlace(place));
    expect(again.place.key, place.key);
    // Porelo's kept state cannot say that it is gone; a checked one can.
    again.checkOrganization('acme');
    expect(again.place.key, place.key);
    again.checkOrganization('acme', projects: {'demo'});
    expect(again.place.key, place.list.key);
  });
}
