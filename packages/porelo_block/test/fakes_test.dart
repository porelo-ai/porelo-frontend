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

  // Harm: a block takes a window that cannot connect for a machine without the service, and tells the person so.
  group('connect', () {
    test('a window without it says not offered, never that the service is absent', () async {
      final host = FakeBlockHost();
      addTearDown(host.dispose);
      await expectLater(
        host.connect('box', 'planner'),
        throwsA(
          isA<BlockRefusal>()
              .having((each) => each.notOffered, 'notOffered', isTrue)
              .having((each) => each is BlockConnectRefused, 'a connect failure', isFalse),
        ),
      );
    });

    test('the fake answers the connection it was given', () async {
      final host = FakeBlockHost()
        ..connecting = (machine, service) async =>
            BlockConnection(machine: machine, service: service, address: '/run/x.sock', proven: 'opaque principal');
      addTearDown(host.dispose);
      final connection = await host.connect('box', 'planner');
      expect(
        (connection.machine, connection.service, connection.address, connection.proven),
        ('box', 'planner', '/run/x.sock', 'opaque principal'),
      );
      expect(host.connected, [('box', 'planner')]);
    });

    for (final failure in BlockConnectFailure.values) {
      test('the fake answers ${failure.name}', () async {
        final host = FakeBlockHost()
          ..connecting = (machine, service) async =>
              throw BlockConnectRefused.fromMachine(failure.name, 'said by the machine');
        addTearDown(host.dispose);
        await expectLater(
          host.connect('box', 'planner'),
          throwsA(
            isA<BlockConnectRefused>()
                .having((each) => each.failure, 'failure', failure)
                .having((each) => each.notOffered, 'notOffered', isFalse)
                .having((each) => each.byMachine, 'byMachine', isTrue),
          ),
        );
      });
    }

    test("a word the window does not know is refused, in the machine's words", () {
      final refusal = BlockConnectRefused.fromMachine('rateLimited', 'too many', parameters: {'after': 5});
      expect(refusal.failure, BlockConnectFailure.refused);
      expect((refusal.name, refusal.words), ('rateLimited', 'too many'));
      expect(refusal.parameters, {'after': 5});
    });
  });

  group('certify', () {
    final until = DateTime.utc(2026, 12, 7);

    test('a window without it says not offered, in its stream', () async {
      final host = FakeBlockHost();
      addTearDown(host.dispose);
      await expectLater(
        host.certify('box', 'acme', 'planner', 2, until),
        emitsError(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue)),
      );
    });

    test('the fake tells the asking, each key and the certificates', () async {
      final host = FakeBlockHost()
        ..certifying = (machine, project, purpose, count, until) => Stream.fromIterable([
          const BlockCertifyAsking(),
          for (var done = 1; done <= count; done++) BlockCertifyProgress(done: done, count: count),
          BlockCertified(certificates: ['one', 'two'], principal: 'opaque', validBefore: until),
        ]);
      addTearDown(host.dispose);
      final asked = host.certify('box', 'acme', 'planner', 2, until);
      expect(host.certified, hasLength(1), reason: 'recorded when asked, before it is listened to');
      final events = await asked.toList();
      expect(events.first, isA<BlockCertifyAsking>());
      expect(events.whereType<BlockCertifyProgress>().map((each) => each.done), [1, 2]);
      final certified = events.last as BlockCertified;
      expect(certified.certificates, ['one', 'two']);
      expect((certified.principal, certified.validBefore), ('opaque', until));
      expect(host.certified, [('box', 'acme', 'planner', 2, until)]);
    });

    for (final failure in BlockCertifyFailure.values) {
      test('the fake answers ${failure.name}', () async {
        final host = FakeBlockHost()
          ..certifying = (machine, project, purpose, count, until) =>
              Stream.error(BlockCertifyRefused.fromMachine(failure.name, 'said by the machine'));
        addTearDown(host.dispose);
        await expectLater(
          host.certify('box', 'acme', 'planner', 1, until),
          emitsError(
            isA<BlockCertifyRefused>()
                .having((each) => each.failure, 'failure', failure)
                .having((each) => each.byMachine, 'byMachine', isTrue),
          ),
        );
      });
    }

    test("a word the window does not know is declined, in the machine's words", () {
      final refusal = BlockCertifyRefused.fromMachine('vaultShut', 'the vault is shut');
      expect(refusal.failure, BlockCertifyFailure.declined);
      expect((refusal.name, refusal.words), ('vaultShut', 'the vault is shut'));
    });
  });
}
