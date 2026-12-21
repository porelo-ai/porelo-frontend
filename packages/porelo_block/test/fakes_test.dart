import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';

void main() {
  test('a function the window was not given is refused as not offered, never answered as done', () {
    final host = FakeBlockHost();
    addTearDown(host.dispose);
    final notOffered = throwsA(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue));
    expect(host.unlockVault('box'), notOffered);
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

  test('a value longer than the store takes is refused and changes nothing', () async {
    final store = FakeBlockStore();
    await store.write('key', 'kept');
    await expectLater(store.write('key', 'ä' * (BlockStore.most ~/ 2 + 1)), throwsA(isA<BlockRefusal>()));
    expect(store.read('key'), 'kept');
    await store.write('key', 'ä' * (BlockStore.most ~/ 2));
    expect(store.read('key'), hasLength(BlockStore.most ~/ 2));
  });

  // Harm: a block's test cannot see what release, head or lead it handed, so a wrong one passes.
  testWidgets('the stand-in keeps the release, head and lead it was handed, and null for each it was not', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    final host = FakeBlockHost()..certifying = FakeKeyStock().certify;
    addTearDown(host.dispose);
    final until = DateTime.utc(2030);
    final release = BlockRelease(
      work: 'story “CCNG 7”',
      purpose: 'planner/run-1',
      repositories: const ['web'],
      wholeProject: false,
      tasks: 2,
      until: until,
    );
    await host.certify('box', 'demo', 'planner/run-1', 2, until, release: release).drain<void>();
    await host.certify('box', 'demo', 'planner/run-1', 2, until).drain<void>();
    expect(host.releases, [release, null]);
    expect(host.certified, hasLength(2));

    String head() => 'Work on story';
    Widget lead(BuildContext context) => const SizedBox();
    final steps = <BlockWizardStep>[];
    await host.wizard(
      context,
      title: 'with',
      steps: steps,
      changes: ChangeNotifier(),
      startLabel: () => 'Start',
      start: () async => true,
      canCancel: () => true,
      head: head,
      lead: lead,
    );
    await host.wizard(
      context,
      title: 'without',
      steps: steps,
      changes: ChangeNotifier(),
      startLabel: () => 'Start',
      start: () async => true,
      canCancel: () => true,
    );
    expect(host.wizards, ['with', 'without']);
    expect(host.wizardParts, [(head, lead), (null, null)]);

    expect(host.latestReleaseEnd(), isNull);
    host.latestEnd = until;
    expect(host.latestReleaseEnd(), until);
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

  // Harm: a block's name reaches the daemon, or a room's address, as something other than a name.
  group('openConversation', () {
    for (final (project, conversation) in [
      ('', 'plan-1'),
      ('demo', ''),
      ('../demo', 'plan-1'),
      ('demo', 'plan-1/../other'),
      ('demo', '#room:server'),
      ('demo', 'Plan-1'),
      ('demo', 'plan-1\n'),
      ('demo', '-plan'),
      ('demo', 'p' * 49),
    ]) {
      test("'$conversation' of '$project' is wrong use, refused before anything is asked", () async {
        final host = FakeBlockHost()..conversing = (machine, project, conversation) async {};
        addTearDown(host.dispose);
        await expectLater(
          host.openConversation('box', project, conversation),
          throwsA(
            isA<BlockRefusal>()
                .having((each) => each.name, 'name', 'wrongUse')
                .having((each) => each.notOffered, 'notOffered', isFalse),
          ),
        );
        expect(host.conversations, isEmpty);
      });
    }

    // Harm: a screen hides or breaks the chat of every plan, since a plan's own name does not pass.
    test('a plan is opened by its name, and a window without it says not offered', () async {
      const plan = 'plan-3f2504e0-4f89-41d3-9a0c-0305e82c3301';
      final host = FakeBlockHost();
      addTearDown(host.dispose);
      await expectLater(
        host.openConversation('box', 'demo', plan),
        throwsA(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue)),
      );
      expect(host.conversations, isEmpty);
      host.conversing = (machine, project, conversation) async {};
      await host.openConversation('box', 'demo', plan);
      expect(host.conversations, [('box', 'demo', plan)]);
    });
  });

  // Harm: a block takes a window that cannot connect for a machine without the service, and tells the person so.
  group('connect', () {
    const service = BlockService(socket: 'porelo-planner/planner.sock');

    test('a window without it says not offered, never that the service is absent', () async {
      final host = FakeBlockHost();
      addTearDown(host.dispose);
      await expectLater(
        host.connect('box', service),
        throwsA(
          isA<BlockRefusal>()
              .having((each) => each.notOffered, 'notOffered', isTrue)
              .having((each) => each is BlockConnectRefused, 'a connect failure', isFalse),
        ),
      );
    });

    // Harm: a block holds one socket for every call and two calls read each other's answers, or keeps opening sockets
    // on a way the window has let go.
    test('one connection opens a socket for each call, and none after it was let go', () async {
      final host = FakeBlockHost()..connecting = FakeBlockConnection.loopback;
      addTearDown(host.dispose);
      final connection = await host.connect('box', service) as FakeBlockConnection;
      expect((connection.machine, connection.service), ('box', service));
      expect(host.connected, [('box', service)]);
      final ends = StreamIterator(connection.accepted);
      final first = await connection.open();
      final second = await connection.open();
      addTearDown(first.destroy);
      addTearDown(second.destroy);
      expect(await ends.moveNext(), isTrue);
      final firstEnd = ends.current;
      expect(await ends.moveNext(), isTrue);
      final secondEnd = ends.current;
      addTearDown(firstEnd.destroy);
      addTearDown(secondEnd.destroy);
      expect(identical(firstEnd, secondEnd), isFalse, reason: 'two calls, two sockets');
      var ended = false;
      connection.done.then((_) => ended = true).ignore();
      await pumpEventQueue();
      expect(ended, isFalse, reason: 'done stands while the way is held');
      await connection.drop();
      await pumpEventQueue();
      expect(ended, isTrue, reason: 'done ends once the way is let go');
      await expectLater(
        connection.open(),
        throwsA(isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.unreachable)),
      );
      expect(connection.opened, 2);
    });

    // Harm: a block names a socket outside the account's runtime directory and the window reaches for it.
    for (final socket in [
      '../porelo/porelo.sock',
      'porelo/../../etc/socket',
      '/run/user/1000/porelo.sock',
      '',
      'porelo//planner.sock',
      './planner.sock',
      'porelo\\planner.sock',
    ]) {
      test("a socket '$socket' is wrong use, refused before anything is asked", () async {
        var asked = 0;
        final host = FakeBlockHost()
          ..connecting = (machine, service) {
            asked++;
            return FakeBlockConnection.loopback(machine, service);
          };
        addTearDown(host.dispose);
        await expectLater(
          host.connect('box', BlockService(socket: socket)),
          throwsA(
            isA<BlockConnectRefused>()
                .having((each) => each.failure, 'failure', BlockConnectFailure.wrongUse)
                .having((each) => each.byMachine, 'byMachine', isFalse)
                .having((each) => each.words, 'words', contains("'$socket'")),
          ),
        );
        expect(asked, 0);
        expect(host.connected, isEmpty);
      });
    }

    test('a relay that names no program is wrong use', () {
      for (final relay in const [
        <String>[],
        [''],
        ['   ', 'planner.sock'],
      ]) {
        expect(
          BlockService.check(BlockService(socket: 'porelo-planner/planner.sock', relay: relay)),
          isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.wrongUse),
          reason: 'relay $relay',
        );
      }
      expect(
        BlockService.check(
          const BlockService(socket: 'porelo-planner/planner.sock', relay: ['porelo', 'relay', 'planner.sock']),
        ),
        isNull,
      );
    });

    // Harm: a block's open racing the window letting the way go gets a raw socket error, or a socket nobody takes.
    test(
      'an open while the way is let go is unreachable, and a drop after a close waits for the service to stop',
      () async {
        final host = FakeBlockHost()..connecting = FakeBlockConnection.loopback;
        addTearDown(host.dispose);
        final connection = await host.connect('box', service) as FakeBlockConnection;
        final pending = connection.open();
        connection.close();
        await connection.drop();
        await expectLater(
          pending,
          throwsA(
            isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.unreachable),
          ),
        );
        expect(connection.opened, 0);
      },
    );

    for (final failure in BlockConnectFailure.values.where((each) => each != BlockConnectFailure.wrongUse)) {
      test('the fake answers ${failure.name}', () async {
        final host = FakeBlockHost()
          ..connecting = (machine, service) async =>
              throw BlockConnectRefused.fromMachine(failure.name, 'said by the machine');
        addTearDown(host.dispose);
        await expectLater(
          host.connect('box', service),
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
        host.certify('box', 'acme', 'planner/run-1', 2, until),
        emitsError(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue)),
      );
    });

    // Harm: a block that asks for its count again has more keys made than it plans to use, or sends a difference.
    test('the stock is topped up to the count asked for, and the same count again makes nothing', () async {
      final stock = FakeKeyStock();
      final host = FakeBlockHost()..certifying = stock.certify;
      addTearDown(host.dispose);
      final asked = host.certify('box', 'acme', 'planner/run-1', 3, until);
      expect(host.certified, hasLength(1), reason: 'recorded when asked, before it is listened to');
      final events = await asked.toList();
      expect(events.first, isA<BlockCertifyAsking>());
      expect(events.whereType<BlockCertifyProgress>().map((each) => (each.done, each.count)), [(1, 3), (2, 3), (3, 3)]);
      final certified = events.last as BlockCertified;
      expect((certified.made, certified.count, certified.validBefore), (3, 3, until));
      expect(host.certified.single, ('box', 'acme', 'planner/run-1', 3, until));

      final again = await host.certify('box', 'acme', 'planner/run-1', 3, until).toList();
      expect(again, hasLength(1), reason: 'nobody is asked for nothing');
      expect(((again.single as BlockCertified).made, (again.single as BlockCertified).count), (0, 3));

      expect(stock.use('box', 'acme', 'planner/run-1'), isTrue);
      final topped = await host.certify('box', 'acme', 'planner/run-1', 3, until).toList();
      expect((topped.last as BlockCertified).made, 1, reason: 'one used, one made');
      expect(stock.held('box', 'acme', 'planner/run-1'), 3);
      expect(stock.held('box', 'acme', 'planner/run-2'), 0, reason: "one purpose's stock is not another's");
    });

    // Harm: a key a start used while a certify ran is counted again, or two certifies at once fill past the count.
    test('a key used or certified meanwhile is kept, and two at once never pass the count', () async {
      final stock = FakeKeyStock();
      final host = FakeBlockHost()..certifying = stock.certify;
      addTearDown(host.dispose);
      await host.certify('box', 'acme', 'planner/run-1', 1, until).toList();
      final events = StreamIterator(host.certify('box', 'acme', 'planner/run-1', 3, until));
      expect(await events.moveNext(), isTrue);
      expect(events.current, isA<BlockCertifyAsking>());
      expect(stock.use('box', 'acme', 'planner/run-1'), isTrue);
      final rest = <BlockCertifyEvent>[];
      while (await events.moveNext()) {
        rest.add(events.current);
      }
      final certified = rest.last as BlockCertified;
      expect((certified.made, certified.count), (2, 2), reason: 'the used key stays used');

      final both = await Future.wait([
        host.certify('box', 'acme', 'planner/run-2', 3, until).toList(),
        host.certify('box', 'acme', 'planner/run-2', 3, until).toList(),
      ]);
      expect(stock.held('box', 'acme', 'planner/run-2'), 3);
      expect(both.map((each) => (each.last as BlockCertified).made).fold(0, (a, b) => a + b), 3);
    });

    for (final failure in BlockCertifyFailure.values) {
      test('the fake answers ${failure.name}', () async {
        final host = FakeBlockHost()
          ..certifying = (machine, project, purpose, count, until) =>
              Stream.error(BlockCertifyRefused.fromMachine(failure.name, 'said by the machine'));
        addTearDown(host.dispose);
        await expectLater(
          host.certify('box', 'acme', 'planner/run-1', 1, until),
          emitsError(
            isA<BlockCertifyRefused>()
                .having((each) => each.failure, 'failure', failure)
                .having((each) => each.byMachine, 'byMachine', isTrue),
          ),
        );
      });
    }

    // Harm: an order that cannot hold reaches the person or the machine.
    for (final (name, purpose, count) in [
      ('a count of 0', 'planner/run-1', 0),
      ('a count below 0', 'planner/run-1', -2),
      ('a blank purpose', '  ', 1),
    ]) {
      test('$name is wrong use, refused before anyone is asked', () async {
        var asked = 0;
        final host = FakeBlockHost()
          ..certifying = (machine, project, purpose, count, until) {
            asked++;
            return const Stream.empty();
          };
        addTearDown(host.dispose);
        await expectLater(
          host.certify('box', 'acme', purpose, count, until),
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

    test("a word the window does not know is declined, in the machine's words", () {
      final refusal = BlockCertifyRefused.fromMachine('vaultShut', 'the vault is shut');
      expect(refusal.failure, BlockCertifyFailure.declined);
      expect((refusal.name, refusal.words), ('vaultShut', 'the vault is shut'));
    });
  });

  // Harm: a command or terminal meant for one machine lands on another, or a run not offered is taken for done.
  group('run and terminal', () {
    test('a window without run or terminal says not offered', () async {
      final host = FakeBlockHost();
      addTearDown(host.dispose);
      final notOffered = throwsA(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue));
      await expectLater(host.run('box', const ['echo', 'marker']), notOffered);
      await expectLater(host.terminal('box'), notOffered);
      expect(host.ran, isEmpty);
      expect(host.terminalsOn, isEmpty);
    });

    test('each lands on the machine it names', () async {
      final host = FakeBlockHost()
        ..runningOn = ((machine, argv) async => BlockRun(0, '$machine ran ${argv.last}', ''))
        ..opening = (machine) async {};
      addTearDown(host.dispose);
      expect((await host.run('second', const ['echo', 'marker'])).out, 'second ran marker');
      await host.terminal('third', typedLine: 'echo marker', title: 'A title');
      expect(host.ran.single.$1, 'second');
      expect(host.terminalsOn.single, ('third', 'echo marker', 'A title', null));
    });
  });
}
