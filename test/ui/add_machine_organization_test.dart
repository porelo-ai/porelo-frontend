import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/host_token_sources.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_server.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/server_first_login.dart';
import 'package:porelo_frontend/src/app/server_setup.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/wanted_parts.dart';
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/credentials.dart' show checkingAmong;
import '../features/support/world.dart' show FakeBackend, World;
import '../support/host_organization.dart';
import '../support/host_process.dart';
import '../support/install_stand_in.dart';
import '../support/kept_host.dart';
import '../support/machine_look_stand_in.dart';
import '../support/real_letters.dart';
import '../support/signed_host.dart';

const _address = '192.0.2.7';
const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl';
const _otherKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgI';
const _ubuntu =
    '{"v":1,"system":{"id":"ubuntu","version":"26.04","name":"Ubuntu 26.04","processor":"x86_64"},'
    '"supported":true,"systemd":true,"processors":8,"memory":34359738368,"freeDisk":320000000000}';

/// The setups of this computer, none of which runs: whether one does is asked of a real file.
class _Runs extends HostRuns {
  _Runs(super.machines, {super.hostAccess});

  @override
  Future<bool> commandRuns(String project, HostUpRecord record) async => false;
}

/// The server of the organization, and what this computer does for it.
class _Server {
  String key = _key;
  bool trusted = true;
  Ran login = (code: 0, out: '', err: '');
  final logins = <List<String>>[];
  final terminals = <List<String>>[];
  final started = <List<String>>[];
  final processes = <HostProcess>[];
  HostProcess get process => processes.last;

  /// Holds the look at the server's key until a test lets it go.
  Completer<void>? scanHeld;
  RootLogin root = (state: RootLoginState.open, words: 'Root logs in with your Machine Admin card key.');
  int triedRoot = 0;
  final given = <TokenSource>[];
  late final AddMachine adding;
  late final HostRuns runs;
  late final Settings settings;

  Future<Ran> run(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const {},
    String? input,
  }) async {
    // The server of before is gone.
    if (program.endsWith('ssh-keyscan') && arguments.any((each) => each.contains(signedSetup.givenAddress))) {
      return (code: 0, out: '', err: '');
    }
    if (program.endsWith('ssh-keyscan')) await scanHeld?.future;
    if (program.endsWith('ssh-keyscan')) return (code: 0, out: '$_address $key\n', err: '');
    if (program.endsWith('ssh-keygen')) {
      return (code: 0, out: '256 SHA256:abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ $_address (ED25519)\n', err: '');
    }
    logins.add(arguments);
    return login;
  }
}

Future<_Server> _open(
  WidgetTester tester, {
  _Server? server,
  Map<String, Object?>? left,
  Future<void> Function(Settings settings)? before,
  Future<HostPreparation> Function(HostRuns runs)? startingOver,
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final there = server ?? _Server();
  final settings = there.settings = Settings(MemorySettingsStore());
  await before?.call(settings);
  final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
  final access = await HostFixture().access(settings);
  final runs = there.runs = _Runs(machines, hostAccess: access);
  addTearDown(() {
    runs.dispose();
    machines.dispose();
    settings.dispose();
  });
  final earlier = await startingOver?.call(runs);
  final adding = there.adding = AddMachine();
  addTearDown(adding.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<Machine>(
            context: context,
            builder: (_) => AddMachineWizard(
              adding: adding,
              left: left,
              keep: settings.setSetupDraft,
              desk: LinuxDesk(const {}),
              onMachine: InstallStandIn().onMachine,
              inTheVm: InstallStandIn().inTheVm,
              looking: ({required login, destination}) =>
                  MachineStandIn(printed: _ubuntu).look(login: login, destination: destination),
              onServer: (_, command) async => there.terminals.add(command),
              organizationServer: () => OrganizationServer(
                trusts: (address, key) async => there.trusted && key == there.key,
                token: (name) => HostTokenStep(
                  host: name,
                  sources: HostTokenSources(
                    forge: 'GitHub',
                    repository: 'https://github.com/acme/porelo.git',
                    check: checkingAmong(() async => throw const DeclarationsUnread('It did not answer.')),
                    secrets: () => null,
                  ),
                  connect: () async {},
                  give: (answer) async {
                    there.given.add(answer.source);
                    return null;
                  },
                ),
                setup: ServerSetup(
                  access: access,
                  runs: runs,
                  settings: settings,
                  runKeyCommand: there.run,
                  runFirstLogin: there.run,
                  rootLogin: ({required address, required pin, required cardKey}) async {
                    there.triedRoot++;
                    return there.root;
                  },
                  makePin: (address, key) async =>
                      ComparedKeyPin.at(Directory('/nonexistent-pin'), File('/nonexistent-pin/known_hosts')),
                  startingOver: earlier,
                  startHost: (_, arguments) async {
                    there.started.add(arguments);
                    return (there.processes..add(HostProcess())).last;
                  },
                ),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await World.settle(tester);
  return there;
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key).last);
  await tester.pump();
  await tester.tap(find.byKey(key).last);
  await World.settle(tester);
}

const _next = Key('wizard-next');

/// From the first page to *Its login*, as the server orchard for five people.
Future<void> _toTheLogin(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('machine-address')), _address);
  await tester.enterText(find.byKey(const Key('machine-login')), 'ubuntu');
  await World.settle(tester);
  await _tap(tester, _next);
  await _tap(tester, _next);
  await _tap(tester, const Key('machine-use organization'));
  await tester.enterText(find.byKey(const Key('machine-people')), '5');
  await _tap(tester, const Key('machine-of-organization'));
  await tester.tap(find.text('orchard').last);
  await World.settle(tester);
  await _tap(tester, _next);
  await _tap(tester, _next);
}

void main() {
  setUpAll(loadRealLetters);

  // Harm: a server of the organization is set up as somebody's own, or for another number of people.
  testWidgets('an organization\'s server goes through its eight steps to its forge token', (tester) async {
    final there = await _open(tester);
    await _toTheLogin(tester);
    expect(there.adding.steps, hasLength(8));
    expect(find.byKey(const Key('setup-fingerprint')), findsNothing, reason: 'this computer trusts that key already');
    expect(there.logins, isEmpty, reason: 'root\'s keys are replaced on a press alone');
    await _tap(tester, const Key('setup-run-bootstrap'));
    expect(there.logins, hasLength(1));
    expect(there.logins.single.join(' '), contains('ubuntu'));
    expect(find.text('Root logs in with your Machine Admin card.'), findsOneWidget);
    await _tap(tester, _next);
    expect(find.textContaining('Until now only its login was changed.'), findsOneWidget);
    expect(there.started, isEmpty);
    await _tap(tester, const Key('wizard-install'));
    final arguments = there.started.single.join(' ');
    expect(arguments, startsWith('up '));
    expect(arguments, contains('--given $_address --host-key $_key'));
    expect(arguments, contains('--people 5'));
    expect(arguments, contains('--features matrix,filter'));
    expect(find.byKey(const Key('wizard-back')), findsNothing);
    there.process
      ..line(const host.Step('up', host.StepState.done, address: _address, admin: 'root'))
      ..line(
        host.Step('host', host.StepState.host, host: host.PreparedHost.read({...sshCompletion(), 'address': _address})),
      )
      ..end(0);
    await there.runs.of('orchard')!.finished;
    await World.settle(tester);
    await _tap(tester, _next);
    expect(find.text('Porelo runs on orchard'), findsOneWidget);
    expect(there.given, isEmpty);
    await _tap(tester, const Key('token-give'));
    expect(there.given, [TokenSource.typed]);
    await _tap(tester, const Key('wizard-finish'));
    expect(find.byType(AddMachineWizard), findsNothing);
  });

  // Harm: root's keys are replaced on a server whose key nobody compared.
  testWidgets('a key this computer does not trust is compared before the line runs', (tester) async {
    final there = await _open(tester, server: _Server()..trusted = false);
    await _toTheLogin(tester);
    expect(find.byKey(const Key('setup-fingerprint')), findsOneWidget);
    final run = tester.widget<FilledButton>(find.byKey(const Key('setup-run-bootstrap')));
    expect(run.onPressed, isNull);
    expect(find.text('Compare the key first.'), findsOneWidget);
    await _tap(tester, const Key('setup-compared'));
    await _tap(tester, const Key('setup-run-bootstrap'));
    expect(there.logins, hasLength(1));
  });

  for (final said in ['a password is required', 'interactive authentication is required']) {
    testWidgets('where sudo says "$said", the terminal on the server is the way', (tester) async {
      final there = await _open(tester, server: _Server()..login = (code: 1, out: '', err: 'sudo: $said\n'));
      await _toTheLogin(tester);
      expect(find.byKey(const Key('setup-open-terminal')), findsNothing);
      await _tap(tester, const Key('setup-run-bootstrap'));
      expect(there.triedRoot, 0);
      await _tap(tester, const Key('setup-open-terminal'));
      expect(there.terminals.single.join(' '), contains('ubuntu@$_address'));
      expect(there.triedRoot, 1);
      expect(find.byKey(_next), findsOneWidget);
    });
  }

  // Harm: a setup goes to a server that took the address after its key was compared.
  testWidgets('a key that changed before the start starts nothing and is compared anew', (tester) async {
    final there = await _open(tester);
    await _toTheLogin(tester);
    await _tap(tester, const Key('setup-run-bootstrap'));
    await _tap(tester, _next);
    there
      ..key = _otherKey
      ..trusted = false;
    await _tap(tester, const Key('wizard-install'));
    expect(there.started, isEmpty);
    expect(find.byKey(const Key('setup-key-problem')), findsOneWidget);
    await _tap(tester, const Key('setup-fetch-key'));
    expect(find.byKey(const Key('setup-fingerprint')), findsOneWidget);
  });

  // Harm: a person unticks an agent that is installed there all the same.
  testWidgets('every agent stands ticked and cannot be taken out there', (tester) async {
    final there = await _open(tester);
    expect(there.adding.wantedAgents, isEmpty, reason: 'nobody ticked one');
    await _toTheLogin(tester);
    await _tap(tester, const Key('wizard-back'));
    expect(find.byKey(const Key('setup-every-agent')), findsOneWidget);
    final ticks = tester.widgetList<CheckboxListTile>(
      find.byWidgetPredicate((each) => each.key.toString().contains('setup-agent ')),
    );
    expect(ticks, isNotEmpty);
    expect(ticks.every((each) => each.value! && each.onChanged == null), isTrue);
  });

  // Harm: a server set up again, or brought back, loses the limits somebody gave its forge, and nobody says so.
  testWidgets('a server set up before keeps what this wizard does not ask', (tester) async {
    final there = await _open(
      tester,
      before: (settings) => settings.rememberHostUp(
        'orchard',
        signedSetup
            .withPreparedHost(host.PreparedHost.read(sshCompletion()))
            .withPreparationSettings(
              const host.HostPreparationSettings(people: 7, forgeJobMemory: '768m', forgeWebPort: 3100).withFeatures(
                const ['matrix', 'forge', 'filter', 'kvm', 'vm-pool'],
                vmPool: const host.VmPool(accounts: 3),
              ),
            ),
      ),
    );
    await _toTheLogin(tester);
    await _tap(tester, const Key('setup-run-bootstrap'));
    await _tap(tester, _next);
    await _tap(tester, const Key('wizard-install'));
    final arguments = there.started.single.join(' ');
    expect(arguments, contains('--people 5'), reason: 'what the person typed now');
    expect(arguments, contains('--forge-job-memory 768m'));
    expect(arguments, contains('--forge-web-port 3100'));
    expect(arguments, contains('--vm-pool-accounts 3'));
  });

  // Harm: the field shows one number of people and the server is set up for another.
  testWidgets('the number of people of a server set up before is shown where nobody typed one', (tester) async {
    final there = await _open(
      tester,
      before: (settings) => settings.rememberHostUp(
        'orchard',
        signedSetup
            .withPreparedHost(host.PreparedHost.read(sshCompletion()))
            .withPreparationSettings(const host.HostPreparationSettings(people: 7)),
      ),
    );
    await tester.enterText(find.byKey(const Key('machine-address')), _address);
    await tester.enterText(find.byKey(const Key('machine-login')), 'ubuntu');
    await World.settle(tester);
    await _tap(tester, _next);
    await _tap(tester, _next);
    await _tap(tester, const Key('machine-use organization'));
    await _tap(tester, const Key('machine-of-organization'));
    await tester.tap(find.text('orchard').last);
    await World.settle(tester);
    final field = find.descendant(of: find.byKey(const Key('machine-people')), matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(field).controller.text, '7');
    expect(there.adding.people, 7);
  });

  testWidgets('a setup left before the start goes on at the new login, tried anew', (tester) async {
    final there = await _open(
      tester,
      left: {
        'place': 'overSsh',
        'name': 'Porelo',
        'host': _address,
        'login': 'ubuntu',
        'use': 'organization',
        'people': '5',
        'organizationMachine': 'orchard',
        'agents': <String>[],
        'parts': <String, bool>{},
        'step': 'review',
      },
    );
    await _tap(tester, const Key('setup-go-on'));
    expect(find.byKey(const Key('setup-run-bootstrap')), findsOneWidget);
    expect(there.logins, isEmpty);
    expect(there.adding.people, 5);
  });

  // Harm: a server that was to be brought back becomes a new one, or what the person changed is undone.
  testWidgets('a setup that was left goes on with whose identity it gets and with what was chosen', (tester) async {
    Future<void> before(Settings settings) => settings.rememberHostUp(
      'orchard',
      signedSetup
          .withPreparedHost(host.PreparedHost.read(sshCompletion()))
          .withPreparationSettings(
            const host.HostPreparationSettings(people: 7).withFeatures(const ['forge', 'filter']),
          ),
    );
    final first = await _open(tester, before: before);
    await _toTheLogin(tester);
    await _tap(tester, const Key('wizard-back'));
    await _tap(tester, const Key('wizard-back'));
    await _tap(tester, const Key('setup-bring-back'));
    await _tap(tester, const Key('setup-identity-code'));
    await tester.enterText(find.byKey(const Key('machine-people')), '1');
    await _tap(tester, _next);
    expect(first.adding.wantedParts, contains(WantedPart.forge));
    first.adding.want(WantedPart.forge, wanted: false);
    await World.settle(tester);
    await _tap(tester, const Key('wizard-leave'));

    final second = await _open(tester, left: first.settings.setupDraft, before: before);
    await _tap(tester, const Key('setup-go-on'));
    expect(second.adding.peopleTyped, '1');
    expect(second.adding.wantedParts, isNot(contains(WantedPart.forge)));
    await _tap(tester, const Key('wizard-back'));
    expect(tester.widget<RadioGroup<IdentityWay>>(find.byType(RadioGroup<IdentityWay>)).groupValue, IdentityWay.byCode);
  });

  /// Walks to *Install* and starts.
  Future<void> install(WidgetTester tester) async {
    await _toTheLogin(tester);
    await _tap(tester, const Key('setup-run-bootstrap'));
    await _tap(tester, _next);
    await _tap(tester, const Key('wizard-install'));
  }

  // Harm: closing the wizard ends the setup of a server halfway, or its end throws into what was put away.
  testWidgets('left while it runs, the setup goes on and ends quietly', (tester) async {
    final there = await _open(tester);
    await install(tester);
    expect(there.settings.setupDraft, isNull, reason: 'its row opens it again');
    await _tap(tester, const Key('wizard-leave'));
    expect(find.byType(AddMachineWizard), findsNothing);
    final run = there.runs.of('orchard')!;
    there.process
      ..line(const host.Step('given', host.StepState.started, text: 'Take the server as given'))
      ..end(65);
    await run.finished;
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    expect(run.session.protocol.join('\n'), contains('Take the server as given'));
  });

  // Harm: what was left in the moment before the start is gone, or starts though nobody follows it.
  testWidgets('left before porelo-host started, nothing starts and the answers are kept', (tester) async {
    final there = await _open(tester);
    await _toTheLogin(tester);
    await _tap(tester, const Key('setup-run-bootstrap'));
    await _tap(tester, _next);
    final scan = there.scanHeld = Completer<void>();
    await _tap(tester, const Key('wizard-install'));
    await _tap(tester, const Key('wizard-leave'));
    scan.complete();
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    expect(there.started, isEmpty);
    expect(there.settings.setupDraft?['organizationMachine'], 'orchard');
  });

  // Harm: a setup stopped for root leaves nothing to press, and no word of the way on.
  testWidgets('stopped for root it shows its line, and tries once more', (tester) async {
    final there = await _open(tester);
    await install(tester);
    there.process
      ..line(const host.Step('ssh', host.StepState.refused, fix: '${host.rootStillClosed} Nothing changed.'))
      ..end(65);
    await World.settle(tester);
    expect(find.byKey(const Key('preparation-root-command')), findsOneWidget);
    await _tap(tester, const Key('setup-prepare-again'));
    expect(there.started, hasLength(2));
    there.process.end(1);
    await World.settle(tester);
  });

  // Harm: a setup refused for its key can only be tried again with the same wrong key.
  testWidgets('refused for its key it goes back to compare it, and keeps the run until a new one starts', (
    tester,
  ) async {
    final there = await _open(tester);
    await install(tester);
    final run = there.runs.of('orchard');
    there.process
      ..line(const host.Step('ssh', host.StepState.refused, fix: '${host.hostKeyNotFiled}, so nothing changed.'))
      ..end(69);
    await World.settle(tester);
    expect(find.byKey(const Key('setup-prepare-again')), findsNothing, reason: 'it would be refused the same way');
    there
      ..key = _otherKey
      ..trusted = false;
    await _tap(tester, const Key('preparation-another-key'));
    expect(there.runs.of('orchard'), same(run));
    await _tap(tester, const Key('setup-compared'));
    await _tap(tester, const Key('setup-try-root'));
    await _tap(tester, _next);
    await _tap(tester, const Key('wizard-install'));
    expect(there.started, hasLength(2));
    expect(there.started.last, containsAllInOrder(['--host-key', _otherKey]));
    expect(there.runs.of('orchard'), isNot(same(run)));
    there.process.end(1);
    await World.settle(tester);
  });
}
