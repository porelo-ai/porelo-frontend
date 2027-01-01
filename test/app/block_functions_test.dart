import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/window_log.dart';
import 'package:porelo_frontend/src/ui/organization_access_dialogs.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';

import '../features/support/world.dart';
import '../support/said.dart';

/// A machine whose limits line waits where a test holds it.
class _Machine extends FakeBackend {
  _Machine() : super(const []) {
    theProjectsItHas = [];
  }

  Completer<void>? holdsLimits;

  @override
  Future<String> limitsLine() async {
    await holdsLimits?.future;
    return super.limitsLine();
  }
}

/// A frame that counts what a block has it ask the person.
class _Frame implements BlockFrame {
  final unlocks = <Completer<bool>>[];
  final handings = <Completer<bool>>[];
  final terminals = <String?>[];

  @override
  Future<void> terminalHere(String? typedLine, {String? title, String? explanation}) async => terminals.add(typedLine);

  @override
  Future<bool> unlockVaultHere() {
    unlocks.add(Completer());
    return unlocks.last.future;
  }

  @override
  Future<bool> handOnForgeTokenHere(String origin) {
    handings.add(Completer());
    return handings.last.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A vault answering [state], or failing where there is none.
class _Vault extends FakeBackend {
  _Vault(this.state) : super(const []);

  final VaultState? state;

  @override
  Future<VaultState> credentials() async => state ?? (throw StateError('no Porelo answers there'));
}

Project _project(String name, List<Map<String, dynamic>> repositories) =>
    Project.from(said(contract.Project.fromJson, {'name': name, 'repositories': repositories}));

void main() {
  late _Machine here;
  late _Machine there;
  late Settings settings;
  late Machines machines;
  late WindowBlockHost host;
  late _Frame frame;
  const second = Machine(name: 'there', socketPath: '/nowhere/there.sock');

  setUp(() async {
    here = _Machine();
    there = _Machine();
    settings = Settings(MemorySettingsStore());
    machines = Machines(
      settings,
      reach: (machine) => machine.name == second.name ? there : here,
      tunnels: FakeTunnels(),
    );
    await machines.load();
    await machines.add(second);
    host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    host.frame = frame = _Frame();
    addTearDown(machines.dispose);
    addTearDown(host.dispose);
    await pumpEventQueue();
    machines.select(machines.all.firstWhere((each) => each.name != second.name));
  });

  // Harm: where no runtime directory is set, a service running for the account is not found; on a Mac the window looks
  // for a daemon of this computer and proves its socket through Linux calls, which throws there.
  test('an unset or blank runtime directory is the account\'s own, and Windows and macOS have none', () {
    String? of(Map<String, String> environment, {String on = 'linux'}) =>
        Backend.runtimeDirectoryIn(environment, on, uid: () => '1006');
    expect(of({'XDG_RUNTIME_DIR': '/run/own'}), '/run/own');
    expect(of({'XDG_RUNTIME_DIR': ''}), '/run/user/1006');
    expect(of(const {}), '/run/user/1006');
    expect(of({'XDG_RUNTIME_DIR': '/run/own'}, on: 'windows'), isNull);
    expect(of({'XDG_RUNTIME_DIR': '/run/own'}, on: 'macos'), isNull);
    expect(of(const {}, on: 'macos'), isNull);
    expect(host.runtimeDirectory, Backend.runtimeDirectory);
  });

  // Harm: a block plans the default project, or plans a project from another repository than its own.
  test(
    'a machine is told with its projects, the default one marked, each with its own repository\'s upstream',
    () async {
      there.theProjectsItHas = [
        _project('demo', [
          {'name': 'code', 'own': false, 'upstream': 'https://example.org/code.git'},
          {'name': 'demo', 'own': true, 'upstream': 'https://example.org/demo.git'},
        ]),
        _project('loose', [
          {'name': 'code', 'own': false, 'upstream': 'https://example.org/code.git'},
        ]),
        _project(defaultProject, const []),
      ];
      await machines.of(second).refresh();

      BlockMachine told(String id) => host.machines.value.singleWhere((each) => each.id == id);
      expect((told('there').current, told('there').watched, told('there').reached), (false, true, true));
      final projects = told('there').projects!.where((each) => !each.isDefault);
      expect(
        {for (final each in projects) each.name: (each.ownRepository, each.upstream)},
        {'demo': ('demo', 'https://example.org/demo.git'), 'loose': (null, null)},
      );
      expect(told('there').projects!.where((each) => each.isDefault).map((each) => each.name), [defaultProject]);
      expect(told(machines.current.name).current, isTrue);
      machines.select(second);
      expect(told('there').current, isTrue, reason: 'a block asks the machine shown first');
    },
  );

  // Harm: a project the organization removed, listed on two machines, is never forgotten by the block.
  test('a project gone everywhere is on no machine until the machine is read again', () async {
    for (final machine in [here, there]) {
      machine.theProjectsItHas = [_project('demo', const [])];
    }
    final fleets = [for (final each in machines.all) machines.of(each)];
    await Future.wait([for (final each in fleets) each.refresh()]);
    bool listed(String id) =>
        host.machines.value.singleWhere((each) => each.id == id).projects!.any((each) => each.name == 'demo');
    expect([for (final each in machines.all) listed(each.name)], [true, true]);
    host.projectGone('demo');
    expect([for (final each in machines.all) listed(each.name)], [false, false]);
    await machines.of(second).refresh();
    expect(listed('there'), isTrue, reason: 'read again, it still lists it');
    expect(listed(machines.current.name), isFalse);
  });

  // Harm: another machine's ask opens this computer's vault, or puts a token into it, which that machine never reads.
  test('an unlock or a hand-on for a listed machine that is not this computer asks the person nothing', () async {
    final notOffered = throwsA(isA<BlockRefusal>().having((refusal) => refusal.notOffered, 'notOffered', isTrue));
    await expectLater(host.unlockVault('there'), notOffered);
    await expectLater(host.handOnForgeToken('there', 'https://github.com'), notOffered);
    expect([...frame.unlocks, ...frame.handings], isEmpty);
  });

  // Harm: a block takes this window's missing connect or certify for a service the machine does not have, and tells the
  // person so.
  test('a connect to another machine and a certify are not offered, never answered as absent or declined', () async {
    final notOffered = isA<BlockRefusal>()
        .having((refusal) => refusal.notOffered, 'notOffered', isTrue)
        .having((refusal) => refusal is BlockConnectRefused || refusal is BlockCertifyRefused, 'a failure', isFalse);
    await expectLater(
      host.connect(second.name, const BlockService(socket: 'porelo-planner/planner.sock')),
      throwsA(notOffered),
    );
    await expectLater(
      host.certify(
        machines.current.name,
        'demo',
        'planner/run-1',
        2,
        DateTime.utc(2026, 12, 7),
        release: BlockRelease(
          work: 'story “CCNG 7”',
          purpose: 'planner/run-1',
          repositories: const ['web'],
          wholeProject: false,
          tasks: 2,
          until: DateTime.utc(2026, 12, 7),
        ),
      ),
      emitsError(notOffered),
    );
  });

  // Harm: an order that cannot hold is told as a window that cannot certify, so the block never learns its own fault.
  test('a certify order that cannot hold is wrong use, not not offered', () async {
    await expectLater(
      host.certify(
        machines.current.name,
        'demo',
        'planner/run-1',
        0,
        DateTime.utc(2026, 12, 7),
        release: BlockRelease(
          work: 'story “CCNG 7”',
          purpose: 'planner/run-1',
          repositories: const ['web'],
          wholeProject: false,
          tasks: 0,
          until: DateTime.utc(2026, 12, 7),
        ),
      ),
      emitsError(
        isA<BlockCertifyRefused>()
            .having((refusal) => refusal.failure, 'failure', BlockCertifyFailure.wrongUse)
            .having((refusal) => refusal.notOffered, 'notOffered', isFalse),
      ),
    );
  });

  // Harm: a socket outside the runtime directory is told as a window that cannot connect, so the block never learns
  // its own fault.
  test('a service whose socket leaves the runtime directory is wrong use, not not offered', () async {
    await expectLater(
      host.connect(machines.current.name, const BlockService(socket: '../other/porelo.sock')),
      throwsA(
        isA<BlockConnectRefused>()
            .having((refusal) => refusal.failure, 'failure', BlockConnectFailure.wrongUse)
            .having((refusal) => refusal.words, 'words', contains('../other/porelo.sock')),
      ),
    );
  });

  // Harm: a command or terminal meant for a machine with no command line runs on this computer, as the person here.
  test('a command and a terminal on a listed machine with no command line are refused', () async {
    var ranHere = false;
    host.runProgram = (program, arguments, {inDirectory, environment = const {}, input}) async {
      ranHere = true;
      return (code: 0, out: '', err: '');
    };
    final refused = throwsA(isA<BlockRefusal>().having((refusal) => refusal.name, 'name', 'NoCommandLine'));
    await expectLater(host.run('there', const ['echo', 'marker']), refused);
    await expectLater(host.terminal('there', typedLine: 'echo marker'), refused);
    expect(ranHere, isFalse);
    expect(frame.terminals, isEmpty);
  });

  // Harm: on Windows a command meant for a Linux machine runs on Windows itself, as the person there.
  test(
    'on Windows a command for a machine with no command line, or for a computer with no Porelo, runs nowhere',
    () async {
      final before = desk;
      desk = WindowsDesk(const {});
      addTearDown(() => desk = before);
      var ranHere = false;
      host.runProgram = (program, arguments, {inDirectory, environment = const {}, input}) async {
        ranHere = true;
        return (code: 0, out: '', err: '');
      };
      for (final (machine, name) in [('there', 'NoCommandLine'), (machines.current.name, 'unreachable')]) {
        final refused = throwsA(isA<BlockRefusal>().having((refusal) => refusal.name, 'name', name));
        await expectLater(host.run(machine, const ['echo', 'marker']), refused);
        await expectLater(host.terminal(machine, typedLine: 'echo marker'), refused);
      }
      expect(ranHere, isFalse);
      expect(frame.terminals, isEmpty);
    },
  );

  // Harm: a window with no frame answers as if the vault stood open or a token stood there.
  test('a window with no frame on screen refuses an unlock and a hand-on', () async {
    host.frame = null;
    final noFrame = throwsA(isA<BlockRefusal>().having((refusal) => refusal.name, 'name', 'NoFrame'));
    await expectLater(host.unlockVault(machines.current.name), noFrame);
    await expectLater(host.handOnForgeToken(machines.current.name, 'https://github.com'), noFrame);
  });

  // Harm: one unlock or hand-on that failed or ended answers every later ask, so the person is never asked again.
  test('an unlock and a hand-on run anew once the one before ended or failed', () async {
    final id = machines.current.name;
    for (final (ask, asked) in [
      (() => host.unlockVault(id), frame.unlocks),
      (() => host.handOnForgeToken(id, 'https://github.com'), frame.handings),
    ]) {
      final failing = ask();
      await pumpEventQueue();
      asked.single.completeError(StateError('closed'));
      await expectLater(failing, throwsStateError);
      final again = ask();
      await pumpEventQueue();
      expect(asked, hasLength(2));
      asked.last.complete(true);
      expect(await again, isTrue);
      final third = ask();
      await pumpEventQueue();
      expect(asked, hasLength(3));
      asked.last.complete(false);
      expect(await third, isFalse);
    }
  });

  // Harm: a vault that is missing, locked or not answering is told to a block as open.
  test('this computer\'s vault stands open only where Porelo says it exists and can be read', () async {
    VaultState vault({required bool exists, required bool readable}) =>
        VaultState(vault: '/v', exists: exists, credentials: const [], readable: readable, records: const []);
    Future<bool> open(VaultState? state) => isThisComputersVaultOpen(localBackend: _Vault(state));
    expect(await open(vault(exists: true, readable: true)), isTrue);
    expect(await open(vault(exists: true, readable: false)), isFalse);
    expect(await open(vault(exists: false, readable: true)), isFalse);
    expect(await open(null), isFalse);
  });

  // Harm: a block waits on what it starts here with other limits than the person set on that machine.
  test('a block is told each machine\'s own limits', () {
    machineLimits.keep('there', 'x', LimitFactors.parse('services=2.0,machines=3.0,polling=4.0,retries=5.0'));
    addTearDown(() => machineLimits.forget('there'));
    final limits = host.limits('there');
    expect((limits.services, limits.machines, limits.polling, limits.retries), (2.0, 3.0, 4.0, 5.0));
    expect(host.limits(machines.current.name).services, 1.0);
    expect(() => host.limits('gone'), throwsA(isA<BlockRefusal>()));
  });

  // Harm: a block looks for its service before this computer gave its limits, and follows others for the whole session.
  test('a block is told that the limits were asked only once this computer answered', () async {
    final slow = _Machine()..holdsLimits = Completer<void>();
    final own = Settings(MemorySettingsStore());
    final late = Machines(own, reach: (_) => slow, tunnels: FakeTunnels());
    final waiting = WindowBlockHost('b', machines: late, shell: ShellModel(), settings: own);
    addTearDown(late.dispose);
    addTearDown(waiting.dispose);
    await late.load();
    var asked = false;
    unawaited(waiting.limitsAsked.then((_) => asked = true));
    await pumpEventQueue();
    expect(asked, isFalse);
    slow.holdsLimits!.complete();
    await pumpEventQueue();
    expect(asked, isTrue);
  });

  // Harm: the planner's page of a host stays shut while the WSL distribution of this computer is stopped, or opens it
  // on limits that never follow the person's once it runs, or drops records before their age is known.
  test(
    'a block does not wait for this computer while its distribution is stopped, and follows it once it runs',
    () async {
      final stopped = _Machine()..absent = const NotNow('Ubuntu is stopped.', stopped: true);
      final own = Settings(MemorySettingsStore());
      final late = Machines(own, reach: (_) => stopped, tunnels: FakeTunnels());
      final waiting = WindowBlockHost('b', machines: late, shell: ShellModel(), settings: own);
      addTearDown(late.dispose);
      addTearDown(waiting.dispose);
      await late.load();
      var asked = false;
      var given = false;
      unawaited(waiting.limitsAsked.then((_) => asked = true));
      unawaited(late.untilLocalLimitsAsked().then((_) => given = true));
      await pumpEventQueue();
      expect((asked, given), (true, false));

      stopped
        ..absent = null
        ..holdsLimits = Completer<void>();
      unawaited(late.watching(late.all.first)!.connect());
      await pumpEventQueue();
      asked = false;
      unawaited(waiting.limitsAsked.then((_) => asked = true));
      await pumpEventQueue();
      expect((asked, given), (false, false), reason: 'it runs, so its limits are waited for');
      stopped.holdsLimits!.complete();
      await pumpEventQueue();
      expect((asked, given), (true, true));
    },
  );

  // Harm: what a block says of a service it does not trust is written nowhere, or as another block's.
  test('a block\'s words are written into the window\'s log under its id and the machine\'s name', () async {
    final folder = Directory.systemTemp.createTempSync('block-log-');
    final before = windowLog;
    windowLog = WindowLog(
      folder.path,
      level: ValueNotifier(LogLevel.warn),
      keepPrivate: (_, {directory = false}) async {},
    );
    await windowLog.ready();
    addTearDown(() {
      windowLog = before;
      folder.deleteSync(recursive: true);
    });
    host.log(BlockLogLevel.warn, 'the service is not trusted', machine: 'there');
    host.log(BlockLogLevel.debug, 'a detail');
    final written = File('${folder.path}/${WindowLog.fileName}').readAsLinesSync();
    expect(written.single, allOf(contains(' WARN  [there] '), contains('b: the service is not trusted')));
  });

  // Harm: a service found after the window started logs at its own level, not the one the person chose.
  test('a block reads the level the person chose, and hears of a change', () async {
    expect(host.logLevel.value, BlockLogLevel.info);
    final told = <BlockLogLevel>[];
    host.logLevel.addListener(() => told.add(host.logLevel.value));
    await settings.setLogLevel(LogLevel.debug);
    expect(told, [BlockLogLevel.debug]);
  });

  // Harm: a failed command is taken for done, its words are lost, or a command is run other than the one named.
  test('a command a block runs here is run as named, and answers its exit code and both outputs', () async {
    final ran = <List<String>>[];
    host.runProgram = (program, arguments, {inDirectory, environment = const {}, input}) async {
      ran.add([program, ...arguments]);
      return (code: 5, out: 'said', err: 'refused');
    };
    final answer = await host.run(machines.current.name, const ['echo', 'one', 'two words']);
    expect((answer.exit, answer.out, answer.err), (5, 'said', 'refused'));
    await expectLater(host.run(machines.current.name, const []), throwsA(isA<BlockRefusal>()));
    final onThisComputer = await host.run(machines.current.name, const ['echo', 'marker']);
    expect(onThisComputer.exit, 5);
    expect(ran, [
      ['echo', 'one', 'two words'],
      ['echo', 'marker'],
    ]);
  });
}
