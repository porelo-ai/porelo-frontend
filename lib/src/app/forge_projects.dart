import 'package:porelo_frontend/client.dart' show ReachedRepository;

import 'fleet_model.dart';
import 'machines.dart';
import 'start_work.dart' show sameAddress;

/// A project on a machine, as the person is offered it to open.
typedef MachineProject = ({Machine machine, ProjectOnScreen project});

/// Whether [address] is [repository]'s, host included, in either form the forge gives.
bool isTheRepository(ReachedRepository repository, String address) =>
    sameAddress(address, repository.https) ||
    switch (repository.ssh) {
      final ssh? => sameAddress(address, ssh),
      null => false,
    };

/// Whether [project] works on [repository]: by its own address given by [addressOf], or by one of its repositories.
bool _worksOn(ProjectOnScreen project, ReachedRepository repository, String Function(String project) addressOf) =>
    isTheRepository(repository, addressOf(project.name)) ||
    project.project.repositoryStates.any((each) => isTheRepository(repository, each.upstream));

/// The projects, on the machines listed, that work on [repository], a project's own address given by [addressOf].
List<MachineProject> projectsOfRepository(
  Machines machines,
  ReachedRepository repository, {
  required String Function(String project) addressOf,
}) => <MachineProject>[
  for (final machine in listedMachines(machines))
    for (final project in projectsOnMachine(machines, machine))
      if (_worksOn(project, repository, addressOf)) (machine: machine, project: project),
];

/// The names of the watched machines on which [repository] is worked on, a project's own address given by [addressOf].
List<String> machinesWorkingOn(
  Machines machines,
  ReachedRepository repository, {
  required String Function(String project) addressOf,
}) => <String>[
  for (final machine in machines.all)
    if ((machines.watching(machine)?.projects ?? const <ProjectOnScreen>[]).any(
      (project) => _worksOn(project, repository, addressOf),
    ))
      machine.name,
];
