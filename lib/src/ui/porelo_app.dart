import 'shell_services.dart';

import 'package:flutter/material.dart';
import 'package:guided_walk/guided_walk.dart';

import 'theme.dart';

import 'shell.dart';
import 'zoom.dart';
import '../app/egress.dart';
import '../app/product.dart';
import '../app/agent_inventory.dart';
import '../app/authentication.dart';
import '../app/backups.dart';
import '../app/emergency_stop.dart';
import '../app/forge_connection.dart';
import '../app/start_work.dart';
import '../app/templates.dart';
import '../app/vault.dart';
import '../app/widening.dart';
import '../app/work_held.dart';
import '../app/gate.dart';
import '../app/host_access.dart';
import '../app/identity.dart';
import '../app/host_readiness.dart';
import '../app/logs.dart';
import '../app/machines.dart';
import '../app/narrowing.dart';
import '../app/newer_version.dart';
import '../app/notifications.dart';
import '../app/operations.dart';
import '../app/connections.dart';
import 'organization_access_dialogs.dart' show thisComputersPorelo;
import 'pick_a_file.dart';
import '../app/run_here.dart';
import '../app/fleet_backend.dart';
import 'walk_texts.dart';
import '../app/project_deletion.dart';
import '../app/session.dart';
import '../app/settings.dart';
import '../app/block_window.dart';
import '../app/shell_model.dart';
import '../app/organization_source.dart';
import '../app/forge_key_check.dart';

/// The application: one window, one frame, one backend at a time.
class PoreloApp extends StatelessWidget {
  /// Constructor taking the state the whole interface is drawn from.
  const PoreloApp({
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
    required this.templates,
    required this.stopping,
    required this.vault,
    required this.newerVersion,
    required this.sessions,
    required this.deleting,
    required this.readiness,
    required this.authentication,
    required this.connections,
    this.forges,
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
    this.thisComputer = thisComputersPorelo,
    required this.backups,
    required this.narrowing,
    required this.held,
    this.blocks,
    this.walk,
    super.key,
  });

  /// A guided walk beside the window, in a development build started with one; else null.
  final WalkSession? walk;

  /// Whether this start dropped settings from before the organization model, which the person is told once.
  final bool settingsDropped;

  /// Optional rehearsal feedback; production starts provide their own flow.

  /// Where the organization is read and changed, absent while this computer reads none.
  final OrganizationSource? organizationSource;

  /// This person's connection to each host of the organization, absent while this computer reads none.
  final HostConnections? hostConnections;

  /// Makes the connections from the organization the shell reads, where [hostConnections] gives none.
  final HostConnections Function(Organization organization)? connectionsFor;

  /// Whether the person's key is listed on their central forge account.
  final ForgeKeyCheck? forgeKeyCheck;

  /// Who may prepare a host, judged on what `porelo org` answers; without it no host may be prepared.
  final HostAccess? hostAccess;

  /// The local card, absent where nothing reads it.
  final IdentityModel? identity;

  /// Every machine being watched.
  final Machines machines;

  /// What is open and where the keyboard is.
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

  /// Starting work, and continuing a finished run.
  final StartWork starting;

  /// What agents are installed on the machine being watched.
  final AgentInventory inventory;

  /// The recurring jobs somebody named.
  final Templates templates;

  /// Cutting every form of access at once.
  final EmergencyStop stopping;

  /// What the vault holds.
  final Vault vault;

  /// Whether a newer build has been installed underneath this one.
  final NewerVersion newerVersion;

  /// The shells somebody has open inside running work.
  final Sessions sessions;

  /// Removing what Porelo built for a project.
  final ProjectDeletion deleting;

  /// Whether the machine being acted on can run anything.
  final HostReadiness readiness;

  /// What the machine being acted on can authenticate against.
  final Authentication authentication;

  /// How a machine connects out.
  final Connections connections;

  /// A person's forge login and what it reaches, or null for the platform's own, made when first used.
  final ForgeConnection? forges;

  /// Asks the desktop for a file of this computer. Replaced in tests, which have no desktop.
  final PickAFile pickAFile;

  /// Asks the desktop for a folder of this computer, the clone a waiting push is fetched into. Replaced in tests.
  final PickAFolder pickAFolder;

  /// Runs git on this computer, to check a clone a waiting push is fetched into. Replaced in tests.
  final RunHere runGitHere;

  /// This computer's own Porelo, not yet opened, for a carry to a host. Replaced in tests, which have no socket.
  final CarryingBackend Function() thisComputer;

  /// What has been backed up of the project being looked at.
  final Backups backups;

  /// Taking a name back from work that is already running.
  final Narrowing narrowing;

  /// What the work being looked at holds that never reached the gate.
  final WorkHeld held;

  /// The building blocks compiled in, absent in a window built without any.
  final BlockWindow? blocks;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Only the appearance rebuilds the application; everything else rebuilds the frame.
    // A status line changing must not rebuild a theme.
    listenable: settings,
    builder: (context, _) => MaterialApp(
      title: productName,
      debugShowCheckedModeBanner: false,
      theme: PoreloTheme.light,
      darkTheme: PoreloTheme.dark,
      themeMode: switch (settings.appearance) {
        Appearance.system => ThemeMode.system,
        Appearance.light => ThemeMode.light,
        Appearance.dark => ThemeMode.dark,
      },
      // Around the navigator, so the walk's panel stays usable while a dialog is open, and the zoom reaches dialogs and
      // menus too. The zoom stands inside the walk's frame: its panel keeps its own size beside the window, which a
      // zoomed panel would leave no room for.
      builder: (context, child) {
        final zoomed = Zoomed(percent: settings.zoomPercent, child: child!);
        return ZoomKeys(
          zoomIn: settings.zoomIn,
          zoomOut: settings.zoomOut,
          reset: settings.zoomReset,
          child: walk == null ? zoomed : WalkFrame(walk: walk!, texts: poreloWalkTexts, child: zoomed),
        );
      },
      home: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[
          machines,
          shell,
          operations,
          logs,
          gate,
          notifications,
          egress,
          widening,
          starting,
          inventory,
          templates,
          stopping,
          vault,
          vault.devices,
          newerVersion,
          sessions,
          deleting,
          readiness,
          authentication,
          connections,
          backups,
          narrowing,
          held,
        ]),
        builder: (context, _) => Shell(
          services: ShellServices(
            machines: machines,
            shell: shell,
            settings: settings,
            operations: operations,
            logs: logs,
            gate: gate,
            notifications: notifications,
            egress: egress,
            widening: widening,
            starting: starting,
            inventory: inventory,
            templates: templates,
            stopping: stopping,
            vault: vault,
            newerVersion: newerVersion,
            sessions: sessions,
            deleting: deleting,
            readiness: readiness,
            authentication: authentication,
            connections: connections,
            forges: forges,
            settingsDropped: settingsDropped,
            organizationSource: organizationSource,
            hostConnections: hostConnections,
            connectionsFor: connectionsFor,
            forgeKeyCheck: forgeKeyCheck,
            hostAccess: hostAccess,
            identity: identity,
            pickAFile: pickAFile,
            pickAFolder: pickAFolder,
            runGitHere: runGitHere,
            thisComputer: thisComputer,
            backups: backups,
            narrowing: narrowing,
            held: held,
            blocks: blocks,
            walk: walk,
          ),
        ),
      ),
    ),
  );
}
