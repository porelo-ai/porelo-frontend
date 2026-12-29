import 'package:guided_walk/guided_walk.dart';

import '../app/installation_run.dart' show StartEntry;
import '../app/run_porelo.dart' show runPorelo;
import '../app/identity.dart';
import '../app/host_access.dart';
import '../app/forge_key_check.dart';
import '../app/fleet_backend.dart';
import '../app/run_here.dart';
import '../app/organization_source.dart';
import '../app/egress.dart';
import '../app/agent_inventory.dart';
import '../app/authentication.dart';
import '../app/backups.dart';
import '../app/emergency_stop.dart';
import '../app/start_work.dart';
import '../app/vault.dart';
import '../app/widening.dart';
import '../app/work_held.dart';
import '../app/gate.dart';
import '../app/host_readiness.dart';
import '../app/logs.dart';
import '../app/notifications.dart';
import '../app/machines.dart';
import '../app/narrowing.dart';
import '../app/newer_version.dart';
import '../app/operations.dart';
import '../app/connections.dart';
import '../app/project_deletion.dart';
import '../app/session.dart';
import '../app/task_view.dart' show TaskViews;
import 'organization_access_dialogs.dart';
import '../app/settings.dart';
import '../app/shell_model.dart';

import '../app/block_window.dart';

import 'pick_a_file.dart';

/// What a building block's directory is chosen with: the desktop's folder dialog, stood in for in tests.
PickAFolder pickABlocksDirectory = pickFolderWithTheDesktop;

/// What a building block's file to open is chosen with: the desktop's dialog, stood in for in tests.
Future<String?> Function() openABlocksFile = openWithoutGuard;

/// What the place of a building block's new file is chosen with: the desktop's dialog, stood in for in tests.
Future<String?> Function({String? suggestedName}) placeABlocksFile = saveWithoutGuard;

/// What the frame renders and acts on, handed to the shell as one object.
class ShellServices {
  /// Constructor taking everything the frame renders and acts on.
  const ShellServices({
    required this.machines,
    required this.shell,
    required this.settings,
    required this.operations,
    required this.logs,
    required this.gate,
    required this.notifications,
    required this.egress,
    required this.widening,
    required this.starting,
    required this.inventory,
    required this.stopping,
    required this.vault,
    required this.newerVersion,
    required this.sessions,
    required this.views,
    required this.deleting,
    required this.readiness,
    required this.authentication,
    required this.connections,
    this.settingsDropped = false,
    this.organizationSource,
    this.hostConnections,
    this.connectionsFor,
    this.forgeKeyCheck,
    this.hostAccess,
    this.identity,
    this.pickAFile = pickWithTheDesktop,
    this.pickAFolder = pickFolderWithTheDesktop,
    this.runGitHere = runHere,
    this.startAsRoot,
    this.thisComputer = thisComputersPorelo,
    this.poreloHere = runPorelo,
    required this.backups,
    required this.narrowing,
    required this.held,
    this.blocks,
    this.walk,
  });

  /// The guided walk, in a development build started with one: shown again from the top bar once
  /// it was put away.
  final WalkSession? walk;

  /// Whether this start dropped settings from before the organization model, which the person is told once.
  final bool settingsDropped;

  /// Optional rehearsal feedback; production starts provide their own flow.

  /// Where the organization is read and changed, absent while this computer reads none.
  final OrganizationSource? organizationSource;

  /// This person's connection to each host of the organization, absent while this computer reads none.
  final HostConnections? hostConnections;

  /// Makes the connections from the organization read here, where [hostConnections] gives none.
  final HostConnections Function(Organization organization)? connectionsFor;

  /// Whether the person's key is listed on their central forge account, absent until supplied.
  final ForgeKeyCheck? forgeKeyCheck;

  /// Who may prepare a host and what goes to the organization, given to host setup and its dialogs.
  final HostAccess? hostAccess;

  /// The local card, absent where nothing reads it.
  final IdentityModel? identity;

  /// The project-scoped Core and host adapters, supplied once their contracts are served.

  /// Every machine being watched, and which one is being acted on.
  final Machines machines;

  /// Where you are, what is open and what the finder is showing.
  final ShellModel shell;

  /// How the interface looks.
  final Settings settings;

  /// What this session has run.
  final Operations operations;

  /// What this session is reading.
  final Logs logs;

  /// What is waiting at the gate of the project being looked at.
  final Gate gate;

  /// What gets told to somebody who is not looking at the window.
  final Notifications notifications;

  /// What the project being looked at may reach.
  final Egress egress;

  /// Letting work that is already running reach something new.
  final Widening widening;

  /// Starting work.
  final StartWork starting;

  /// What agents are installed on the machine being watched.
  final AgentInventory inventory;

  /// Cutting every form of access at once.
  final EmergencyStop stopping;

  /// What the vault holds.
  final Vault vault;

  /// Whether a newer build has been installed underneath this one.
  final NewerVersion newerVersion;

  /// The shells somebody has open inside running work.
  final Sessions sessions;

  /// The views of tasks' screens this window opened.
  final TaskViews views;

  /// Removing what Porelo built for a project.
  final ProjectDeletion deleting;

  /// Whether the machine being acted on can run anything.
  final HostReadiness readiness;

  /// What the machine being acted on can authenticate against.
  final Authentication authentication;

  /// How a machine connects out.
  final Connections connections;

  /// Asks the desktop for a file of this computer. Replaced in tests, which have no desktop.
  final PickAFile pickAFile;

  /// Asks the desktop for a folder of this computer, the clone a waiting push is fetched into. Replaced in tests.
  final PickAFolder pickAFolder;

  /// Runs git on this computer, to check a clone a waiting push is fetched into. Replaced in tests.
  final RunHere runGitHere;

  /// Starts a program that runs on a machine as root or as its login there; null for a real one. Replaced in tests.
  final StartEntry? startAsRoot;

  /// This computer's own Porelo, not yet opened, for a carry to a host. Replaced in tests, which have no socket.
  final CarryingBackend Function() thisComputer;

  /// Runs this computer's `porelo`, on Windows in the WSL distribution that is this computer.
  final RunHere poreloHere;

  /// What has been backed up of the project being looked at.
  final Backups backups;

  /// Taking a name back from work that is already running.
  final Narrowing narrowing;

  /// What the work being looked at holds that never reached the gate.
  final WorkHeld held;

  /// The building blocks compiled in, absent in a window built without any.
  final BlockWindow? blocks;
}
