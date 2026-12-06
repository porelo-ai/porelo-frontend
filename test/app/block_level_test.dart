import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/block_window.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

/// A block whose answer to a level waits until the test lets it go.
class _SlowBlock extends FakeBlock {
  _SlowBlock() : super(id: 'one', name: 'One');

  final held = <Completer<BlockLevelAnswer>>[];

  @override
  Future<BlockLevelAnswer> level(BlockLogLevel level) {
    levels.add(level);
    final answer = Completer<BlockLevelAnswer>();
    held.add(answer);
    return answer.future;
  }
}

void main() {
  late BlockWindow window;
  late _SlowBlock block;

  setUp(() {
    final settings = Settings(MemorySettingsStore());
    final backend = FakeBackend([]);
    addTearDown(backend.stop);
    block = _SlowBlock();
    window = BlockWindow.of(
      (hostOf) {
        hostOf('one');
        return [block];
      },
      machines: Machines(settings, reach: (machine) => backend, tunnels: FakeTunnels()),
      shell: ShellModel(),
      settings: settings,
    );
    addTearDown(window.dispose);
  });

  // Harm: each window of the application tells every block the level again and says a refusal again.
  test('the level at start is told once however many windows ask', () async {
    final first = window.tellAtStart(BlockLogLevel.info);
    await pumpEventQueue();
    block.held.single.complete(const BlockLevelAnswer(null, whyNot: 'another window set it'));
    expect(await first, ['One keeps its own log level: another window set it']);
    expect(await window.tellAtStart(BlockLogLevel.info), isEmpty);
    expect(block.levels, hasLength(1));
    expect(window.levelRefusals.value, hasLength(1));
  });

  // Harm: a late answer to an earlier level brings back a refusal the newer level took away.
  test('an answer to a level a later one replaced is not kept', () async {
    final early = window.chooseLevel(BlockLogLevel.info);
    await pumpEventQueue();
    final late = window.chooseLevel(BlockLogLevel.debug);
    await pumpEventQueue();
    block.held[1].complete(BlockLevelAnswer(BlockLogLevel.debug));
    expect(await late, isEmpty);
    block.held[0].complete(const BlockLevelAnswer(null, whyNot: 'stale'));
    expect(await early, isEmpty);
    expect(window.levelRefusals.value, isEmpty);
  });
}
