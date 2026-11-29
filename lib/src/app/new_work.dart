import 'fleet_model.dart';
import 'machines.dart';

import 'package:porelo_frontend/client.dart' show defaultProject;

/// Starts new work: on which machine first, where more than one answers, then in which project, or in none, as
/// work in the Default project is every machine's. Asked on a machine that carries one project besides Default, the
/// project is known: the form opens in it, with a way to another, which asks again.
class NewWork {
  /// Constructor taking the machines watched.
  NewWork(this.machines);

  /// The machines watched, of which those that answer are offered.
  final Machines machines;

  /// Starts new work on [on], or on the machine [askWhere] chooses among those that answer; in the project
  /// [askWhichProject] chooses among those listed there, except one [takesNoWork] on that machine. Work in Default
  /// starts by [startInDefault], in another project by [startWork], which calls its `onChangeProject` where the person
  /// asks for another project. Nothing more once [stillThere] says the window went.
  Future<void> start({
    Machine? on,
    bool askTheProject = false,
    required Future<Machine?> Function(List<Machine> answering) askWhere,
    required Future<String?> Function(Machine where, List<ProjectOnScreen> projects) askWhichProject,
    required bool Function(Machine machine, String project) takesNoWork,
    required void Function(Machine machine) notWatchedYet,
    required Future<void> Function() startInDefault,
    required Future<void> Function({void Function()? onChangeProject}) startWork,
    required bool Function() stillThere,
  }) async {
    final answering = <Machine>[
      for (final machine in machines.all)
        if (machines.watching(machine)?.reachability == Reachability.connected) machine,
    ];
    if (answering.isEmpty) return;
    var where = on ?? (answering.length == 1 ? answering.single : null);
    where ??= await askWhere(answering);
    if (where == null || !stillThere()) return;
    machines.select(where);
    final fleet = machines.watching(where);
    if (fleet == null) return notWatchedYet(where);
    final projects = <ProjectOnScreen>[
      for (final project in fleet.projects)
        // One its machine waits for the token for takes no work there, however it is listed.
        if (project.name != defaultProject &&
            (project.canBeActedOn || project.project.carried) &&
            !takesNoWork(where, project.name))
          project,
    ];
    final known = on != null && !askTheProject && projects.length == 1;
    final chosen = projects.isEmpty
        ? defaultProject
        : known
        ? projects.single.name
        : await askWhichProject(where, projects);
    if (chosen == null || !stillThere()) return;
    // Default is default, which a machine need not list among its projects.
    if (chosen == defaultProject) return startInDefault();
    fleet.selectProject(chosen);
    var another = false;
    await startWork(onChangeProject: known ? () => another = true : null);
    if (another && stillThere() && machines.all.contains(where)) {
      await start(
        on: where,
        askTheProject: true,
        askWhere: askWhere,
        askWhichProject: askWhichProject,
        takesNoWork: takesNoWork,
        notWatchedYet: notWatchedYet,
        startInDefault: startInDefault,
        startWork: startWork,
        stillThere: stillThere,
      );
    }
  }
}
