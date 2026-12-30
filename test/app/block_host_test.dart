import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/tunnel.dart' show TunnelState;
import 'package:porelo_frontend/src/app/window_log.dart';
import 'package:porelo_frontend/client.dart';

import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../features/support/world.dart' show FakeBackend, FakeTunnels;

class _Store implements SettingsStore {
  Map<String, Object?> kept = {};
  Completer<void>? holding;
  bool failing = false;

  @override
  Future<Map<String, Object?>> read() async => kept;

  @override
  Future<void> write(Map<String, Object?> values) async {
    await holding?.future;
    if (failing) throw StateError('disk full');
    kept = values;
  }
}

/// A frame that records each machine opened, with its section.
class _Frame implements BlockFrame {
  final opened = <(String, MachineSection?)>[];
  final chats = <(String, String, String)>[];

  @override
  Future<void> openConversation(Machine machine, String project, String conversation) async =>
      chats.add((machine.name, project, conversation));

  @override
  void openMachine(Machine machine, {MachineSection? section}) => opened.add((machine.name, section));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Store disk;
  late Settings settings;
  late Machines machines;
  late FakeBackend backend;
  late ShellModel shell;
  late WindowBlockHost host;

  setUp(() {
    disk = _Store();
    settings = Settings(disk);
    machines = Machines(
      settings,
      reach: (_) => backend = FakeBackend(const <Task>[])..absent = const Disconnected('nobody there'),
    );
    shell = ShellModel();
    host = WindowBlockHost('b', machines: machines, shell: shell, settings: settings);
    addTearDown(machines.dispose);
    addTearDown(host.dispose);
  });

  // Harm: a machine whose projects nobody read is taken for one with none.
  test('a machine is told with its projects unknown until they were read', () {
    final told = host.machines.value.single;
    expect(told.id, machines.current.name);
    expect(told.current, isTrue);
    expect(told.projects, isNull);
  });

  // Harm: a call for a machine that went lands on the one shown.
  test('a machine not listed is refused, never replaced by the current one', () {
    expect(() => host.openMachine('gone'), throwsA(isA<BlockRefusal>()));
    expect(() => host.go(const BlockPlace(machine: 'gone', place: 'x')), throwsA(isA<BlockRefusal>()));
    expect(host.unlockVault('gone'), throwsA(isA<BlockRefusal>()));
    expect(shell.section, Section.work);
  });

  // Harm: a block's button opens the machine's page, or another section, where it names the Installation entry.
  test('a machine is opened at its Installation entry, at its page without a section, and no other section', () {
    final frame = _Frame();
    host.frame = frame;
    final here = machines.current.name;
    host.openMachine(here, section: 'installation');
    host.openMachine(here);
    expect(frame.opened, [(here, MachineSection.installation), (here, null)]);
    expect(
      () => host.openMachine(here, section: 'vault'),
      throwsA(isA<BlockRefusal>().having((refusal) => refusal.name, 'name', 'NoSection')),
    );
    expect(frame.opened, hasLength(2), reason: 'a section refused opens nothing');
  });

  // Harm: a block opens a chat of a machine that went, or sends on a name no conversation can have.
  test('a chat is opened on the machine named, and a machine not listed or a wrong name opens none', () async {
    final frame = _Frame();
    host.frame = frame;
    final here = machines.current.name;
    await host.openConversation(here, 'demo', 'plan-1');
    await expectLater(host.openConversation('gone', 'demo', 'plan-1'), throwsA(isA<BlockRefusal>()));
    await expectLater(host.openConversation(here, 'demo', '../x'), throwsA(isA<BlockRefusal>()));
    await expectLater(host.openConversation(here, 'De mo', 'plan-1'), throwsA(isA<BlockRefusal>()));
    expect(frame.chats, [(here, 'demo', 'plan-1')]);
  });

  test('a place of this block is told, one of another is none', () {
    var told = 0;
    host.addListener(() => told++);
    host.go(const BlockPlace(place: 'one'));
    expect(host.place, const BlockPlace(place: 'one'));
    expect(told, 1);
    shell.choosePlace(
      const ShellPlace(
        Section.block,
        block: 'other',
        blockPlace: BlockPlace(place: 'one'),
      ),
    );
    expect(host.place, isNull);
    expect(told, 2);
  });

  // Harm: a block believes an offer is noted as handed, starts it, and a crash loses the note.
  test('a kept value ends once it is on disk, and one that fails throws and is not held', () async {
    disk.holding = Completer<void>();
    var ended = false;
    final writing = host.store.write('k', 'v').then((_) => ended = true);
    await pumpEventQueue();
    expect(ended, isFalse);
    disk.holding!.complete();
    await writing;
    expect((disk.kept['blocks'] as Map)['b'], {'k': 'v'});

    disk.failing = true;
    await expectLater(host.store.write('k', 'w'), throwsA(isA<StateError>()));
    expect(host.store.read('k'), 'v');
    disk.failing = false;
    await expectLater(host.store.write('k', 'x' * (BlockStore.most + 1)), throwsA(isA<BlockRefusal>()));

    final again = Settings(disk);
    await again.load();
    expect(again.blockValue('b', 'k'), 'v');
    expect(again.blockValue('other', 'k'), isNull);
  });

  test('a frame not on screen refuses, and a machine not listed has no tasks to be read', () {
    expect(() => host.say('words'), throwsA(isA<BlockRefusal>()));
    expect(() => host.tasks('x'), throwsA(isA<BlockRefusal>().having((each) => each.name, 'name', 'NoMachine')));
  });

  // Harm: a machine that cannot list its starts reads as one with none, or a stop nobody made as one done.
  test(
    'starts nobody told of are unknown, a stop that did not end one is said, and the held back stay with their machine',
    () async {
      final here = machines.current.name;
      expect(host.starts(here).value, isNull);
      backend
        ..absent = null
        ..startsNow = null;
      await machines.watching(machines.current)!.connect();
      expect(host.starts(here).value, isNull);
      backend.sayStarts(const [RunningStart(id: 's1', project: 'billing', callerKey: 'k1')]);
      await pumpEventQueue();
      expect(host.starts(here).value!.single.callerKey, 'k1');
      backend.stopAnswers = const StartStopped('NOT_STOPPED', 'its container does not answer');
      await expectLater(
        host.stopStart(here, 's1'),
        throwsA(isA<BlockRefusal>().having((each) => each.words, 'words', 'its container does not answer')),
      );
      const waits = BlockHeldStart(project: 'billing', title: 'billing #21', waitsFor: 'waits for a free place');
      host.holdStarts(here, [waits]);
      expect(host.heldStarts(here), [waits]);
      host.holdStarts(here, const []);
      expect(host.heldStarts(here), isEmpty);
      expect(() => host.starts('x'), throwsA(isA<BlockRefusal>()));
      expect(() => host.holdStarts('x', const []), throwsA(isA<BlockRefusal>()));
    },
  );

  // Harm: a block believes a value kept that a full disk refused, or one refused comes back with the next write.
  test('a refused value is not kept by a later write, and the file says when it was refused', () async {
    disk.holding = Completer<void>();
    disk.failing = true;
    final a = host.store.write('k', 'A');
    final b = host.store.write('k', 'B');
    final failing = [expectLater(a, throwsStateError), expectLater(b, throwsStateError)];
    disk.holding!.complete();
    await Future.wait(failing);
    expect(host.store.read('k'), isNull);
    disk.failing = false;
    await host.store.write('other', 'C');
    expect((disk.kept['blocks'] as Map)['b'], {'other': 'C'});
  });

  test('a file that cannot be written refuses the value', () async {
    final folder = Directory.systemTemp.createTempSync('block-store-');
    addTearDown(() => folder.deleteSync(recursive: true));
    File('${folder.path}/taken').writeAsStringSync('a file where the folder would be');
    final kept = Settings(FileSettingsStore(file: File('${folder.path}/taken/frontend.json')));
    await expectLater(kept.keepBlockValue('b', 'k', 'v'), throwsA(isA<FileSystemException>()));
    expect(kept.blockValue('b', 'k'), isNull);
    await kept.setLogLevel(LogLevel.debug);
  });

  // Harm: a token for another machine is put into this computer's vault.
  test('a listed machine that is not this computer by its socket is refused what reaches the vault here', () async {
    final local = Machine.local();
    final named = Machine.local(environment: const {'PORELO_SOCKET': '/elsewhere/porelod.sock'});
    expect(WindowBlockHost.isHere(local), local.isThisComputer);
    expect(WindowBlockHost.isHere(named), isFalse);
    expect(host.machines.value.single.isThisComputer, WindowBlockHost.isHere(machines.current));
  });

  // Harm: on Windows the planner's page of a host says that connecting is not offered, whatever runs there.
  test('on Windows a service of a connected host is offered, and one of a host not connected is unreachable', () async {
    const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
    final before = desk;
    desk = WindowsDesk(const {});
    addTearDown(() => desk = before);
    final tunnels = FakeTunnels();
    final onWindows = Machines(
      settings,
      reach: (_) => FakeBackend(const <Task>[]),
      tunnels: tunnels,
      thisComputersDistribution: () async => null,
    );
    addTearDown(onWindows.dispose);
    await onWindows.load();
    final card = Machine.fromHostCard(
      HostCardSsh(
        name: 'alpha',
        address: 'alpha.example.org',
        sshPort: 22,
        hostKey: key,
        login: 'alice',
        publicKey: key,
      ),
      socketPath: '',
      sshConfig: r'C:\ssh\alpha.conf',
    );
    await onWindows.add(card);
    var asked = 0;
    final there = WindowBlockHost(
      'b',
      machines: onWindows,
      shell: shell,
      settings: settings,
      // No real ssh: a system that has one answers with words of its own.
      startSsh: (program, arguments) async {
        asked++;
        throw ProcessException(program, arguments, 'not there');
      },
    );
    addTearDown(there.dispose);
    Matcher unreachable(String words) => throwsA(
      isA<BlockConnectRefused>()
          .having((refusal) => refusal.failure, 'failure', BlockConnectFailure.unreachable)
          .having((refusal) => refusal.words, 'words', contains(words)),
    );
    const service = BlockService(socket: 'porelo-planner/planner.sock');
    await expectLater(there.connect('alpha', service), unreachable('could not be started'));
    expect(asked, 1);
    tunnels.of(card)!.state = TunnelState.down;
    await expectLater(there.connect('alpha', service), unreachable('alpha is not connected in this window'));
  });
}
