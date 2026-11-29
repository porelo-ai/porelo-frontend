import 'fleet_model.dart';
import 'machines.dart';

/// Reading everything the window shows again, in its order: the person's identity, the organization and the hosts
/// it lists, the forges each machine keeps, the planning not reached, this computer's identities, the keys a host
/// admin is offered, then every machine that answers, one after the other, and the vault of the machine the tools
/// act on last.
class WindowReadAll {
  /// Constructor taking the machines watched.
  WindowReadAll(this.machines);

  /// The machines watched, each that answers read again.
  final Machines machines;

  /// Reads again; [quietly] for the timer's read, which leaves the organization, the forges' records, the planning
  /// and this computer's identities alone and reads every machine quietly. Each step is given by the window; a step
  /// that is null is not taken. Nothing more once [stillThere] says the window went.
  Future<void> readAll({
    required bool quietly,
    required Future<void> Function()? loadIdentity,
    required Future<void> Function() refreshOrganization,
    required void Function() organizationRead,
    required void Function() askForgeRecordsAgain,
    required void Function()? reachPlanning,
    required void Function() readIdentitiesHere,
    required Future<void> Function() readHostAccessAgain,
    required FleetModel? Function() actedOn,
    required Future<void> Function() readTheToolsVault,
    required bool Function() stillThere,
  }) async {
    if (loadIdentity != null) await loadIdentity();
    if (!stillThere()) return;
    // refresh() first forgets the answers it kept; the quiet timer leaves the store alone.
    if (!quietly) {
      await refreshOrganization();
      if (!stillThere()) return;
      organizationRead();
    }
    // What each machine keeps of its own forges is asked anew, so one set up on a machine itself shows.
    if (!quietly) askForgeRecordsAgain();
    // Planning not reached at the start, as a planner installed or answering since, is looked for again.
    if (!quietly) reachPlanning?.call();
    // Asked by hand: what this computer's vault keeps is read again too, a read that failed included.
    if (!quietly) readIdentitiesHere();
    // A key loaded into the agent, or revoked, since the last read changes what a host admin is offered.
    await readHostAccessAgain();
    if (!stillThere()) return;
    for (final machine in machines.all.toList()) {
      if (!machines.all.contains(machine)) continue;
      final fleet = machines.watching(machine);
      if (fleet == null || fleet.reachability != Reachability.connected) continue;
      await fleet.refresh(quietly: quietly || fleet != actedOn());
      if (!stillThere()) return;
    }
    if (!stillThere()) return;
    await readTheToolsVault();
  }
}
