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
        host.connect('box', 'acme', 'planner'),
        throwsA(
          isA<BlockRefusal>()
              .having((each) => each.notOffered, 'notOffered', isTrue)
              .having((each) => each is BlockConnectRefused, 'a connect failure', isFalse),
        ),
      );
    });

    test('the fake answers the connection it was given', () async {
      final host = FakeBlockHost()
        ..connecting = (machine, project, service) async =>
            BlockConnection(machine: machine, service: service, address: '/run/x.sock', proven: 'opaque principal');
      addTearDown(host.dispose);
      final connection = await host.connect('box', 'acme', 'planner');
      expect(
        (connection.machine, connection.service, connection.address, connection.proven),
        ('box', 'planner', '/run/x.sock', 'opaque principal'),
      );
      expect(host.connected, [('box', 'acme', 'planner')]);
    });

    for (final failure in BlockConnectFailure.values) {
      test('the fake answers ${failure.name}', () async {
        final host = FakeBlockHost()
          ..connecting = (machine, project, service) async =>
              throw BlockConnectRefused.fromMachine(failure.name, 'said by the machine');
        addTearDown(host.dispose);
        await expectLater(
          host.connect('box', 'acme', 'planner'),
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
    const one = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOne one@block';
    const two = 'ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAITwo=';

    test('a window without it says not offered, in its stream', () async {
      final host = FakeBlockHost();
      addTearDown(host.dispose);
      await expectLater(
        host.certify('box', 'acme', 'planner', const [one, two], until, BlockCertifyKind.block),
        emitsError(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue)),
      );
    });

    test('the fake tells the asking, each key and the certificates', () async {
      final host = FakeBlockHost()
        ..certifying = (machine, project, purpose, keys, until, kind) => Stream.fromIterable([
          const BlockCertifyAsking(),
          for (var done = 1; done <= keys.length; done++) BlockCertifyProgress(done: done, count: keys.length),
          BlockCertified(
            certificates: [for (final key in keys) 'cert of $key'],
            principal: 'opaque',
            validBefore: until,
          ),
        ]);
      addTearDown(host.dispose);
      final asked = host.certify('box', 'acme', 'planner', const [one, two], until, BlockCertifyKind.block);
      expect(host.certified, hasLength(1), reason: 'recorded when asked, before it is listened to');
      final events = await asked.toList();
      expect(events.first, isA<BlockCertifyAsking>());
      expect(events.whereType<BlockCertifyProgress>().map((each) => each.done), [1, 2]);
      final certified = events.last as BlockCertified;
      expect(certified.certificates, ['cert of $one', 'cert of $two'], reason: "in the keys' order, one each");
      expect((certified.principal, certified.validBefore), ('opaque', until));
      expect(host.certified.single.$1, 'box');
      expect(host.certified.single.$2, 'acme');
      expect(host.certified.single.$4, [one, two]);
      expect(host.certified.single.$6, BlockCertifyKind.block);
    });

    for (final failure in BlockCertifyFailure.values) {
      test('the fake answers ${failure.name}', () async {
        final host = FakeBlockHost()
          ..certifying = (machine, project, purpose, keys, until, kind) =>
              Stream.error(BlockCertifyRefused.fromMachine(failure.name, 'said by the machine'));
        addTearDown(host.dispose);
        await expectLater(
          host.certify('box', 'acme', 'planner', const [one], until, BlockCertifyKind.service),
          emitsError(
            isA<BlockCertifyRefused>()
                .having((each) => each.failure, 'failure', failure)
                .having((each) => each.byMachine, 'byMachine', isTrue),
          ),
        );
      });
    }

    // Harm: an order that cannot hold reaches the person or the machine, or a service is signed for keys not its own.
    for (final (name, keys, kind) in [
      ('a service with two keys', const [one, two], BlockCertifyKind.service),
      ('no keys', const <String>[], BlockCertifyKind.block),
      ('a private key line', const ['-----BEGIN OPENSSH PRIVATE KEY-----'], BlockCertifyKind.block),
      ('a key of two lines', const ['$one\nssh-ed25519 AAAA'], BlockCertifyKind.block),
      ('a certificate', const ['ssh-ed25519-cert-v01@openssh.com AAAAIGNlcnQ= cert'], BlockCertifyKind.block),
      ('a key twice', const [one, '$one other comment'], BlockCertifyKind.block),
    ]) {
      test('$name is wrong use, refused before anyone is asked', () async {
        var asked = 0;
        final host = FakeBlockHost()
          ..certifying = (machine, project, purpose, keys, until, kind) {
            asked++;
            return const Stream.empty();
          };
        addTearDown(host.dispose);
        await expectLater(
          host.certify('box', 'acme', 'planner', keys, until, kind),
          emitsError(
            isA<BlockCertifyRefused>()
                .having((each) => each.failure, 'failure', BlockCertifyFailure.wrongUse)
                .having((each) => each.byMachine, 'byMachine', isFalse),
          ),
        );
        expect(asked, 0);
        expect(host.certified, isEmpty);
      });
    }

    test('a service with its one key and keys of a block pass the order check', () {
      expect(BlockCertifyOrder.check(const [one], BlockCertifyKind.service), isNull);
      expect(BlockCertifyOrder.check(const [one, two], BlockCertifyKind.block), isNull);
      expect(
        BlockCertifyOrder.check(const [
          'sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5 key',
        ], BlockCertifyKind.service),
        isNull,
        reason: "a security key's public key is one to certify",
      );
    });

    test("a word the window does not know is declined, in the machine's words", () {
      final refusal = BlockCertifyRefused.fromMachine('vaultShut', 'the vault is shut');
      expect(refusal.failure, BlockCertifyFailure.declined);
      expect((refusal.name, refusal.words), ('vaultShut', 'the vault is shut'));
    });
  });
}
