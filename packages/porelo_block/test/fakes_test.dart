import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';

const _order = BlockStartOrder(
  project: 'acme',
  repository: 'app',
  agent: 'claude',
  model: 'one',
  mode: 'unattended',
  prompt: 'Build it.',
  parts: {'rights': <String>[], 'projectServices': false},
  title: 'Start the author',
  pressed: true,
);

void main() {
  test('a function the window was not given is refused as not offered, never answered as done', () {
    final host = FakeBlockHost();
    addTearDown(host.dispose);
    final notOffered = throwsA(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue));
    expect(host.startTask('box', _order), notOffered);
    expect(host.runHere(['true']), notOffered);
    expect(host.unlockVault('box'), notOffered);
    expect(host.started, isEmpty, reason: 'a start not offered was not asked of a machine');
  });

  test('tasks not read are null and reading them fails, where an empty list is one', () async {
    final host = FakeBlockHost();
    addTearDown(host.dispose);
    expect(host.tasks('box').value, isNull);
    await expectLater(host.readTasks('box'), throwsA(isA<BlockRefusal>()));
    host.tasks('box').value = const [];
    expect(await host.readTasks('box'), isEmpty);
    expect(host.tasks('other').value, isNull, reason: 'one machine read says nothing of another');
  });

  test('a start lands on the machine it names', () async {
    final host = FakeBlockHost();
    addTearDown(host.dispose);
    host.starting = (machine, order, onEvent) async =>
        BlockStarted(BlockTask(machine: machine, project: order.project, name: 'acme-app'));
    final started = await host.startTask('second', _order);
    expect(started.task.machine, 'second');
    expect(host.started.single.$1, 'second');
  });

  test('a value longer than the store takes is refused and changes nothing', () async {
    final store = FakeBlockStore();
    await store.write('key', 'kept');
    await expectLater(store.write('key', 'ä' * (BlockStore.most ~/ 2 + 1)), throwsA(isA<BlockRefusal>()));
    expect(store.read('key'), 'kept');
    await store.write('key', 'ä' * (BlockStore.most ~/ 2));
    expect(store.read('key'), hasLength(BlockStore.most ~/ 2));
  });

  test('a place of no machine is not the same place of one', () {
    expect(const BlockPlace(place: 'board'), isNot(const BlockPlace(machine: 'box', place: 'board')));
  });

  test('a block has rows at the top apart from those of a machine', () {
    final block = FakeBlock();
    addTearDown(block.dispose);
    block.entries(null).value = [const BlockEntry(id: 'board', place: 'board', label: 'Board', icon: IconData(0xe000))];
    expect(block.entries('box').value, isEmpty);
    expect(block.entries(null).value.single.count, isNull, reason: 'a count not known is none, not 0');
  });
}
