import 'package:porelo_frontend/client.dart' show defaultProject;

import 'fleet_model.dart';
import 'machines.dart';
import 'organization_source.dart';

/// Where a project on a machine belongs.
enum ProjectOrigin {
  /// The machine's own Default, for work in no project.
  standing,

  /// A project of the organization this computer reads.
  organization,

  /// A project of an organization this computer does not read now.
  otherOrganization,

  /// The person's own, in no organization.
  own,
}

/// Where [project] on [machine] belongs, as the machine and [view], the organization this computer reads, say it.
///
/// The name alone puts no project into the organization: a machine that is none of its own may hold another of that
/// name, its own or another organization's.
ProjectOrigin projectOrigin(Machine machine, ProjectOnScreen project, OrganizationView? view) {
  if (project.name == defaultProject) return ProjectOrigin.standing;
  final carried = project.project.carried || project.project.hostState != null;
  final listed = view?.projects.any((each) => each.name == project.name) ?? false;
  final itsMachine = view?.hosts.any((host) => _isIt(machine, host)) ?? false;
  if (listed && itsMachine) return ProjectOrigin.organization;
  return carried ? ProjectOrigin.otherOrganization : ProjectOrigin.own;
}

/// Whether [machine] is [host]: its key tells it from another organization's machine of that name.
bool _isIt(Machine machine, OrganizationHost host) {
  final card = machine.hostCard;
  return card != null && card.name == host.name && (host.hostKey == null || host.hostKey == card.hostKey);
}

/// A project of the person's own and the one machine it lies on.
typedef OwnProject = ({Machine machine, ProjectOnScreen project});

/// Every project of the person's own on the machines connected now, a row for each machine that holds one.
List<OwnProject> ownProjects(Machines machines, OrganizationView? view) => <OwnProject>[
  for (final machine in listedMachines(machines))
    if (_connected(machines, machine))
      for (final project in projectsOnMachine(machines, machine))
        if (project.listed && projectOrigin(machine, project, view) == ProjectOrigin.own)
          (machine: machine, project: project),
];

/// The machines whose own projects are not shown, each with whether its projects are still being read.
List<({Machine machine, bool reading})> machinesNotShown(Machines machines) => [
  for (final machine in listedMachines(machines))
    if (!_connected(machines, machine) && !machines.lacksPorelo(machine))
      (machine: machine, reading: _reading(_fleet(machines, machine))),
];

FleetModel? _fleet(Machines machines, Machine machine) =>
    machines.all.contains(machine) ? machines.watching(machine) : null;

bool _connected(Machines machines, Machine machine) {
  final fleet = _fleet(machines, machine);
  return fleet != null && fleet.reachability == Reachability.connected && _read(fleet);
}

/// Whether the machine gave its projects on this connection: its work alone may be known without them.
bool _read(FleetModel fleet) => fleet.listRead && fleet.projectsReadAt != null;

bool _reading(FleetModel? fleet) =>
    fleet != null &&
    (fleet.reachability == Reachability.connecting || fleet.reachability == Reachability.connected && !_read(fleet));
