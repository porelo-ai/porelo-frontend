import 'fleet_model.dart';
import 'forge_connection.dart';
import 'machines.dart';

/// A project on a machine, as the person is offered it to open.
typedef MachineProject = ({Machine machine, ProjectOnScreen project});

/// The projects, on the machines listed, that work on the repository called [fullName] of [entry]'s forge: by the
/// project's own address given by [addressOf], or by the upstream of one of its repositories.
List<MachineProject> projectsOfRepository(
  Machines machines,
  ForgeEntry entry,
  String fullName, {
  required String Function(String project) addressOf,
}) => <MachineProject>[
  for (final machine in listedMachines(machines))
    for (final project in projectsOnMachine(machines, machine))
      if ((forgeHoldsUrl(entry, addressOf(project.name)) && fullNameOf(addressOf(project.name)) == fullName) ||
          project.project.repositoryStates.any(
            (repository) => forgeHoldsUrl(entry, repository.upstream) && fullNameOf(repository.upstream) == fullName,
          ))
        (machine: machine, project: project),
];

/// The names of the watched machines on which the repository called [fullName] of [entry]'s forge is worked on, by a
/// project's own address given by [addressOf] or by the upstream of one of its repositories.
List<String> machinesWorkingOnAt(
  Machines machines,
  ForgeEntry entry,
  String fullName, {
  required String Function(String project) addressOf,
}) => [
  for (final machine in machines.all)
    if ((machines.watching(machine)?.projects ?? const <ProjectOnScreen>[]).any(
      (project) =>
          (forgeHoldsUrl(entry, addressOf(project.name)) && fullNameOf(addressOf(project.name)) == fullName) ||
          project.project.repositoryStates.any(
            (repository) => forgeHoldsUrl(entry, repository.upstream) && fullNameOf(repository.upstream) == fullName,
          ),
    ))
      machine.name,
];

/// The watched machines on which the repository called [fullName] is worked on, or holds the settings of a project:
/// by name, nothing else.
List<String> machinesWorkingOn(
  Machines machines,
  String fullName, {
  required String Function(String project) addressOf,
}) => <String>[
  for (final machine in machines.all)
    if ((machines.watching(machine)?.projects ?? const <ProjectOnScreen>[]).any(
      (each) =>
          fullNameOf(addressOf(each.name)) == fullName ||
          each.project.repositoryStates.any((repository) => fullNameOf(repository.upstream) == fullName),
    ))
      machine.name,
];
