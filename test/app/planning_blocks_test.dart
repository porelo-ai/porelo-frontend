import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/blocks.dart';

const _here = BlockMachine(
  id: 'here',
  name: 'here',
  kind: 'local',
  isThisComputer: true,
  current: true,
  watched: true,
  reached: true,
  reach: '',
);

/// The blocks the window is compiled with, each over a window of its own that answers it alone.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, FakeBlockHost> hosts;
  late List<FakeBlockConnection> ways;

  List<Block> made() {
    hosts = {};
    ways = [];
    return makeBlocks(
      (id) => hosts.putIfAbsent(
        id,
        () => FakeBlockHost()
          ..machines.value = const [_here]
          ..connecting = (machine, service) async {
            final way = await FakeBlockConnection.loopback(machine, service);
            ways.add(way);
            return way;
          },
      ),
    );
  }

  // Harm: one of the two is missing, or both keep what they keep in one store and overwrite each other.
  test('the window makes the board and the plans, each over a window part of its own', () {
    final blocks = made();
    addTearDown(() => [for (final block in blocks) block.dispose()]);
    expect([for (final block in blocks) block.id], ['board', 'plans']);
    expect(hosts.keys.toSet(), {'board', 'plans'});
    for (final block in blocks) {
      expect(
        [
          for (final row in block.entries('here').value)
            if (row.parent == null) row.label,
        ],
        [block.name],
      );
    }
  });

  // Harm: each block opens a way of its own to the planner, or the first to go takes the other's away.
  test('both use one connection, which ends with the second of them', () async {
    final blocks = made();
    while (ways.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await pumpEventQueue();
    expect(ways, hasLength(1));
    var ended = false;
    ways.single.done.then((_) => ended = true).ignore();

    blocks.first.dispose();
    await pumpEventQueue();
    expect(ended, isFalse, reason: 'the plans still use it');
    blocks.last.dispose();
    await pumpEventQueue();
    expect(ended, isTrue);
    expect(ways, hasLength(1));
  });

  // Harm: the planner is named twice in About, or its level refused twice in the person's words for one choice.
  test('the planner is named once in About, and its log and its commands come from one block', () {
    final blocks = made();
    addTearDown(() => [for (final block in blocks) block.dispose()]);
    expect(blocks.expand((block) => block.about.value), hasLength(1));
    expect(blocks.last.logFiles, isEmpty);
    expect(blocks.last.commands(null), isEmpty);
  });

  test('the planner is told a log level by one block alone', () async {
    final blocks = made();
    addTearDown(() => [for (final block in blocks) block.dispose()]);
    for (final host in hosts.values) {
      host.connecting = null;
    }
    final refusals = [for (final block in blocks) (await block.level(BlockLogLevel.debug)).whyNot].nonNulls;
    expect(refusals, hasLength(1));
  });
}
