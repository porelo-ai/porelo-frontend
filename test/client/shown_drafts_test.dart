// Linux only: it stands the mock daemon on a unix socket, and on GitHub's Windows runner a test
// through it hung where no timeout could end it.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_reports.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The drafts a task showed, as the window reads them over a real socket: the watch's first answer and its changes,
/// and the bytes read in pieces and checked against what the watch named.
void main() {
  late MockDaemon daemon;
  late MockMachine machine;
  const task = 'porelo-checkout-shell';

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  setUp(() async {
    final started = daemon = MockDaemon();
    await started.start();
    final stood = machine = MockMachine(started, situation: 'work', pace: Duration.zero);
    addTearDown(() async {
      await stood.close();
      await started.stop();
    });
  });

  List<int> bytesOf(int length) => List<int>.generate(length, (index) => index * 7 % 251);

  test('the first answer holds every kept draft, and each later one what changed', () async {
    machine.show(task, 'png', bytesOf(10), name: 'one.png', width: 2, height: 3);
    final client = await connect();
    final changes = StreamIterator(client.shown(task));
    addTearDown(changes.cancel);

    expect(await changes.moveNext(), isTrue);
    expect(changes.current.whole, isTrue, reason: 'the first answer is the whole list');
    expect(changes.current.drafts.single.number, 1);
    expect(changes.current.drafts.single.name, 'one.png');
    expect((changes.current.drafts.single.width, changes.current.drafts.single.height), (2, 3));

    machine.show(task, 'gif', bytesOf(4));
    expect(await changes.moveNext(), isTrue);
    expect(changes.current.whole, isFalse, reason: 'a later answer names only what changed');
    expect(changes.current.drafts.single.number, 2);

    machine.dropDraft(task, 1);
    expect(await changes.moveNext(), isTrue);
    expect(changes.current.drafts.single.number, 1);
    expect(changes.current.drafts.single.dropped, isTrue, reason: 'a pushed-out draft comes once more, marked');
  });

  test('the bytes are read in pieces from each offset and checked whole', () async {
    final bytes = bytesOf(1000);
    machine.shownPiece = 300;
    machine.show(task, 'png', bytes);
    final client = await connect();
    final draft = (await client.shown(task).first).drafts.single;

    expect(await client.shownContent(task, draft), bytes);
    expect(machine.shownContentRead, <String>['$task/1@0', '$task/1@300', '$task/1@600', '$task/1@900']);
  });

  test('bytes whose digest is not the one named are refused', () async {
    final bytes = bytesOf(50);
    machine.show(task, 'png', bytes, sha256: crypto.sha256.convert(utf8.encode('other')).toString());
    final client = await connect();
    final draft = (await client.shown(task).first).drafts.single;

    await expectLater(client.shownContent(task, draft), throwsA(isA<DraftDiffers>()));
  });

  test('more bytes than named are refused before the rest is read', () async {
    machine.shownPiece = 10;
    machine.show(task, 'png', bytesOf(100), size: 15);
    final client = await connect();
    final draft = (await client.shown(task).first).drafts.single;

    await expectLater(client.shownContent(task, draft), throwsA(isA<DraftDiffers>()));
    expect(machine.shownContentRead, hasLength(2), reason: 'nothing past the named size is asked for');
  });

  test('fewer bytes than named are refused', () async {
    machine.show(task, 'png', bytesOf(20), size: 40);
    final client = await connect();
    final draft = (await client.shown(task).first).drafts.single;

    await expectLater(client.shownContent(task, draft), throwsA(isA<DraftDiffers>()));
  });

  test('a draft said to be larger than any draft is not read at all', () async {
    final client = await connect();
    final draft = ShownDraft(number: 1, kind: 'png', size: mostDraftBytes + 1, sha256: 'a' * 64);

    await expectLater(client.shownContent(task, draft), throwsA(isA<DraftDiffers>()));
    expect(machine.shownContentRead, isEmpty);
  });

  test('a draft no longer kept is NoSuchDraft, and a task that showed nothing lists none', () async {
    machine.show(task, 'png', bytesOf(5));
    final client = await connect();
    final draft = (await client.shown(task).first).drafts.single;
    machine.dropDraft(task, 1);

    await expectLater(
      client.shownContent(task, draft),
      throwsA(isA<DaemonRefusal>().having((error) => error.name, 'error', 'NoSuchDraft')),
    );
    expect((await client.shown('porelo-elsewhere-nobody').first).drafts, isEmpty);
  });

  test('a machine without Shown is FeatureNotSupported, for drafts alone', () async {
    daemon.remove('Shown');
    final client = await connect();

    await expectLater(client.shown(task).first, throwsA(isA<FeatureNotSupported>()));
    expect(await client.tasks(), isNotEmpty, reason: 'everything else still answers');
  });

  test('an answer without its number, kind, size or digest is refused', () {
    final whole = <String, dynamic>{
      'number': 1,
      'kind': 'png',
      'size': 1,
      'sha256': 'a' * 64,
      'at': '2026-12-01T08:00:00Z',
      'name': '',
    };
    for (final missing in <String>['number', 'kind', 'size', 'sha256']) {
      expect(
        () => contract.ShownDraft.fromJson(<String, dynamic>{...whole}..remove(missing)),
        throwsA(isA<BrokenAnswer>()),
        reason: missing,
      );
    }
    for (final broken in <Map<String, dynamic>>[
      {'sha256': 'not hex'},
      {'number': 0},
    ]) {
      expect(
        () => ShownDraft.from(contract.ShownDraft.fromJson(<String, dynamic>{...whole, ...broken})),
        throwsFormatException,
        reason: '$broken',
      );
    }
    expect(() => contract.ShownAnswer.fromJson(const <String, dynamic>{}), throwsA(isA<BrokenAnswer>()));
  });
}
