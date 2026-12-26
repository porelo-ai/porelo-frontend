import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_access.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/server_first_login.dart' show ComparedKeyPin;
import 'package:porelo_frontend/src/app/server_setup.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/world.dart' show FakeBackend;
import '../support/host_organization.dart';
import '../support/host_process.dart';
import '../support/kept_host.dart';
import '../support/signed_host.dart';

const _newKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl';

/// The key the card of the server names, another than the person's own.
const _cardKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgI';
final _digest = 'cd' * 32;

/// A setup that ended well once, which is what a lost server leaves on this computer.
final _ended = signedSetup.withPreparedHost(host.PreparedHost.read(sshCompletion()));

void main() {
  late Directory state;
  late Settings settings;
  late Machines machines;
  late HostFixture fixture;
  late HostAccess access;
  late _Runs runs;
  late List<String> commands;
  late List<Map<String, String>> asked;
  late List<HostProcess> processes;
  late List<List<String>> started;

  /// Whether the server at the kept address answers ssh.
  late bool answers;

  /// Whether this computer can ask a server at all.
  late bool canAsk;

  /// What `porelo-host` fails to start with, where it does.
  late Exception? refusesToStart;

  late int vaultAsked;

  /// Whether the test put the wizard's setup away itself.
  late bool left;

  /// What the terminal that brings an identity ended with.
  late SetupIdentity? Function() brought;

  setUp(() async {
    state = await Directory.systemTemp.createTemp('lost-server-');
    settings = Settings(MemorySettingsStore());
    machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    fixture = HostFixture()..cardHostKey = _cardKey;
    access = await fixture.access(settings);
    commands = [];
    asked = [];
    processes = [];
    started = [];
    answers = false;
    canAsk = true;
    refusesToStart = null;
    vaultAsked = 0;
    brought = () => SetupIdentity(
      file: '/home/a/keys.kdbx',
      brought: host.BroughtIdentity(sha256: _digest, sshHostKey: _cardKey),
    );
    runs = _Runs(
      machines,
      hostAccess: access,
      environment: {'HOME': state.path, 'XDG_STATE_HOME': state.path, 'LOCALAPPDATA': state.path},
      runCommand: (program, arguments, {inDirectory, environment = const {}, input}) async {
        commands.add(arguments.join(' '));
        return (code: 0, out: '', err: '');
      },
      identities: () async {
        vaultAsked++;
        throw StateError('this test gives no vault');
      },
    );
  });
  tearDown(() async {
    runs.dispose();
    machines.dispose();
    settings.dispose();
    await state.delete(recursive: true);
  });

  Future<ServerSetup> open() async {
    final setup = ServerSetup(
      access: access,
      runs: runs,
      settings: settings,
      runKeyCommand: (program, arguments, {inDirectory, environment = const {}, input}) async {
        if (program.endsWith('ssh-keygen')) {
          return (code: 0, out: '256 SHA256:${'x' * 43} 192.0.2.7 (ED25519)\n', err: '');
        }
        final up = arguments.last == '203.0.113.7' ? answers : true;
        if (!canAsk && !up) throw const ProcessException('ssh-keyscan', [], 'no such file');
        return up
            ? (code: 0, out: '${arguments.last} $_newKey\n', err: '')
            : (code: 1, out: '', err: 'Connection refused\n');
      },
      knownWithAnother: (_, _) async => null,
      makePin: (_, _) async => ComparedKeyPin.at(Directory('/nonexistent-pin'), File('/nonexistent-pin/known_hosts')),
      startHost: (_, arguments) async {
        started.add(arguments);
        if (refusesToStart case final refused?) throw refused;
        final process = HostProcess();
        processes.add(process);
        return process;
      },
      bringIdentity:
          ({
            required hostName,
            required address,
            required hostKey,
            required cardKey,
            required publicKey,
            required file,
          }) async {
            asked.add({
              'host': hostName,
              'address': address,
              'key': hostKey,
              'card': cardKey,
              'own': publicKey,
              'file': file,
            });
            return brought();
          },
      chooseKeePassXc: () async => '/home/a/keys.kdbx',
    );
    left = false;
    addTearDown(() {
      if (!left) setup.dispose();
    });
    await setup.start();
    return setup;
  }

  Future<void> confirm(ServerSetup setup, IdentityWay way) async {
    setup
      ..name = 'orchard'
      ..identityWay = way
      ..address = '192.0.2.7'
      ..providerReady = true;
    expect(await setup.askSsh(), isTrue);
    await setup.fetchKey();
    expect(setup.key?.key, _newKey, reason: '${setup.keyProblem}');
    setup.compared = true;
  }

  group('a server set up from this computer', () {
    // Harm: a lost server can never be set up again from the computer that set it up.
    test('is listed once it answers nothing and no command runs for it', () async {
      await settings.rememberHostUp('orchard', _ended);
      expect((await open()).choices, contains('orchard'));
    });

    // Harm: a server that stands is offered for setting up anew, and replaced by accident.
    test('is not listed while it answers', () async {
      await settings.rememberHostUp('orchard', _ended);
      answers = true;
      expect((await open()).choices, isNot(contains('orchard')));
    });

    // Harm: a server that stands is offered for replacing, because this computer has no ssh-keyscan.
    test('is not listed where this computer cannot ask it', () async {
      await settings.rememberHostUp('orchard', _ended);
      canAsk = false;
      expect((await open()).choices, isNot(contains('orchard')));
    });

    // Harm: it came back while the person typed the code, and a second server takes its name.
    test('that answers again while its identity is brought starts nothing, and the identity is taken off', () async {
      await settings.rememberHostUp('orchard', _ended);
      final setup = await open();
      await confirm(setup, IdentityWay.fromKeePassXc);
      final before = brought();
      brought = () {
        answers = true;
        return before;
      };
      await setup.prepare();
      expect(setup.prepareProblem, contains('answers again'));
      expect(started, isEmpty);
      expect(commands.single, contains('--remove $_digest'));
      expect(settings.hostUp('orchard')!.stored, _ended.stored);
    });

    // Harm: a start refused at once, as by the lock, loses the only record of the earlier server.
    test('keeps its earlier setup where the new one never got into its server', () async {
      await settings.rememberHostUp('orchard', _ended);
      final setup = await open();
      await confirm(setup, IdentityWay.fromKeePassXc);
      final preparing = setup.prepare();
      await _until(() => processes.isNotEmpty);
      processes.single
        ..line(const host.Step('ssh', host.StepState.refused, fix: 'The key was refused.'))
        ..end(host.Exit.refused);
      await preparing;
      expect(settings.hostUp('orchard')!.stored, _ended.stored);
    });

    test('is not listed while a command runs for it', () async {
      await settings.rememberHostUp('orchard', _ended);
      runs.busy = true;
      expect((await open()).choices, isNot(contains('orchard')));
    });

    test('is not listed where its setup never ended', () async {
      await settings.rememberHostUp('orchard', signedSetup);
      expect((await open()).choices, isNot(contains('orchard')));
    });

    // Harm: it came back between the choice and the confirmation, and a second server takes its name.
    test('that answers again at the confirmation starts nothing and keeps its setup', () async {
      await settings.rememberHostUp('orchard', _ended);
      final setup = await open();
      await confirm(setup, IdentityWay.fromKeePassXc);
      answers = true;
      await setup.prepare();
      expect(setup.prepareProblem, contains('answers again'));
      expect(asked, isEmpty);
      expect(started, isEmpty);
      expect(settings.hostUp('orchard')!.stored, _ended.stored);
    });

    // Harm: leaving before the confirmation loses the only record of the earlier server.
    test('keeps its earlier setup where nothing was started', () async {
      await settings.rememberHostUp('orchard', _ended);
      final setup = await open();
      await confirm(setup, IdentityWay.fromKeePassXc);
      expect(settings.hostUp('orchard')!.stored, _ended.stored);
      brought = () => null;
      await setup.prepare();
      expect(setup.prepareProblem, contains('was not brought back'));
      expect(started, isEmpty);
      expect(settings.hostUp('orchard')!.stored, _ended.stored);
    });
  });

  // Harm: the server is set up under new keys while its card names the old ones, or against a key nobody confirmed.
  test('the identity is brought before the setup starts, checked by the confirmed key and the card', () async {
    final setup = await open();
    await confirm(setup, IdentityWay.fromKeePassXc);
    final preparing = setup.prepare();
    await _until(() => processes.isNotEmpty);
    expect(asked, [
      {
        'host': 'orchard',
        'address': '192.0.2.7',
        'key': _newKey,
        'card': _cardKey,
        'own': hostKey,
        'file': '/home/a/keys.kdbx',
      },
    ]);
    expect(started.single, containsAllInOrder(['--identity-sha256', _digest, '--identity-key', _cardKey]));
    expect(started.single, isNot(contains('--identity-stdin')));
    processes.single
      ..line(const host.Step('up', host.StepState.done, address: '192.0.2.7'))
      ..line(
        host.Step(
          'host',
          host.StepState.host,
          host: host.PreparedHost.read({...sshCompletion(), 'address': '192.0.2.7', 'ssh_host_key': _cardKey}),
        ),
      )
      ..end(0);
    await preparing;
    final kept = settings.hostUp('orchard')!;
    expect(setup.prepared, isTrue, reason: '${setup.prepareProblem}');
    expect(kept.givenHostKey, _cardKey, reason: "it answers with the identity's key now");
    expect(kept.identity.brought, isNull, reason: 'no later run looks for the file again');
    expect(kept.identity.file, '/home/a/keys.kdbx');
    expect(kept.identity.offered, isFalse, reason: 'it is kept there already');
    expect(kept.arguments(), containsAllInOrder(['--host-key', _cardKey]));
    expect(commands, isEmpty);
    expect(vaultAsked, isZero, reason: 'one setup takes one identity');
  });

  // Harm: by the paper, a KeePassXC file is asked for all the same.
  test('by the code no file is chosen', () async {
    final setup = await open();
    await confirm(setup, IdentityWay.byCode);
    unawaited(setup.prepare());
    await _until(() => processes.isNotEmpty);
    expect(asked.single['file'], isEmpty);
    processes.single.end(1);
  });

  // Harm: the private keys of a server stay on a machine nobody sets up.
  test('a wizard left while the identity was brought takes it off the server again', () async {
    final setup = await open();
    await confirm(setup, IdentityWay.fromKeePassXc);
    final before = brought();
    brought = () {
      setup.dispose();
      left = true;
      return before;
    };
    await setup.prepare();
    expect(started, isEmpty);
    expect(
      commands.single,
      allOf(contains('bring-identity'), contains('--remove $_digest'), contains('--public-key'), contains(_newKey)),
    );
  });

  // Harm: the same, where the command that would take it over could not be started.
  test('an identity brought for a setup that could not start is taken off the server again', () async {
    refusesToStart = const ProcessException('porelo-host', [], 'no such file');
    final setup = await open();
    await confirm(setup, IdentityWay.fromKeePassXc);
    await setup.prepare();
    expect(started, hasLength(1));
    expect(commands.single, contains('--remove $_digest'));
  });

  // Harm: after a restart nothing says that private keys lie on that server, and nothing takes them away.
  test('an identity that waits on the server when the window ended is still told after a restart', () async {
    final run = HostPreparation(
      project: 'orchard',
      session: runs.sessionFor('orchard', signedSetup)..interrupt(),
      record: signedSetup.withIdentity(brought()!),
      settings: settings,
      interrupted: true,
    );
    expect(run.identityWaits, isTrue);
    run.session.restoreProtocol([]);
    expect(run.identityWaits, isTrue);
  });

  // Harm: a server whose setup broke off after the import answers with a key that taking Porelo off refuses.
  test('taking Porelo off names the brought key beside the one compared', () {
    final down = signedSetup.withIdentity(brought()!).takeDownArguments();
    expect(down, containsAllInOrder(['--host-key', hostKey, '--identity-key', _cardKey]));
    expect(signedSetup.takeDownArguments(), isNot(contains('--identity-key')));
  });

  test('a card without a host key refuses a kept identity before anything is typed, and a new server not', () async {
    fixture.cardHostKey = null;
    await access.readAgain();
    final setup = await open();
    setup
      ..name = 'orchard'
      ..identityWay = IdentityWay.byCode;
    expect(setup.whyNotMachine, contains('names no SSH host key'));
    setup.identityWay = IdentityWay.anew;
    expect(setup.whyNotMachine, isNull);
  });

  // Harm: up took the file off as it ended before the import, and every later try ends at the same refusal.
  test('an identity that is gone from the server is brought once more, and the setup goes on', () async {
    runs.bringIdentity =
        ({
          required hostName,
          required address,
          required hostKey,
          required cardKey,
          required publicKey,
          required file,
        }) async {
          asked.add({
            'host': hostName,
            'address': address,
            'key': hostKey,
            'card': cardKey,
            'own': publicKey,
            'file': file,
          });
          return SetupIdentity(
            file: file,
            brought: host.BroughtIdentity(sha256: 'ef' * 32, sshHostKey: cardKey),
          );
        };
    final setup = await open();
    await confirm(setup, IdentityWay.fromKeePassXc);
    unawaited(setup.prepare());
    await _until(() => processes.length == 1);
    processes.first
      ..line(const host.Step('identity', host.StepState.refused, fix: '${host.identityNotThere}. Bring it again.'))
      ..end(host.Exit.refused);
    await _until(() => processes.length == 2);
    expect(asked, hasLength(2));
    expect(asked.last['card'], _cardKey);
    expect(asked.last['own'], hostKey);
    expect(asked.last['key'], _newKey);
    expect(started.last, containsAllInOrder(['--identity-sha256', 'ef' * 32]));
    expect(settings.hostUp('orchard')!.identity.brought!.sha256, 'ef' * 32);
    processes.last.end(1);
  });

  group('what the window keeps of an identity', () {
    setUp(() => settings.rememberHostUp('orchard', _ended.withIdentity(const SetupIdentity(offered: true))));

    test('is offered until the person answers', () async {
      expect(runs.offersIdentity('orchard'), isTrue);
      await runs.identityAnswered('orchard');
      expect(runs.offersIdentity('orchard'), isFalse);
      expect(runs.identityFile('orchard'), isEmpty);
    });

    // Harm: the entry in KeePassXC lacks the read keys added since, and nobody is told.
    test('is older once keys were added, until it is kept again, and only where it is kept in a file', () async {
      await runs.identityGrew('orchard');
      expect(runs.olderIdentities, isEmpty);
      await runs.identityAnswered('orchard', file: '/home/a/keys.kdbx');
      await runs.identityGrew('orchard');
      expect(runs.olderIdentities.single.host, 'orchard');
      expect(runs.olderIdentities.single.file, '/home/a/keys.kdbx');
      await runs.identityAnswered('orchard', file: '/home/a/keys.kdbx');
      expect(runs.olderIdentities, isEmpty);
    });
  });
}

Future<void> _until(bool Function() reached) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (!reached()) {
    if (DateTime.now().isAfter(end)) fail('It did not come to that.');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _Runs extends HostRuns {
  _Runs(super.machines, {super.hostAccess, super.environment, super.runCommand, super.identities});

  /// Whether a command holds the setup's lock.
  bool busy = false;

  @override
  Future<bool> commandRuns(String project, HostUpRecord record) async =>
      busy || await super.commandRuns(project, record);
}
