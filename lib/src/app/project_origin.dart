import 'package:porelo_frontend/client.dart' show defaultProject;

import 'fleet_model.dart';
import 'machines.dart';
import 'organization_source.dart';
import 'start_work.dart' show sameAddress;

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

  /// Not known whether it is an organization's: what would tell was not read, or is missing.
  notKnown,
}

/// Where [project] on [machine] belongs, as the machine and [organization], the one this computer reads, say it.
///
/// The name alone puts no project into the organization: on a machine that is none of its own, the project is the
/// organization's only where it comes from the repository the organization names for it.
ProjectOrigin projectOrigin(Machine machine, ProjectOnScreen project, Organization? organization) =>
    _judged(machine, project, organization).origin;

/// Why it is not known whether [project] on [machine] is an organization's; null where that is known.
String? whyOriginNotKnown(Machine machine, ProjectOnScreen project, Organization? organization) =>
    _judged(machine, project, organization).why;

({ProjectOrigin origin, String? why}) _judged(Machine machine, ProjectOnScreen project, Organization? organization) {
  if (project.name == defaultProject) return (origin: ProjectOrigin.standing, why: null);
  final carried = project.project.carried || project.project.hostState != null;
  final notItsOwn = (origin: carried ? ProjectOrigin.otherOrganization : ProjectOrigin.own, why: null);
  // What a host carries is an organization's in any case; only the person's own could be claimed wrongly.
  ({ProjectOrigin origin, String? why}) notKnown(String why) =>
      carried ? notItsOwn : (origin: ProjectOrigin.notKnown, why: why);
  if (organization == null || organization.noOrganization) return notItsOwn;
  final view = organization.view;
  if (view == null) {
    return notKnown(
      organization.problem == null ? 'the organization is still being read' : 'the organization could not be read',
    );
  }
  final listed = view.projects.where((each) => each.name == project.name).firstOrNull;
  if (listed == null) return notItsOwn;
  if (isMachineOf(view, machine)) return (origin: ProjectOrigin.organization, why: null);
  if (view.saysNoRepository(listed)) return notItsOwn;
  final here = project.project.repositoryStates.where((each) => each.own).firstOrNull?.upstream ?? '';
  if (here.isEmpty) return notKnown('the machine names no address for it');
  return switch (organization.addressOf(project.name)) {
    null => notKnown('its address in the organization is still being read'),
    KnownAddress(problem: _?) => notKnown('its address in the organization could not be read'),
    KnownAddress(:final address?) when address.isNotEmpty =>
      sameAddress(here, address) ? (origin: ProjectOrigin.organization, why: null) : notItsOwn,
    _ => notItsOwn,
  };
}

/// Whether [project], on this very computer's [machine], is surely in no organization, by an [organization] read anew.
///
/// False wherever that is not known: another machine's account may read an organization of its own, a reading that failed
/// or is stale tells nothing, and a name the organization uses too is the organization's.
Future<bool> surelyInNoOrganization(
  Machines machines,
  Machine machine,
  String project,
  Organization? organization,
) async {
  if (!machine.isHere || organization == null) return false;
  // The person asked for no reading, so none asks them for a token.
  await askingForNoToken(organization.refresh);
  // Where a later read took this one's place, only its answer counts.
  await organization.newestRead();
  final view = organization.view;
  if (!organization.noOrganization) {
    if (view == null || view.stale || organization.problem != null) return false;
    if (view.projects.any((each) => each.name == project)) return false;
  }
  final here = projectsOnMachine(machines, machine).where((each) => each.name == project).firstOrNull;
  return here != null && projectOrigin(machine, here, organization) == ProjectOrigin.own;
}

/// Whether [machine] is one [view]'s organization names.
bool isMachineOf(OrganizationView view, Machine machine) => view.hosts.any((host) => _isIt(machine, host));

/// Whether [machine] is [host]: its key tells it from another organization's machine of that name.
bool _isIt(Machine machine, OrganizationHost host) {
  final card = machine.hostCard;
  return card != null && card.name == host.name && (host.hostKey == null || host.hostKey == card.hostKey);
}

/// A project and the one machine it lies on.
typedef OwnProject = ({Machine machine, ProjectOnScreen project});

/// Every project of the person's own on the machines connected now, a row for each machine that holds one.
List<OwnProject> ownProjects(Machines machines, Organization? organization) => <OwnProject>[
  for (final (:machine, :project) in _listedNow(machines))
    if (projectOrigin(machine, project, organization) == ProjectOrigin.own) (machine: machine, project: project),
];

/// Every project on the machines connected now that may be the person's own or an organization's, and why that is not
/// known.
List<({Machine machine, ProjectOnScreen project, String why})> projectsNotKnown(
  Machines machines,
  Organization? organization,
) => [
  for (final (:machine, :project) in _listedNow(machines))
    if (whyOriginNotKnown(machine, project, organization) case final why?)
      (machine: machine, project: project, why: why),
];

/// What this computer is called among the machines a project lies on.
const thisMachineWords = 'this machine';

/// The machines [project] of [organization] lies on, or [repository] of it: *this machine* first, then those the
/// organization names, then the person's others this window is connected to.
///
/// A machine the organization does not name counts only where its own list has the project from the repository the
/// organization names, and [repository] in it.
List<String> machinesWith(Machines machines, Organization organization, String project, {String? repository}) {
  final view = organization.view;
  if (view == null) return const [];
  final others = [
    for (final each in _listedNow(machines))
      if (each.project.name == project &&
          !each.project.project.carried &&
          !isMachineOf(view, each.machine) &&
          (repository == null ||
              each.project.project.repositoryStates.any(
                (state) => state.name == repository && state.carriedHere != false,
              )) &&
          projectOrigin(each.machine, each.project, organization) == ProjectOrigin.organization)
        each.machine,
  ];
  return <String>{
    if (others.any((machine) => machine.isHere)) thisMachineWords,
    ...repository == null ? view.machinesOf(project) : [?view.machineOf(project, repository)],
    for (final machine in others)
      if (!machine.isHere) machine.name,
  }.toList();
}

Iterable<OwnProject> _listedNow(Machines machines) => [
  for (final machine in listedMachines(machines))
    if (_connected(machines, machine))
      for (final project in projectsOnMachine(machines, machine))
        if (project.listed) (machine: machine, project: project),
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
