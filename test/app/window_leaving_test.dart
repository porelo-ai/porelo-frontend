import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart' show Task;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/window_leaving.dart';

import '../features/support/world.dart';

/// Tunnels whose letting go is recorded in [log], held until [held] completes where it is set.
class _Tunnels extends FakeTunnels {
  _Tunnels(this.log);

  final List<String> log;
  Completer<void>? held;

  @override
  Future<void> dropEverything() async {
    log.add('tunnels let go');
    await held?.future;
    await super.dropEverything();
  }
}

const _other = Machine(name: 'other', socketPath: '/tmp/other.sock');

typedef _Open = ({Machines machines, FakeBackend here, FakeBackend there, List<String> log, _Tunnels tunnels});

/// This computer with its usual work and `other` with one task running, each with one question waiting.
Future<_Open> _open() async {
  final log = <String>[];
  final here = FakeBackend(World.work)..nodeId = 'here';
  final there = FakeBackend(<Task>[World.aTask('porelo-other-shell', 'other')])..nodeId = 'there';
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final tunnels = _Tunnels(log);
  final machines = Machines(settings, reach: (machine) => machine.name == _other.name ? there : here, tunnels: tunnels);
  addTearDown(() {
    machines.dispose();
    settings.dispose();
  });
  await machines.of(machines.current).untilAsked();
  await machines.add(_other);
  await machines.of(_other).untilAsked();
  await pumpEventQueue();
  here.asking.add(World.blocked('telemetry.example.test'));
  there.asking.add(World.blocked('pub.dev', task: 'porelo-other-shell'));
  await pumpEventQueue();
  return (machines: machines, here: here, there: there, log: log, tunnels: tunnels);
}

/// Leaves the window of [o], recording each question in its log; [blocks] and [quit] are the answers, and
/// [stillThere] the window.
Future<bool> _leave(
  _Open o, {
  bool blocks = true,
  bool quit = true,
  bool Function()? stillThere,
  void Function()? whileBlocksAsk,
}) => WindowLeaving(o.machines).letGo(
  confirmBlocks: () async {
    o.log.add('blocks asked');
    whileBlocksAsk?.call();
    return blocks;
  },
  confirmQuit: (running, waiting) async {
    o.log.add('quit asked: ${running.join(', ')}; $waiting waiting');
    return quit;
  },
  letGoOfTheForwards: () async => o.log.add('forwards let go'),
  letGoOfTheServiceForwards: () async => o.log.add('service forwards let go'),
  letGoOfTheViews: () async => o.log.add('views let go'),
  stillThere: stillThere ?? () => true,
);

void main() {
  // Harm: what a building block has unsaved, lost without a word.
  test('a building block not agreed to leave asks nothing more and ends nothing', () async {
    final o = await _open();

    final leaves = await _leave(o, blocks: false);

    expect(leaves, isFalse);
    expect(o.log, <String>['blocks asked']);
  });

  test('nothing more is asked or ended once the window went while the blocks asked', () async {
    final o = await _open();
    var there = true;

    final leaves = await _leave(o, stillThere: () => there, whileBlocksAsk: () => there = false);

    expect(leaves, isFalse);
    expect(o.log, <String>['blocks asked']);
  });

  test('the quit question is given every running task on every machine and every question waiting', () async {
    final o = await _open();
    final here = o.machines.current.name;

    await _leave(o, quit: false);

    expect(o.log, <String>[
      'blocks asked',
      'quit asked: porelo-checkout-shell on $here, porelo-billing-shell on $here, porelo-billing-audit on $here, '
          'porelo-other-shell on other; 2 waiting',
    ]);
  });

  // Harm: running work and waiting questions cut off after the person said to stay.
  test('a quit refused ends nothing and lets go of nothing', () async {
    final o = await _open();

    final leaves = await _leave(o, quit: false);

    expect(leaves, isFalse);
    expect(o.log, hasLength(2));
  });

  test('agreed, the tunnels, the forwards of both kinds and the views are let go', () async {
    final o = await _open();

    final leaves = await _leave(o);

    expect(leaves, isTrue);
    expect(
      o.log.skip(2),
      unorderedEquals(<String>['tunnels let go', 'forwards let go', 'service forwards let go', 'views let go']),
    );
  });

  test('the forwards are let go while the tunnels still hang', () async {
    final o = await _open();
    final held = o.tunnels.held = Completer<void>();

    final leaving = _leave(o);
    await pumpEventQueue();

    expect(
      o.log.skip(2),
      unorderedEquals(<String>['tunnels let go', 'forwards let go', 'service forwards let go', 'views let go']),
    );
    held.complete();
    expect(await leaving, isTrue);
  });
}
