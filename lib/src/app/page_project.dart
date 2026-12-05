import 'package:flutter/foundation.dart' show VoidCallback;

import 'machines.dart';
import 'shell_model.dart';

/// The project's page opened from a machine's: where it came from and where it is, so that its way back is known.
class PageProject {
  /// Constructor taking the machines watched and the window's place, and the window's ways to find the watched machine
  /// a page names, to tell whether the organization lists a project, to go to the projects page, to show an
  /// organization's project page, and to redraw.
  PageProject({
    required this.machines,
    required this.shell,
    required this.pageMachine,
    required this.organizationLists,
    required this.goToProjects,
    required this.showOrganizationProject,
    required this.changed,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is.
  final ShellModel shell;

  /// The machine of the list that [Machine] is, as a page names it.
  final Machine Function(Machine machine) pageMachine;

  /// Whether the organization this computer reads lists the project named.
  final bool Function(String project) organizationLists;

  /// Goes to the projects page.
  final VoidCallback goToProjects;

  /// Shows the page of the organization's project named, and redraws.
  final void Function(String project) showOrganizationProject;

  /// Redraws what shows a project's page.
  final VoidCallback changed;

  /// The machine place a project's page was opened from, where it was: the page is then what of the project is on that
  /// machine, and goes back there.
  ShellPlace? from;

  /// The place the project's page was opened at from [from]: any other way to the page, as the finder's, makes a new
  /// place and forgets the machine.
  ShellPlace? openedAt;

  /// Opens the page of [project] on [machine], coming [from] where it was.
  void open(Machine machine, String project, {ShellPlace? from}) {
    machine = pageMachine(machine);
    // An action on the open page opens it again: it keeps where it came from.
    final same = shell.section == Section.project && shell.itemMachine == machine && shell.itemProject == project;
    if (!same) this.from = from;
    if (machines.all.contains(machine)) {
      machines.select(machine);
      machines.watching(machine)?.selectProject(project);
    }
    shell.openProject(machine, project);
    openedAt = shell.place;
  }

  /// The project's own page, for all of it: the organization's where it lists the project, else its page under My
  /// projects.
  void openGeneral(String project) {
    if (organizationLists(project)) {
      goToProjects();
      showOrganizationProject(project);
      return;
    }
    from = null;
    changed();
  }
}
