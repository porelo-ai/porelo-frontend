import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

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

void main() {
  late _Store disk;
  late Settings settings;
  late Machines machines;
  late ShellModel shell;
  late WindowBlockHost host;

  setUp(() {
    disk = _Store();
    settings = Settings(disk);
    machines = Machines(settings);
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

  test('a frame not on screen refuses, and a task function not built is not offered', () {
    expect(() => host.say('words'), throwsA(isA<BlockRefusal>()));
    expect(host.readTasks('x'), throwsA(isA<BlockRefusal>().having((each) => each.notOffered, 'not offered', isTrue)));
  });
}
