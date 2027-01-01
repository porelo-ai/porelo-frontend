import 'dart:async';
import 'dart:io';

import 'package:guided_walk/guided_walk.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/trace.dart';

import 'src/app/call_log.dart';
import 'src/app/egress.dart';
import 'src/app/ending_signals.dart';
import 'src/app/forward_records.dart';
import 'src/app/gate.dart';
import 'src/app/host_readiness.dart';
import 'src/app/logs.dart';
import 'src/app/notifications.dart';
import 'src/app/machines.dart';
import 'src/app/narrowing.dart';
import 'src/app/newer_version.dart';
import 'src/app/one_instance.dart';
import 'src/app/where_you_were.dart';
import 'src/app/window_log.dart';
import 'src/app/agent_inventory.dart';
import 'src/app/authentication.dart';
import 'src/app/emergency_stop.dart';
import 'src/app/start_work.dart';
import 'src/app/keystore.dart';
import 'src/app/login_forward.dart';
import 'src/app/task_view.dart';
import 'src/app/service_forward.dart' show letGoOfTheServiceForwards;
import 'src/app/vault.dart';
import 'src/app/widening.dart';
import 'src/client/environment.dart';
import 'src/app/work_held.dart';
import 'src/app/window.dart';
import 'src/app/operations.dart';
import 'src/app/backups.dart';
import 'src/app/connections.dart';
import 'src/app/project_deletion.dart';
import 'src/app/desk.dart';
import 'src/app/forge_key_check.dart';
import 'src/app/host_access.dart';
import 'src/app/identity.dart';
import 'src/app/host_access_adapters.dart';
import 'src/app/session.dart';
import 'src/app/settings.dart';
import 'src/app/shell_model.dart';
import 'src/app/organization_connections.dart';
import 'src/app/organization_source.dart';
import 'src/ui/porelo_app.dart';
import 'src/app/porelo_organization_source.dart';
import 'src/app/block_window.dart';
import 'src/app/host_collectors.dart';
import 'src/app/missing_collectors.dart';
import 'src/app/product.dart' show windowVersion;
import 'src/app/this_computer.dart' show localHostname;
import 'src/telemetry/collector_telemetry.dart';
import 'src/blocks.dart';
import 'src/telemetry/press_binding.dart';
import 'src/ui/choice_field.dart';
import 'src/ui/block_element.dart' show containBlockErrors;
import 'src/ui/terminal_diagnosis.dart';
import 'src/ui/theme.dart';
import 'src/ui/walk_texts.dart';

/// Starts the interface.
Future<void> main(List<String> arguments) async {
  WindowBinding.ensureInitialized();
  // What reaches the terminal widget on this system, shown and logged; no task, nothing changed.
  if (arguments.contains('--diagnose-terminal')) {
    runApp(const TerminalDiagnosisApp());
    return;
  }
  // Started by the interface as the guided walk's own window: the panel and nothing else, before the
  // interface's one-instance lock would send it away.
  if (walkWindowPath() case final path?) {
    runApp(WalkWindowApp(path, theme: PoreloTheme.light, darkTheme: PoreloTheme.dark, texts: poreloWalkTexts));
    return;
  }
  containBlockErrors();
  runApp(await porelo());
}

/// The interface, composed once per process and handed back again on every later call.
///
/// An integration test shows it anew for each scenario, because the test framework clears the
/// widget tree between them; composing it again would find its own instance lock and leave.
Future<PoreloApp> porelo() => _composed ??= _compose();

/// The guided walk named by `PORELO_WALK`, in a development build started with one; else null. A
/// step waiting for one of Porelo's own choices to be made sees it made.
WalkSession? _walk() {
  final walk = WalkSession.fromEnvironment(variable: 'PORELO_WALK');
  if (walk == null) return null;
  walkChoices.add((widget) => widget is ChoiceField ? widget.value != null : null);
  return walk..start();
}

Future<PoreloApp>? _composed;

/// Who may prepare a host, judged on what [source] answers and the identity Porelo proves, read again before every side
/// effect.
HostAccess _hostAccess(OrganizationSource source) {
  final proven = CoreHostAdminProof();
  final access = HostAccess(
    source: source,
    identity: proven.current,
    proof: proven,
    scratch: '${desk.data}/host-setup',
  );
  unawaited(access.readAgain());
  return access;
}

Future<PoreloApp> _compose() async {
  final settingsStore = FileSettingsStore();
  final settingsDropped = await settingsStore.dropOldForm();
  final settings = Settings(settingsStore);
  // At the level the person chose, from the first entry after the settings are read and from each change on.
  windowLog = WindowLog(windowLogFolder(desk), level: settings.logLevel);
  unawaited(windowLog.ready());
  await settings.load();

  final shell = ShellModel();
  final machines = Machines(settings, lookFor: Machine.mock());

  // Two interfaces watching the same machines raise every question twice and answer it from
  // whichever window somebody happened to see. A second launch asks the first to come forward and
  // then leaves, saying so — a launch that simply vanished would read as one that crashed.
  final only = await OneInstance.take(comeForward: Window.comeForward);
  if (only.unsure case final why?) {
    // Neither in charge nor sure another window is: said, and nothing at that path is touched.
    final words =
        'Porelo did not start: $why. One interface watches each machine, and whether one already does could '
        'not be told.';
    windowLog.warn(words, sent: 'Whether another window is open could not be told.');
    stderr.writeln(words);
    await windowLog.ready();
    exit(1);
  }
  if (!only.inCharge) {
    const words =
        'Porelo is already open, and has been brought to the front. '
        'One interface watches each machine: a second would raise every decision twice.';
    windowLog.info(words, sent: 'Another window was open and came to the front.');
    // Said on the terminal too: a launch from one that simply ended would read as one that crashed.
    stderr.writeln(words);
    await windowLog.ready();
    exit(0);
  }
  final missingCollectors = MissingCollectors(settings.traces);
  final telemetry = CollectorTelemetry(
    choice: settings.traces,
    environment: Platform.environment,
    version: windowVersion,
    computer: localHostname(),
    missing: missingCollectors.missing,
  );
  windowLog.onward = telemetry.line;
  final hostCollectors = HostCollectors(machines, telemetry, settings.traces);
  windowLog.info('The window started.', sent: 'The window started.');
  logCalls();
  // Only once in charge: a launch about to be turned away records and ends nothing.
  forwardRecords = ForwardRecords.inRuntime(setIn('XDG_RUNTIME_DIR'))
    ?..removeStale()
    ..endLeftovers(isLoginForward);

  // A card copy a crash left behind is removed now, not only when the next replacement runs.
  final newerVersion = NewerVersion()..watch();
  // Nothing is opened here: a session exists only once somebody asks for one, and the list is
  // what makes several of them tellable apart.
  final sessions = Sessions();
  final views = TaskViews();
  final blocks = BlockWindow.of(makeBlocks, machines: machines, shell: shell, settings: settings);
  final whereYouWere = WhereYouWere(settings, machines, shell, hasBlock: (id) => blocks.blocks.named(id) != null);
  final operations = Operations(store: FileOperationsStore());
  await operations.load();
  final notifications = Notifications(DesktopNotifier(), settings)..watchOperations(operations, open: (_) {});
  await notifications.load();
  final organizationSource = PoreloOrganizationSource();
  // What ran is dropped for its age only once the person's settings say how long it is kept.
  unawaited(machines.untilLocalLimitsAsked().then((_) => operations.forgetOld()));
  // One watch of the ending signals: the tunnels and the forwards go at once, then the window exits.
  letGoOnSignals(
    endingSignals(),
    letGo: [
      machines.letGoOfTheTunnels,
      letGoOfTheForwards,
      letGoOfTheServiceForwards,
      views.letGo,
      hostCollectors.letGo,
    ],
    exit: exit,
  );
  final app = PoreloApp(
    settingsDropped: settingsDropped,
    organizationSource: organizationSource,
    connectionsFor: (organization) =>
        CardHostConnections(organization: organization, machines: machines, publicKey: organizationSource.myPublicKey),
    machines: machines,
    shell: shell,
    settings: settings,
    operations: operations,
    logs: Logs(),
    gate: Gate(),
    notifications: notifications,
    egress: Egress(),
    widening: Widening(),
    starting: StartWork(),
    inventory: AgentInventory(),
    stopping: EmergencyStop(),
    vault: Vault(keys: PlatformDeviceKeyStore()),
    newerVersion: newerVersion,
    sessions: sessions,
    views: views,
    deleting: ProjectDeletion(),
    readiness: HostReadiness(),
    authentication: Authentication(),
    connections: Connections(),
    backups: Backups(),
    narrowing: Narrowing(),
    held: WorkHeld(),
    forgeKeyCheck: ForgeKeyCheckCli(),
    // Reads the organization on every refresh, so only for a person whose role can use it.
    hostAccess: _hostAccess(organizationSource),
    identity: IdentityModel(Identity(), secretsFile: () => settings.secretsFile),
    blocks: blocks,
    missingCollectors: missingCollectors,
    // A development build started with PORELO_WALK=<folder>; a release build never has one.
    walk: _walk(),
  );

  // Deliberately after the first frame: the window opens and says it is connecting, rather
  // than staying blank until a socket answers or does not. Every machine at once, because a
  // clearance prompt has a deadline and one nobody is connected to expires unseen.
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => unawaited(
      Trace.apart(
        'start-up',
        () => machines.load().then((_) async {
          await whereYouWere.restore();
          // Every machine, including one added later: a question has a deadline and is asked once.
          notifications.watchMachines(machines, open: (_) => shell.goTo(Section.attention));
        }),
      ),
    ),
  );
  return app;
}
