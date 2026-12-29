import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'machines.dart';
import 'organization_source.dart';
import 'project_here.dart';
import 'project_origin.dart';
import 'shown_address.dart' show saidShown;

/// How a project comes to this computer: why it cannot now, whether it is on its way, why it did not come the last time,
/// what came with it, and what brings it, with the repositories a page shows as missing.
typedef GetProjectHere = ({
  String? whyNot,
  bool busy,
  String? refused,
  String? came,
  Set<String> requested,
  void Function([List<String> missing]) get,
});

/// What brings a project to this computer, on its page and in its row.
const getOnThisMachine = 'Get it on this machine';

/// What brings [missing] repositories of a project to this computer.
String getMissingOnThisMachine(int missing) => missing == 1 ? getOnThisMachine : 'Get these $missing on this machine';

/// Said where one repository is asked for: a project is read whole, so none comes alone.
const getsAllMissing = 'With every other one missing here';

String _came(Machine machine, String project, List<String> names) {
  final on = 'on ${machine.name} now';
  return switch (names) {
    [] => '',
    [final one] => '$one is $on.',
    [...final rest, final last] => '${rest.join(', ')} and $last are $on.',
  };
}

/// Whether [project] of [organization] can be brought to this computer: null where that is not offered, else why it
/// cannot be now, empty where it can.
///
/// It is offered to who works in the project, on a computer that is none of the organization's machines and does not
/// have the project. A machine of the organization is given projects by its Machine Admin instead.
/// With [missing] it is offered for what the project's reading here lacks, so also where the project is here.
String? gettingHere(Machines machines, Organization organization, String project, {bool missing = false}) {
  final machine = thisMachine(machines);
  final view = organization.view;
  final listed = view?.projects.where((each) => each.name == project).firstOrNull;
  if (machine == null || view == null || listed == null) return null;
  if (!view.holdsRoles || !listed.admins.contains(view.me) && !listed.members.contains(view.me)) return null;
  if (view.saysNoRepository(listed) || isMachineOf(view, machine)) return null;
  final fleet = machines.watching(machine);
  if (fleet == null || fleet.reachability != Reachability.connected || fleet.projectsReadAt == null) {
    return '${machine.name} does not answer now.';
  }
  final here = projectsOnMachine(machines, machine).where((each) => each.listed && each.name == project).firstOrNull;
  if (here != null) {
    return switch (projectOrigin(machine, here, organization)) {
      ProjectOrigin.own => '${machine.name} has another project called $project.',
      ProjectOrigin.notKnown =>
        '${machine.name} has a project called $project, and whether it is this one is not known now.',
      _ when !missing => null,
      _ => view.stale ? 'The organization cannot be read now.' : '',
    };
  }
  return view.stale ? 'The organization cannot be read now.' : '';
}

/// This computer among [machines], or null where it is not listed.
Machine? thisMachine(Machines machines) => machines.all.where((each) => each.isHere).firstOrNull;

/// Brings an organization's project to a person's own computer, or reads it there anew, without starting work.
class ProjectGetting extends ChangeNotifier {
  /// Constructor taking the machines watched.
  ProjectGetting(this._machines);

  final Machines _machines;
  final _running = <(Machine, String)>{};
  final _refused = <(Machine, String), String>{};
  final _arrived = <(Machine, String), String>{};
  final _requested = <(Machine, String), Set<String>>{};
  bool _gone = false;

  /// Whether [project] is being read on [machine].
  bool busy(Machine machine, String project) => _running.contains((machine, project));

  /// Why [project] was not brought to [machine] the last time, in words; null where it was, or none was asked.
  String? refused(Machine machine, String project) => _refused[(machine, project)];

  /// What the last reading of [project] brought to [machine], in words; null where nothing new came.
  String? came(Machine machine, String project) => _arrived[(machine, project)];

  /// The rows clicked for the last getting of [project] on [machine]; empty for the whole project.
  Set<String> requested(Machine machine, String project) => _requested[(machine, project)] ?? const {};

  Set<String>? _has(Machine machine, String project) {
    final there = projectsOnMachine(
      _machines,
      machine,
    ).where((each) => each.listed && each.name == project).firstOrNull;
    if (there == null || !there.canBeActedOn) return null;
    return {for (final each in workRepositoriesOf(project, there.project.repositoryStates)) each.name};
  }

  /// Has [machine] read [project] anew from the organization and keep it. It is there afterwards with every one of
  /// [repositories], or [refused] says why not. [requested] keeps the clicked rows so a refusal can stand there;
  /// empty, the whole project was asked for.
  Future<void> get(
    Machine machine,
    String project, {
    List<String> repositories = const [],
    List<String> requested = const [],
  }) async {
    if (_gone) return;
    final fleet = _machines.watching(machine);
    final which = (machine, project);
    if (fleet == null || !_running.add(which)) return;
    _requested[which] = Set.unmodifiable(requested);
    _refused.remove(which);
    _arrived.remove(which);
    final before = _has(machine, project);
    notifyListeners();
    var why = '';
    try {
      // The machine reads the project before it looks at the image, so a refusal of the image alone leaves it read.
      await for (final step in fleet.backend.prepare(project, dryRun: true)) {
        if (step.isResult && !step.built && step.outcome != 'PREVIEWED') {
          why = step.detail.isEmpty ? step.outcome! : step.detail;
        }
      }
    } on Object catch (error) {
      why = _said(error);
    }
    if (_gone) return;
    try {
      await fleet.refresh(quietly: true);
    } on Object catch (error) {
      if (why.isEmpty) why = _said(error);
    }
    final has = _has(machine, project);
    if (has != null) {
      final came = before == null
          ? '$project is on ${machine.name} now.'
          : _came(machine, project, [...has.difference(before)]..sort());
      if (came.isNotEmpty) _arrived[which] = came;
    }
    if (has == null || !has.containsAll(repositories)) {
      _refused[which] = why.isEmpty
          ? '${machine.name} read $project again, and it is as before.'
          : '${machine.name} could not read $project: ${saidShown(why)}';
    }
    _running.remove(which);
    if (!_gone) notifyListeners();
  }

  static String _said(Object error) => switch (error) {
    DaemonRefusal(:final parameters, :final name) => '${parameters['message'] ?? parameters['detail'] ?? name}',
    _ => '$error',
  };

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}
