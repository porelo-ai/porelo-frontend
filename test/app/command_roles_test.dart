import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/agent_sign_in.dart';
import 'package:porelo_frontend/src/app/commands.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/notifications.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/templates.dart';
import 'package:porelo_frontend/src/app/vault.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';

import '../features/support/world.dart';

void main() {
  // Harm: a row's command made up where it is used, its home and wording kept nowhere a test reads.
  test('a row\'s details are a command of the catalogue, at home in the row\'s menu', () {
    final details = seeItsDetailsCommand(run: () {});
    expect(details.id, 'work.details');
    expect(details.home, Home.tileMenu);
    expect(details.label, 'See its details');
  });

  // Harm: a removal made unavailable, or wrapped to select its row first, loses its danger color or leaves its
  // submenu for the top of the menu.
  test('a command made unavailable or run after something keeps its danger and its submenu', () {
    const command = Command(id: 'x.remove', label: 'Remove it', group: 'X', danger: true, submenu: 'Run', run: _none);
    for (final copy in [command.unless('the machine is not answering'), command.after(() {})]) {
      expect(copy.danger, isTrue);
      expect(copy.submenu, 'Run');
    }
  });

  // Harm: a machine's menu buries its everyday actions among a dozen others, or puts clearing it between harmless ones.
  test(
    'a machine\'s menu stands its everyday actions at the top, the rest in submenus, clearing and forgetting last',
    () {
      final commands = machineCommands(
        fleet: null,
        canForget: true,
        reachedOverSsh: true,
        checkTheMachine: _none,
        showTheProviders: _none,
        showTheVault: _none,
        showConnections: _none,
        showDestinations: _none,
        showAgents: _none,
        startTheDaemon: _none,
        stopTheDaemon: _none,
        forget: _none,
        clearTheMachine: _none,
        vault: Vault(keys: MemoryDeviceKeyStore()),
        actOnTheVault: (_) {},
        addAUser: _none,
        hostActions: const [
          Command(id: 'machine.disconnect', label: 'Disconnect', group: 'Machine', run: _none),
          Command(id: 'host.again', label: 'Run its setup again', group: 'demo server', run: _none),
          Command(id: 'host.protocol', label: 'Open the machine protocol', group: 'demo server', run: _none),
          Command(id: 'machine.takeDown', label: 'Take Porelo off this machine…', group: 'Machine', run: _none),
        ],
      );
      final layout = commandMenuLayout(commands);
      expect(
        [for (final (name, held) in layout) name ?? held.single.id],
        [
          'machine.start',
          'machine.stop',
          'machine.doctor',
          'fleet.refresh',
          'fleet.reconnect',
          'machine.disconnect',
          'Vault',
          'What it connects to',
          'Users and agents',
          'Server',
          'machine.clear',
          'machine.forget',
        ],
      );
      List<String> inside(String submenu) => [
        for (final (name, held) in layout)
          if (name == submenu) ...held.map((command) => command.id),
      ];
      expect(inside('Vault'), [
        'vault.show',
        'vault.make',
        'vault.passphrase',
        'vault.enroll',
        'vault.open',
        'vault.shut',
      ]);
      expect(inside('What it connects to'), ['machine.providers', 'machine.connections', 'machine.destinations']);
      expect(inside('Users and agents'), ['machine.addUser', 'agents.show']);
      expect(inside('Server'), ['host.again', 'host.protocol', 'machine.takeDown']);
      for (final id in ['machine.clear', 'machine.forget']) {
        expect(commands.singleWhere((command) => command.id == id).danger, isTrue, reason: id);
      }
    },
  );

  // Harm: a server's entry, moved into its submenu, runs although it says why it cannot, or loses its shortcut.
  test('an entry moved into the Server submenu keeps why it cannot run and its shortcut', () {
    final settings = Settings(MemorySettingsStore());
    addTearDown(settings.dispose);
    const machine = Machine(name: 'demo server', socketPath: '/tmp/demo.sock', kind: 'host', hostProject: 'demo');
    // The real server commands carry no shortcut, so one with a shortcut stands beside them.
    const keyed = Command(
      id: 'host.keyed',
      label: 'Something with a shortcut',
      group: 'demo server',
      shortcut: SingleActivator(LogicalKeyboardKey.keyH, control: true),
      unavailable: 'it is not ready',
      run: _none,
    );
    final hostActions = [...hostMachineCommands(machine: machine, settings: settings, takeDown: _none), keyed];
    final commands = machineCommands(
      fleet: null,
      canForget: true,
      reachedOverSsh: true,
      checkTheMachine: _none,
      showTheProviders: _none,
      showTheVault: _none,
      showConnections: _none,
      showDestinations: _none,
      showAgents: _none,
      startTheDaemon: _none,
      stopTheDaemon: _none,
      forget: _none,
      vault: Vault(keys: MemoryDeviceKeyStore()),
      actOnTheVault: (_) {},
      addAUser: _none,
      hostActions: hostActions,
    );
    for (final source in hostActions) {
      final moved = commands.singleWhere((command) => command.id == source.id);
      expect(moved.submenu, 'Server', reason: source.id);
      expect(moved.unavailable, source.unavailable, reason: source.id);
      expect(moved.unavailable, isNotNull, reason: source.id);
      expect(moved.shortcut, source.shortcut, reason: source.id);
    }
    expect(commands.singleWhere((command) => command.id == 'host.keyed').shortcut, keyed.shortcut);
  });

  // Harm: a project's menu buries starting its agents and its gate among a dozen others, or puts removing it between
  // harmless ones.
  test(
    'a project\'s menu stands its everyday actions at the top, the rest in submenus, clearing and removing last',
    () {
      final settings = Settings(MemorySettingsStore());
      final notifications = Notifications(RecordingNotifier(), settings);
      addTearDown(() {
        notifications.dispose();
        settings.dispose();
      });
      final commands = projectCommands(
        project: null,
        fleet: null,
        notifications: notifications,
        openTheGate: _none,
        openEgress: _none,
        prepareTheProject: _none,
        syncTheUpstream: _none,
        showTheBackups: _none,
        checkWorkCanStart: _none,
        removeWhatWasBuilt: _none,
        whyNoRemoval: null,
      );
      final layout = commandMenuLayout(commands);
      expect(
        [for (final (name, held) in layout) name ?? held.single.id],
        [
          'project.startAgents',
          'gate.open',
          'project.prepare',
          'Upstream and forge',
          'Messages',
          'Look',
          'project.clear',
          'project.delete',
        ],
      );
      List<String> inside(String submenu) => [
        for (final (name, held) in layout)
          if (name == submenu) ...held.map((command) => command.id),
      ];
      expect(inside('Upstream and forge'), ['project.sync', 'project.forge', 'project.default']);
      expect(inside('Messages'), ['project.messages', 'notifications.mute']);
      expect(inside('Look'), ['egress.open', 'project.backups', 'work.check']);
      for (final id in ['project.clear', 'project.delete']) {
        expect(commands.singleWhere((command) => command.id == id).danger, isTrue, reason: id);
      }
    },
  );

  // Harm: a machine that is no prepared host shows an empty Server submenu.
  test('a machine with no server commands has no Server submenu', () {
    final commands = machineCommands(
      fleet: null,
      canForget: true,
      reachedOverSsh: true,
      checkTheMachine: _none,
      showTheProviders: _none,
      showTheVault: _none,
      showAgents: _none,
      startTheDaemon: _none,
      stopTheDaemon: _none,
      forget: _none,
      vault: Vault(keys: MemoryDeviceKeyStore()),
      actOnTheVault: (_) {},
      addAUser: _none,
    );
    expect(
      [for (final (name, _) in commandMenuLayout(commands)) ?name],
      ['Vault', 'What it connects to', 'Users and agents'],
    );
  });

  // Harm: a task's removal is drawn like any other entry, and a person takes it for a harmless one.
  test('a task\'s removal is a danger, and its menu groups the rest into submenus', () {
    final commands = workCommands(
      task: null,
      fleet: null,
      machine: const Machine(name: 'demo', socketPath: '/tmp/demo.sock'),
      askToRemove: (_) {},
      askWhichLog: (_) {},
      openSession: (_) {},
      continueTheWork: (_) {},
      recreate: (_) {},
      nameTheWork: (_) {},
      widenTheWork: (_) {},
      enforceOnTheWork: (_) {},
      narrowTheWork: (_) {},
    );
    Command byId(String id) => commands.singleWhere((command) => command.id == id);
    expect(byId('work.remove').danger, isTrue);
    expect(byId('work.remove').submenu, isNull, reason: 'it stands at the top, last');
    expect(
      {
        for (final command in commands)
          if (command.submenu == null) command.id,
      },
      {'work.resume', 'work.stop', 'work.session', 'work.log', 'work.remove'},
    );
    expect(byId('work.refresh').submenu, 'Run');
    expect(byId('work.tell').submenu, 'Write and hand over');
    expect(byId('work.room').submenu, 'What it may reach');
    expect(byId('work.rename').submenu, 'Name');
  });

  // Harm: a new or duplicated command silently exposes server changes to ordinary work.
  test('each command id has one role and only the declared commands require administration', () async {
    final settings = Settings(MemorySettingsStore());
    final fleet = FleetModel(FakeBackend(World.work));
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: FakeTunnels());
    final runs = HostRuns(machines);
    final notifications = Notifications(RecordingNotifier(), settings);
    final operations = Operations();
    final shell = ShellModel();
    final templates = Templates(settings);
    final vault = Vault(keys: MemoryDeviceKeyStore());
    const machine = Machine(name: 'demo server', socketPath: '/tmp/demo.sock', kind: 'host', hostProject: 'demo');
    final run = HostPreparation(
      project: 'demo',
      session: HostSession(executable: 'unused', arguments: const []),
      record: const HostUpRecord(scalewayProject: 'provider', hostName: 'demo', publicKey: '/keys/person.pub'),
    );
    addTearDown(() {
      fleet.dispose();
      runs.dispose();
      machines.dispose();
      notifications.dispose();
      operations.dispose();
      shell.dispose();
      templates.dispose();
      settings.dispose();
    });
    await fleet.connect();
    fleet.selectProject('checkout');
    await templates.keep(
      const Template(name: 'nightly', project: 'checkout', agent: 'agent', mode: Mode.unattended, prompt: 'Build'),
    );
    await settings.rememberHostUp(
      'prepared',
      HostUpRecord.fromStored({...run.record.stored, 'host': 'prepared', 'hostName': 'prepared'})!,
    );
    final commands = <Command>[
      ...commandsFor(
        fleet: fleet,
        machine: machine,
        canForget: true,
        shell: shell,
        settings: settings,
        operations: operations,
        notifications: notifications,
        templates: templates,
        openFinder: () {},
        checkWorkCanStart: () {},
        askToRemove: (_) {},
        askWhichLog: (_) {},
        openSession: (_) {},
        openDetail: () {},
        continueTheWork: (_) {},
        recreate: (_) {},
        nameTheWork: (_) {},
        widenTheWork: (_) {},
        enforceOnTheWork: (_) {},
        narrowTheWork: (_) {},
        openTheGate: () {},
        openEgress: () {},
        removeWhatWasBuilt: () {},
        whyNoRemoval: null,
        checkTheMachine: () {},
        showTheProviders: () {},
        prepareTheProject: () {},
        showTheBackups: () {},
        syncTheUpstream: () {},
        startWork: () {},
        showAgents: () {},
        showTheVault: () {},
        startFromTemplate: (_) {},
        stopEverything: () {},
        stopEverywhere: () {},
        watchAnotherMachine: () {},
        startTheDaemon: () {},
        stopTheDaemon: () {},
        forget: () {},
        showAbout: () {},
        refreshAll: () {},
        anyAnswering: false,
        vault: vault,
        actOnTheVault: (_) {},
        askTheWorkUser: () {},
        addAUser: () {},
      ),
      ...hostMachineCommands(machine: machine, settings: settings, hostRuns: runs, takeDown: () {}),
      prepareServerCommand(open: () {}),
      hostPreparationCommand(project: 'demo', open: () {}),
      hostProtocolCommand(project: 'demo', open: () {}),
      copyHostProtocolCommand(project: 'demo', copy: () {}),
      continueHostPreparationCommand(project: 'demo', goOn: () {}),
      runHostSetupAgainCommand(project: 'demo', hostRuns: runs),
      ...hostRecoveryCommands(run: run, goOn: () {}, takeDown: () {}),
      resumeHostPreparationCommand(run: run, resume: () {}),
      setScalewayKeyCommand(run: () {}),
      projectWorkCommand(open: () {}),
      leaveWorkCommand(() {}),
      restartRunCommand(task: null, open: () {}),
      signInCommand(SigningIn()),
      importTheSignInCommand(SigningIn()),
      signInAnywayCommand(SigningIn()),
      unlockWaitingMessages(machine, fleet, () {}),
      removeWaitingProject(machine, fleet, Project.from(const {'name': 'demo'}), () {}, whyNoRemoval: null),
      askForHeldMessages(machine, fleet),
      retrySilentMachine(machine, fleet),
      repositoryStartCommand(repository: 'repo', onStart: (_) {}),
      removeMessageMemberCommand('person', supported: true, busy: false, run: () {}),
      joinMessagesCommand(person: 'person', busy: false, run: () {}),
      newMessagePasswordCommand(busy: false, run: () {}),
      openElementCommand(),
      listOpenCommand(label: 'Open', home: Home.machineRow, open: () {}),
      listDisclosureCommand(expanded: false, toggle: () {}),
      ...forgeRowCommands(name: 'forge', change: () {}, remove: () {}, busy: false),
      retryAttentionForwardCommand(run: () {}),
      readAttentionMessageCommand(message: HeldMessage.from(const {}), run: () {}),
      grantAttentionCommand(run: () {}),
      openAttentionOperationCommand(run: () {}),
      operationSeenCommand(run: () {}),
      reviewAttentionWorkCommand(run: () {}),
      missedQuestionsSeenCommand(run: () {}),
      machineNoticeSeenCommand(run: () {}),
      closeListDetailsCommand(() {}),
      for (final allow in [true, false]) questionDecisionCommand(allow: allow, run: () {}),
      putAwayQuestionCommand(run: () {}),
      ...workCommands(
        task: const Task(
          name: 'locked',
          project: 'checkout',
          securityClass: 'team',
          state: '',
          running: false,
          helpers: 0,
          startAction: StartAction.needsVault,
        ),
        fleet: fleet,
        machine: machine,
        askToRemove: (_) {},
        askWhichLog: (_) {},
        openSession: (_) {},
        continueTheWork: (_) {},
        recreate: (_) {},
        nameTheWork: (_) {},
        widenTheWork: (_) {},
        enforceOnTheWork: (_) {},
        narrowTheWork: (_) {},
      ),
    ];
    run.interrupted = true;
    commands.addAll(hostRecoveryCommands(run: run, goOn: () {}, takeDown: () {}));
    for (final command in commands) {
      expect(command.unless('wait').hidden, command.hidden, reason: '${command.id} stays hidden when it waits');
      expect(command.after(() {}).hidden, command.hidden, reason: '${command.id} stays hidden with more to do');
    }
    expect(commands.map((command) => command.id).toSet(), <String>{
      'about.show',
      'agents.show',
      'appearance.dark',
      'appearance.light',
      'appearance.system',
      'attention.retention',
      'authorization.grant',
      'change',
      'detail.close',
      'detail.open',
      'egress.open',
      'everywhere.panic',
      'finder.open',
      'fleet.reconnect',
      'fleet.refresh',
      'forges.show',
      'gate.open',
      'host.again',
      'host.copyProtocol',
      'host.giveUp',
      'host.goOn',
      'host.preparation',
      'host.protocol',
      'host.retry',
      'host.setScalewayKey',
      'host.takeDown',
      'host.prepare',
      'join-it',
      'join-reset',
      'list.closeDetails',
      'list.disclose',
      'list.open',
      'machine.addUser',
      'machine.clear',
      'machine.connections',
      'machine.destinations',
      'machine.doctor',
      'machine.forget',
      'machine.letRunOn',
      'machine.noticeSeen',
      'machine.panic',
      'machine.providers',
      'machine.retry/demo server',
      'machine.start',
      'machine.stop',
      'machine.takeDown',
      'machines.add',
      'member-remove person',
      'message.read',
      'messages.ask/demo server',
      'messages.retryForward',
      'messages.removeProject/demo server/demo',
      'messages.unlock/demo server',
      'notifications.mute',
      'open-element',
      'operation.open',
      'operation.seen',
      'operations.file',
      'operations.latest',
      'operations.show',
      'project.backups',
      'project.clear',
      'project.default',
      'project.delete',
      'project.forge',
      'project.itsWork',
      'project.messages',
      'project.prepare',
      'project.startAgents',
      'project.sync',
      'question.allow',
      'question.block',
      'question.putAway',
      'questions.seen',
      'refresh.every/0',
      'refresh.every/30',
      'refresh.every/60',
      'refresh.every/300',
      'refresh.all',
      'remove',
      'setup.workUser',
      'start-in-repo',
      'template.start/checkout/nightly',
      'vault.enroll',
      'vault.make',
      'vault.open',
      'vault.passphrase',
      'vault.show',
      'vault.shut',
      'work.certifyAgain',
      'work.check',
      'work.continue',
      'work.enforcement',
      'work.handIn',
      'work.importTheSignIn',
      'work.label',
      'work.leave',
      'work.log',
      'work.narrow',
      'work.recreate',
      'work.refresh',
      'work.remove',
      'work.rename',
      'work.restartRun',
      'work.resume',
      'work.review',
      'work.room',
      'work.session',
      'work.signIn',
      'work.signInAnyway',
      'work.start',
      'work.stop',
      'work.takeBack',
      'work.talk',
      'work.tell',
      'work.unlock',
      'work.widen',
    });
  });
}

void _none() {}
