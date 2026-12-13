import 'fleet_model.dart';
import 'forge.dart';
import 'forge_connection.dart';
import 'machine_binding.dart';
import 'organization_source.dart';
import 'project_workspace.dart';

/// Opening a project's repository at its forge: its address read from the organization, the forge set up here that
/// holds it, its token reached, and the repository and the person's login read, for the page that shows changes
/// waiting on the machine.
class ProjectForge {
  /// Constructor taking the forges set up here.
  ProjectForge(this.forges);

  /// The forges set up in the window.
  final ForgeConnection forges;

  /// Why [known] leads to no forge set up here, or null where it leads to one.
  String? whyNoForgeFor(KnownAddress known) {
    if (known.problem case final problem?) return 'its address could not be read: $problem';
    final url = known.address;
    if (url == null || url.isEmpty) return 'it has no address yet';
    if (fullNameOf(url) == null) return 'its repository is not on a forge';
    if (forges.holding(url) == null) {
      return 'its repository is on ${hostOf(url) ?? 'a forge'}, which is not set up here';
    }
    return null;
  }

  /// Opens the project selected on [fleet] at its forge, its address read from [organization]: what stands in the
  /// way is said on the machine, else [show] is given the binding, named for the machine [machineName] answers once
  /// the forge answered. Nothing is shown once [stillThere] says the window went.
  Future<void> open(
    FleetModel fleet, {
    required Organization? organization,
    required String Function() machineName,
    required bool Function() stillThere,
    required Future<void> Function(MachineBinding binding) show,
  }) async {
    final name = fleet.selectedProject?.name;
    if (name == null || organization == null) return;
    final known = await organization.readAddress(name);
    if (whyNoForgeFor(known) case final why?) {
      fleet.say('$name: $why.');
      return;
    }
    final url = known.address!;
    final entry = forges.holding(url);
    final fullName = fullNameOf(url);
    if (entry == null || fullName == null) return;
    final reached = await forges.reach(entry);
    if (reached == null) {
      fleet.say(
        entry.gitByKey && !entry.pageToken
            ? keyOnlyWords(entry)
            : 'No token is kept for ${entry.name} on this computer. Give it one in Central forges.',
      );
      return;
    }
    final ForgeRepository repository;
    final String login;
    final ProjectWorkspace workspace;
    try {
      repository = await reached.forge.repository(fullName);
      login = (await reached.forge.whoAmI()).login;
      workspace = forges.workspaceWith(entry, repository, reached.token);
    } on ForgeRefused catch (refused) {
      fleet.say(refused.words);
      return;
    } on WorkspaceRefused catch (refused) {
      fleet.say(refused.words);
      return;
    }
    if (!stillThere()) return;
    await show(MachineBinding(reached.forge, workspace, fleet.backend, machineName: machineName(), login: login));
  }
}
