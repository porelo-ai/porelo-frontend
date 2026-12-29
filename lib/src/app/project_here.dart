import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'host_progress.dart';
import 'machines.dart';
import 'organization_source.dart';
import 'project_origin.dart';

/// Which of a project's repositories lie on one machine, as far as the machine and the organization say it.
class ProjectHere {
  /// Constructor taking the three parts, and whether the machine lists the project's repositories at all.
  const ProjectHere({
    required this.here,
    required this.away,
    required this.unknown,
    required this.listed,
    this.gone = const {},
    this.asRead = false,
  });

  /// Those on the machine.
  final List<Repository> here;

  /// Those not on it.
  final List<Repository> away;

  /// Those nobody says it of: never counted to either side.
  final List<Repository> unknown;

  /// Whether the machine lists every repository named here: without it, how many there are is not known.
  final bool listed;

  /// The names of those on the machine that the project does not name any more.
  final Set<String> gone;

  /// Whether the machine is a person's own, which knows the project as it was when the machine last read it.
  final bool asRead;

  /// How many of the project's repositories are on the machine.
  int get count => here.length - gone.length;

  /// How many repositories the project has, where that is known.
  int? get total => listed ? count + away.length + unknown.length : null;
}

/// The states in which a host says of a repository that it has not taken it.
const _notTaken = {'waiting', 'no-central', 'not-carried'};

/// Which repositories of [project] lie on [machine], of the [origin] it has there.
///
/// [said] is the host's own word on the project, null where it was not read, and [waits] whether the machine waits
/// for something, as its token, before it takes more of it. What the machine says stands before what the organization
/// planned for it. [now] are the repositories the organization's project names now, null where they were not read: a
/// person's own computer lists them as they were when it last read the project.
ProjectHere projectHere({
  required Machine machine,
  required ProjectOnScreen project,
  required ProjectOrigin origin,
  required OrganizationView? view,
  HostProjectProgress? said,
  bool waits = false,
  List<String>? now,
}) {
  final states = project.project.repositoryStates;
  final all = workRepositoriesOf(project.name, states);
  final ofOrganization = origin == ProjectOrigin.organization && view != null;
  if (ofOrganization && !isMachineOf(view, machine) && !project.project.carried) {
    final has = {for (final each in all) each.name};
    return ProjectHere(
      here: all,
      away: [
        for (final name in now ?? const <String>[])
          if (!has.contains(name)) Repository(name: name),
      ],
      unknown: const [],
      listed: now != null && all.isNotEmpty,
      gone: now == null ? const {} : has.difference(now.toSet()),
      asRead: true,
    );
  }
  final named = <String>{
    if (ofOrganization)
      for (final host in view.hosts) ...?host.repositories[project.name],
    for (final row in said?.repositories ?? const <HostRepositoryProgress>[]) row.repository,
  };
  final repositories = [
    ...all,
    for (final name in named)
      if (!states.any((each) => each.name == name) && isAWorkRepository(project.name, name)) Repository(name: name),
  ];
  final host = ofOrganization ? view.hosts.where((each) => each.name == machine.hostCard?.name).firstOrNull : null;
  bool? isHere(Repository repository) {
    final name = repository.name;
    final row = said?.repositories.where((each) => each.repository == name).firstOrNull;
    // One the machine's own list lacks may be gone from the project: only another machine's holding it is told.
    if (all.isNotEmpty && !states.any((each) => each.name == name)) {
      if (row != null && _notTaken.contains(row.state)) return false;
      return ofOrganization && machineOfRepository(view, project.name, name, but: host?.name) != null ? false : null;
    }
    if (repository.carriedHere == false) return false;
    // A machine that waits has only what it has taken, whatever its list says.
    if (waits) return row?.state == 'taken';
    if (repository.carriedHere ?? false) return true;
    if (row != null) {
      // A word of a later host says nothing this window can count.
      return row.state == 'taken' ? true : (_notTaken.contains(row.state) ? false : null);
    }
    if (const {ProjectOrigin.own, ProjectOrigin.standing, ProjectOrigin.notKnown}.contains(origin)) return true;
    if (!ofOrganization) return null;
    // Carried by no machine the organization names: what it holds is not known.
    if (!isMachineOf(view, machine)) return null;
    if (host?.carriesWhole(project.name) ?? false) return true;
    if (host?.repositories[project.name] case final some?) return some.contains(name);
    final on = machineOfRepository(view, project.name, name);
    return on == null ? null : on == host?.name;
  }

  return ProjectHere(
    here: [
      for (final each in repositories)
        if (isHere(each) == true) each,
    ],
    away: [
      for (final each in repositories)
        if (isHere(each) == false) each,
    ],
    unknown: [
      for (final each in repositories)
        if (isHere(each) == null) each,
    ],
    listed: all.isNotEmpty && repositories.length == all.length,
  );
}

/// The machine the organization has put [repository] of [project] on, whole project or alone, leaving out the one named
/// [but]; null where it names none.
String? machineOfRepository(OrganizationView view, String project, String repository, {String? but}) {
  for (final host in view.hosts) {
    if (host.name == but) continue;
    if (host.carriesWhole(project) || (host.repositories[project]?.contains(repository) ?? false)) return host.name;
  }
  // The store may name a machine for the project alone, while no machine's card says what it carries of it.
  final named = view.projects.where((each) => each.name == project).firstOrNull?.host;
  final said = view.hosts.any((host) => host.projects.contains(project) || host.repositories.containsKey(project));
  return said || named == but ? null : named;
}

/// The repositories work is done in on [project]'s page, one row each (walk 10), as the daemon names them.
///
/// Another project's own repository holds its file and planning and is never worked in, so it is not one of them, unless
/// it is the only one. default has no own repository: every one it holds is listed, except a row named default, which
/// an older Porelo answered for the project itself.
List<Repository> workRepositoriesOf(String project, List<Repository> states) => <Repository>[
  for (final each in states)
    if (isAWorkRepository(project, each.name) && (project == defaultProject || !each.own || states.length == 1)) each,
];

/// Whether [repository] may be a row on [project]'s page, whoever names it, the daemon or a host: never a row named
/// default on default's page, which an older Porelo answered for the project itself.
bool isAWorkRepository(String project, String repository) => project != defaultProject || repository != defaultProject;
