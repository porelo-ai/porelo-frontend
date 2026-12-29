import 'fleet_model.dart';
import 'machines.dart';
import 'project_origin.dart';
import 'shell_model.dart';

/// What a project's menu offers everywhere but on the page under My projects, which shows neither work nor environments.
const leftOutOfTheOwnPage = {'project.itsWork', 'project.prepare'};

/// Opens a project's page and says which list the open one belongs to.
class PageProject {
  /// Constructor taking the machines watched and the window's place, and the window's ways to find the watched machine
  /// a page names, to tell where a project belongs and which organization is read, and to go to a place.
  PageProject({
    required this.machines,
    required this.shell,
    required this.pageMachine,
    required this.originOf,
    required this.organization,
    required this.goTo,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is.
  final ShellModel shell;

  /// The machine of the list that [Machine] is, as a page names it.
  final Machine Function(Machine machine) pageMachine;

  /// Where a project on a machine belongs.
  final ProjectOrigin Function(Machine machine, ProjectOnScreen project) originOf;

  /// The name of the organization this computer reads, else null.
  final String? Function() organization;

  /// Goes to a place of the window.
  final void Function(ShellPlace place) goTo;

  /// Opens the page of [project] on [machine]; [onMachine] shows what of it is there, under the machine's projects.
  void open(Machine machine, String project, {bool onMachine = false}) {
    machine = pageMachine(machine);
    // An action on the open page opens it again: it stays the page it is.
    final same = shell.section == Section.project && shell.itemMachine == machine && shell.itemProject == project;
    final there = same ? shell.place.machineSection != null : onMachine;
    if (machines.all.contains(machine)) {
      machines.select(machine);
      machines.watching(machine)?.selectProject(project);
    }
    shell.openProject(machine, project, onMachine: there);
  }

  /// Whether the open page is the one under My projects: only a project of the person's own has one.
  bool isOwnPage(Machine machine, ProjectOnScreen project) =>
      shell.place.machineSection == null && originOf(machine, project) == ProjectOrigin.own;

  /// The list the open page of [project] on [machine] belongs to, or, with [project] gone, was opened from.
  ShellPlace listOf(Machine machine, ProjectOnScreen? project) =>
      (project == null ? shell.place.machineSection == null : isOwnPage(machine, project))
      ? const ShellPlace(Section.projects)
      : ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects);

  /// The list whose row the navigation marks for the open page.
  ShellPlace get list {
    final machine = shell.itemMachine ?? machines.current;
    return listOf(
      machine,
      projectsOnMachine(machines, machine).where((each) => each.name == shell.itemProject).firstOrNull,
    );
  }

  /// The page of all of [project] on [machine]: the organization's, or the person's own under My projects.
  void openGeneral(Machine machine, ProjectOnScreen project) {
    if ((originOf(machine, project), organization()) case (ProjectOrigin.organization, final organization?)) {
      return goTo(
        ShellPlace(
          Section.organization,
          organization: organization,
          organizationSection: OrganizationSection.projects,
          project: project.name,
        ),
      );
    }
    shell.openProject(pageMachine(machine), project.name);
  }
}
