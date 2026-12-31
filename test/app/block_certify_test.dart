import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_contracts_daemon/task_certificates.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/task_certifying.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';

import '../features/support/world.dart';

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
const _certifier = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB person';

StockKey _wanted(String name, {String project = 'acme', DateTime? until}) => StockKey(
  name: name,
  principal: 'task:$project:$name',
  key: _key,
  keyId: 'porelo task $name by person',
  until: until,
);

/// A frame that knows of the projects in no organization what the test sets.
class _Frame implements BlockFrame {
  bool sure = true;
  Completer<void>? pending;
  final asked = <(String machine, String project)>[];

  @override
  Future<bool> inNoOrganization(Machine machine, String project) async {
    asked.add((machine.name, project));
    await pending?.future;
    return sure;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A machine with a stock of task keys, answering as the test sets it.
class _Stock extends FakeBackend implements CertifiesStock {
  _Stock() : super(const []);

  List<StockKey> wanted = const [];
  int left = 0;
  List<String> certifiers = const [_certifier];
  int lockedFor = 0;
  bool vaultOpen = true;
  StockCertificateRefused? refusing;
  Object? keyStockFails;
  Object? certifyFails;
  Completer<void>? pending;

  final asked = <(String project, String purpose, int count, DateTime until)>[];
  final releases = <StockRelease>[];
  final handed = <(String purpose, List<String> certificates)>[];

  @override
  Future<KeyStockAnswer> keyStock(
    String project,
    String purpose,
    int count,
    DateTime until, {
    required StockRelease release,
  }) async {
    asked.add((project, purpose, count, until));
    releases.add(release);
    await pending?.future;
    if (keyStockFails case final failure?) throw failure;
    if (lockedFor > 0) {
      lockedFor--;
      throw const StockVaultLocked();
    }
    return KeyStockAnswer(wanted: wanted, left: left, certifiers: certifiers);
  }

  @override
  Future<int> certifyStock(String project, String purpose, List<String> certificates) async {
    if (refusing case final refused?) throw refused;
    if (certifyFails case final failure?) throw failure;
    handed.add((purpose, certificates));
    return left + certificates.length;
  }

  @override
  Future<bool> vaultReadable() async => vaultOpen;
}

void main() {
  late _Stock stock;
  late Machines machines;
  late WindowBlockHost host;
  late List<(String, List<String>, DateTime, String)> signed;
  const there = Machine(name: 'there', socketPath: '/nowhere/there.sock');
  const plain = Machine(name: 'plain', socketPath: '/nowhere/plain.sock');
  final before = machineSettings.of(null);
  final until = DateTime.now().toUtc().add(const Duration(days: 2));

  setUp(() async {
    machineSettings.keep(
      machineLimits.local ?? '',
      const AccountSettings(certificateDays: 7, cardDays: 365, renewNoticeDays: 14, askedAboutDays: 30, keptDays: 30),
    );
    stock = _Stock();
    final settings = Settings(MemorySettingsStore());
    machines = Machines(
      settings,
      reach: (machine) => machine.name == there.name ? stock : FakeBackend(const []),
      tunnels: FakeTunnels(),
    );
    await machines.load();
    await machines.add(there);
    await machines.add(plain);
    host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    signed = [];
    host.certifyKey = (key, {required project, required certifiers, required until, required release}) async {
      signed.add((key.name, certifiers, until, release));
      return 'cert-${key.name}';
    };
    host.vaultLook = const Duration(milliseconds: 10);
    addTearDown(machines.dispose);
    addTearDown(host.dispose);
    await pumpEventQueue();
  });

  tearDown(() {
    if (before != null) machineSettings.keep(machineLimits.local ?? '', before);
  });

  // Harm: a plan's keys are made but not certified, certified by other keys than the project lets, or handed back short.
  test("each key the stock lacks is certified by the project's certifiers and handed back, saying how many", () async {
    stock
      ..wanted = [_wanted('ahead-0000000a'), _wanted('ahead-0000000b')]
      ..left = 1;

    final events = await _ask(host, 'there', 'planner/run-1', 3, until).toList();

    expect(events.first, isA<BlockCertifyAsking>());
    expect(events.whereType<BlockCertifyProgress>().map((each) => (each.done, each.count)), [(1, 2), (2, 2)]);
    final certified = events.last as BlockCertified;
    expect((certified.made, certified.count, certified.validBefore), (2, 3, until));
    expect(stock.asked.single, ('acme', 'planner/run-1', 3, until));
    expect(signed.map((each) => each.$1), ['ahead-0000000a', 'ahead-0000000b']);
    expect(signed.map((each) => each.$2), everyElement([_certifier]));
    expect(stock.handed.single.$1, 'planner/run-1');
    expect(stock.handed.single.$2, ['cert-ahead-0000000a', 'cert-ahead-0000000b']);
  });

  // Harm: a start whose first certificate was not made, for want of a card, can never be certified again: the machine
  // keeps the key with its first end and refuses every later one.
  test('a key kept from an earlier press is certified no longer than it was made for', () async {
    final first = until.subtract(const Duration(hours: 3));
    stock.wanted = [_wanted('ahead-0000000a', until: first), _wanted('ahead-0000000b')];

    final events = await _ask(host, 'there', 'planner/run-1', 2, until).toList();

    expect(signed.map((each) => each.$3), [first, until]);
    expect((events.last as BlockCertified).validBefore, first);
  });

  // Harm: the same count again asks the person to certify nothing.
  test('a stock that lacks nothing asks nobody', () async {
    stock.left = 3;

    final events = await _ask(host, 'there', 'planner/run-1', 3, until).toList();

    expect(events, hasLength(1));
    expect(((events.single as BlockCertified).made, (events.single as BlockCertified).count), (0, 3));
    expect([...signed, ...stock.handed], isEmpty);
  });

  // Harm: a machine has keys certified for another project, another form of name, twice, or beyond the count pressed.
  for (final (why, wanted, count) in [
    ('another project', [_wanted('ahead-0000000a', project: 'other')], 3),
    ('a name not of a plan', [_wanted('task-1')], 3),
    ('a key twice', [_wanted('ahead-0000000a'), _wanted('ahead-0000000a')], 3),
    ('more than the count', [_wanted('ahead-0000000a'), _wanted('ahead-0000000b')], 1),
  ]) {
    test('a stock asking for $why is declined in words, and nothing is certified', () async {
      stock.wanted = wanted;

      await expectLater(
        _ask(host, 'there', 'planner/run-1', count, until).toList(),
        throwsA(
          isA<BlockCertifyRefused>()
              .having((each) => each.failure, 'failure', BlockCertifyFailure.declined)
              .having((each) => each.words, 'words', contains('none was certified')),
        ),
      );
      expect([...signed, ...stock.handed], isEmpty);
    });
  }

  // Harm: keys outlive the account's certificate days because a block asked for longer, or end earlier than the end
  // the person was shown.
  test("an end past the account's certificate days is refused as too long before anybody is asked", () async {
    stock.wanted = [_wanted('ahead-0000000a')];
    final later = host.latestReleaseEnd()!.add(const Duration(minutes: 1));

    await expectLater(
      _ask(host, 'there', 'planner/run-1', 1, later).toList(),
      throwsA(isA<BlockCertifyRefused>().having((each) => each.failure, 'failure', BlockCertifyFailure.tooLong)),
    );
    expect(stock.asked, isEmpty);
    expect(signed, isEmpty);

    final latest = host.latestReleaseEnd()!;
    final events = await _ask(host, 'there', 'planner/run-1', 1, latest).toList();
    expect(stock.asked.single.$4, latest);
    expect(signed.single.$3, latest);
    expect((events.last as BlockCertified).validBefore, latest);
  });

  // Harm: a locked vault gets keys, or a plan pressed while it was locked needs a second press once it is open.
  test('a locked vault gets no key; once it reads open this order goes on with no new press', () async {
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..lockedFor = 1
      ..vaultOpen = false;
    final events = <BlockCertifyEvent>[];
    final done = _ask(host, 'there', 'planner/run-1', 1, until).forEach(events.add);

    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(events, isEmpty);
    expect([...signed, ...stock.handed], isEmpty);

    stock.vaultOpen = true;
    await done;
    expect(stock.asked, hasLength(2));
    expect(stock.asked.map((each) => each.$2).toSet(), {'planner/run-1'});
    expect((events.last as BlockCertified).made, 1);
  });

  // Harm: two presses at once fill one machine's stock side by side and the person's agent is asked twice over.
  test('one filling per machine at a time', () async {
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..pending = Completer<void>();
    final first = _ask(host, 'there', 'planner/run-1', 1, until).toList();
    final second = _ask(host, 'there', 'planner/run-2', 1, until).toList();
    await pumpEventQueue();

    expect(stock.asked.map((each) => each.$2), ['planner/run-1']);
    stock.pending!.complete();
    await Future.wait([first, second]);
    expect(stock.asked.map((each) => each.$2), ['planner/run-1', 'planner/run-2']);
  });

  // Harm: the agent's refusal, or the machine's of a certificate, is lost, and the plan waits for keys it never gets.
  test("the agent's refusal and the machine's are said in words", () async {
    stock.wanted = [_wanted('ahead-0000000a')];
    host.certifyKey = (key, {required project, required certifiers, required until, required release}) async =>
        throw const CertifyRefused('Your SSH agent pending no key to certify this task with.');
    await expectLater(
      _ask(host, 'there', 'planner/run-1', 1, until).toList(),
      throwsA(isA<BlockCertifyRefused>().having((each) => each.words, 'words', contains('SSH agent'))),
    );

    host.certifyKey = (key, {required project, required certifiers, required until, required release}) async => 'cert';
    stock.refusing = const StockCertificateRefused('ahead-0000000a', 'ends too late');
    await expectLater(
      _ask(host, 'there', 'planner/run-1', 1, until).toList(),
      throwsA(isA<BlockCertifyRefused>().having((each) => each.words, 'words', contains('ahead-0000000a'))),
    );
  });

  // Harm: a machine without a stock is taken for one that refused, and the block says so to the person.
  test('a machine without a stock is not offered, and a blank purpose is wrong use first', () async {
    await expectLater(
      _ask(host, 'plain', 'planner/run-1', 1, until).toList(),
      throwsA(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue)),
    );
    await expectLater(
      _ask(host, 'there', ' ', 1, until).toList(),
      throwsA(isA<BlockCertifyRefused>().having((each) => each.failure, 'failure', BlockCertifyFailure.wrongUse)),
    );
    expect(stock.asked, isEmpty);
  });

  // Harm: a stock key is certified for a task the person did not press, through the agent's real signing path.
  test('a stock key is certified for exactly its own task', () async {
    await expectLater(
      certifyStockKey(
        StockKey(
          name: 'ahead-0000000a',
          principal: 'task:acme:ahead-0000000b',
          key: _key,
          keyId: 'porelo task ahead-0000000a by person',
        ),
        project: 'acme',
        certifiers: const [_certifier],
        until: until,
        release: _release('planner/run-1', 1, until).value,
        run: (program, arguments, {inDirectory, environment = const {}, input}) async =>
            (code: 0, out: '$_certifier\n', err: ''),
      ),
      throwsA(isA<CertifyRefused>()),
    );
  });

  // Harm: a person without a card is sent to an access file their project does not have, or one of an organization to a
  // card that changes nothing there; and a stock somebody can certify is refused for want of a card.
  test('a stock nobody can certify names the card only where the project is surely in no organization', () async {
    host.certifyKey = certifyStockKey;
    final frame = host.frame = _Frame();
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..certifiers = const [];
    Future<String> refusal() => _ask(
      host,
      'there',
      'planner/run-1',
      1,
      until,
    ).toList().then((_) => 'certified', onError: (Object refused) => (refused as BlockCertifyRefused).words);

    expect(await refusal(), noCardToCertify('acme'));
    expect(frame.asked, [('there', 'acme')]);

    frame.sure = false;
    expect(await refusal(), "The host named no key of the project's members to certify with.");

    frame
      ..sure = true
      ..asked.clear();
    host.certifyKey = (key, {required project, required certifiers, required until, required release}) async => 'cert';
    stock.certifiers = const [_certifier];
    expect(await refusal(), 'certified');
    expect(frame.asked, isEmpty);
    expect(stock.handed, hasLength(1));
  });

  // Harm: an organization that does not answer keeps the machine's queue after the person gave up, so no later release
  // is ever certified.
  test('a cancelled order does not wait for whether the project is in no organization', () async {
    final frame = host.frame = _Frame()..pending = Completer<void>();
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..certifiers = const [];
    final waiting = _ask(host, 'there', 'planner/run-1', 1, until).listen((_) {});
    await pumpEventQueue();
    expect(frame.asked, hasLength(1));

    await waiting.cancel();
    stock.certifiers = const [_certifier];
    final next = await _ask(host, 'there', 'planner/run-2', 1, until).toList().timeout(const Duration(seconds: 5));
    expect((next.last as BlockCertified).made, 1);
  });

  // Harm: a stock certificate signed with another key id than the machine named is refused there, so no task starts.
  test('a stock key is signed with the key id the machine named for it', () async {
    List<String>? signedWith;
    await certifyStockKey(
      StockKey(
        name: 'ahead-0000000a',
        principal: 'task:acme:ahead-0000000a',
        key: _key,
        keyId: 'porelo task ahead-0000000a by person',
      ),
      project: 'acme',
      certifiers: const [_key],
      until: until,
      release: _release('planner/run-1', 1, until).value,
      run: (program, arguments, {inDirectory, environment = const {}, input}) async {
        if (arguments.contains('-I')) signedWith = arguments;
        return (code: 0, out: '$_key\n', err: '');
      },
    ).then<Object?>((each) => each, onError: (Object _) => null);
    expect(signedWith, isNotNull);
    expect(signedWith![signedWith!.indexOf('-I') + 1], 'porelo task ahead-0000000a by person');
  });

  // Harm: an order cancelled while the vault is locked keeps the machine's queue, so every later press waits for ever,
  // and asks the machine for keys once the vault opens after all.
  test('a cancelled order ends its wait for the vault, asks nothing more, and frees the machine', () async {
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..lockedFor = 1
      ..vaultOpen = false;
    final waiting = _ask(host, 'there', 'planner/run-1', 1, until).listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(stock.asked, hasLength(1));

    await waiting.cancel();
    stock.vaultOpen = true;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(stock.asked, hasLength(1));

    final next = await _ask(host, 'there', 'planner/run-2', 1, until).toList().timeout(const Duration(seconds: 5));
    expect((next.last as BlockCertified).made, 1);
    expect(stock.asked.map((each) => each.$2), ['planner/run-1', 'planner/run-2']);
  });

  // Harm: a window put away while an order waits for the vault keeps polling the machine and asks it for keys.
  test("the host's end ends an order waiting for the vault", () async {
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..lockedFor = 1
      ..vaultOpen = false;
    final ending =
        WindowBlockHost('c', machines: machines, shell: ShellModel(), settings: Settings(MemorySettingsStore()))
          ..certifyKey = host.certifyKey
          ..vaultLook = const Duration(milliseconds: 10);
    final waiting = _ask(ending, 'there', 'planner/run-1', 1, until).toList();
    await Future<void>.delayed(const Duration(milliseconds: 40));

    ending.dispose();
    stock.vaultOpen = true;
    await expectLater(waiting, throwsA(isA<BlockRefusal>().having((each) => each.words, 'words', contains('closed'))));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(stock.asked, hasLength(1));
    expect([...signed, ...stock.handed], isEmpty);

    // Harm: a block that asks a closed window waits for ever, or has the machine make keys for nobody.
    await expectLater(
      _ask(ending, 'there', 'planner/run-2', 1, until).toList(),
      throwsA(isA<BlockRefusal>().having((each) => each.words, 'words', contains('closed'))),
    );
    expect(stock.asked, hasLength(1));
  });

  // Harm: an order cancelled while queued lets the one behind it fill beside the one under way, and the person's
  // agent is asked for two fillings at once.
  test('an order cancelled in the queue keeps its place until the one before it ends', () async {
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..pending = Completer<void>();
    final first = _ask(host, 'there', 'planner/run-1', 1, until).toList();
    final queued = _ask(host, 'there', 'planner/run-2', 1, until).listen((_) {});
    final third = _ask(host, 'there', 'planner/run-3', 1, until).toList();
    await pumpEventQueue();

    await queued.cancel();
    await pumpEventQueue();
    expect(stock.asked.map((each) => each.$2), ['planner/run-1']);

    stock.pending!.complete();
    await Future.wait([first, third]);
    expect(stock.asked.map((each) => each.$2), ['planner/run-1', 'planner/run-3']);
  });

  // Harm: a daemon without a stock is said to have refused, where the window only does not offer it there.
  test('a daemon that has no KeyStock is not offered', () async {
    stock.keyStockFails = const DaemonRefusal('MethodNotFound');

    await expectLater(
      _ask(host, 'there', 'planner/run-1', 1, until).toList(),
      throwsA(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue)),
    );
  });

  // Harm: the machine's refusal of the certificates reaches the block as a raw error, not as the failure it is.
  test("the machine's refusal of the certificates is read by its name", () async {
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..certifyFails = const DaemonRefusal('notListed', {'message': 'not listed today'});

    await expectLater(
      _ask(host, 'there', 'planner/run-1', 1, until).toList(),
      throwsA(
        isA<BlockCertifyRefused>()
            .having((each) => each.failure, 'failure', BlockCertifyFailure.notListed)
            .having((each) => each.words, 'words', contains('not listed today')),
      ),
    );
  });

  // Harm: the connection breaks after the certificates went out, and the block is told they were refused or taken.
  test('no answer after the certificates went out is said as not known', () async {
    stock
      ..wanted = [_wanted('ahead-0000000a')]
      ..certifyFails = StateError('the connection closed');

    await expectLater(
      _ask(host, 'there', 'planner/run-1', 1, until).toList(),
      throwsA(isA<BlockUnanswered>().having((each) => each.words, 'words', contains('not known'))),
    );
  });

  // Harm: keys are made on the machine for a certify that cannot be given, since how long one may live is unknown.
  test("without the account's settings nothing is asked of the machine", () async {
    machineSettings.forget(machineLimits.local ?? '');
    stock.wanted = [_wanted('ahead-0000000a')];

    await expectLater(
      _ask(host, 'there', 'planner/run-1', 1, until).toList(),
      throwsA(isA<BlockCertifyRefused>().having((each) => each.words, 'words', contains('account settings'))),
    );
    expect(stock.asked, isEmpty);
  });

  // Harm: an answer read short certifies with no certifiers named, so any key of the agent signs.
  for (final (why, reply) in [
    ('no wanted list', <String, dynamic>{'left': 0, 'certifiers': <String>[]}),
    ('a count that is not a number', <String, dynamic>{'wanted': <Object>[], 'left': '3', 'certifiers': <String>[]}),
    (
      'a certifier that is not text',
      <String, dynamic>{
        'wanted': <Object>[],
        'left': 0,
        'certifiers': <Object>[3],
      },
    ),
    ('no certifiers', <String, dynamic>{'wanted': <Object>[], 'left': 0}),
  ]) {
    test('a KeyStock answer with $why does not read', () {
      expect(() => contract.KeyStockAnswer.fromJson(reply), throwsA(isA<contract.BrokenAnswer>()));
    });
  }

  // Harm: an answer the window cannot read reaches the block as a raw error.
  test('an unreadable stock answer is declined in words', () async {
    stock.keyStockFails = const UnreadableAnswer('short');

    await expectLater(
      _ask(host, 'there', 'planner/run-1', 1, until).toList(),
      throwsA(isA<BlockCertifyRefused>().having((each) => each.words, 'words', contains('does not read'))),
    );
  });

  // Harm: a key carries another release than the person was shown, or one the machine's answer put into it, and its
  // tasks reach repositories nobody released.
  test('each key carries the value made from the release alone, whatever the stock answers', () async {
    final release = _release(
      'planner/7',
      2,
      until,
      work: 'story “CCNG 7”',
      repositories: const ['porelo', 'porelo-planner'],
    );
    const value = 'v1:cGxhbm5lci83:c3Rvcnkg4oCcQ0NORyA34oCd:own:porelo,porelo-planner';
    stock.wanted = [_wanted('ahead-0000000a'), _wanted('ahead-0000000b')];

    await _ask(host, 'there', 'planner/7', 2, until, release: release).toList();
    stock
      ..wanted = [_wanted('ahead-0000000c')]
      ..left = 1
      ..certifiers = const [_key, _certifier];
    await _ask(host, 'there', 'planner/7', 2, until, release: release).toList();

    expect(signed.map((each) => each.$4), [value, value, value]);
    expect(stock.releases, hasLength(2));
    for (final asked in stock.releases) {
      expect(asked.work, 'story “CCNG 7”');
      expect(asked.repositories, ['porelo', 'porelo-planner']);
      expect(asked.wholeProject, isFalse);
    }
  });

  // Harm: a start pressed for one offer fills a stock no key may join, or reaches more than its one repository.
  test('a start pressed for one offer carries its one repository, or the whole project, and an empty work', () async {
    stock.wanted = [_wanted('ahead-0000000a')];
    final one = _release('planner/press/offer-1', 1, until, work: '', repositories: const ['web']);
    final whole = _release('planner/press/offer-2', 1, until, work: '', repositories: const [], wholeProject: true);

    await _ask(host, 'there', 'planner/press/offer-1', 1, until, release: one).toList();
    await _ask(host, 'there', 'planner/press/offer-2', 1, until, release: whole).toList();

    expect(signed.map((each) => each.$4), [
      'v1:cGxhbm5lci9wcmVzcy9vZmZlci0x::own:web',
      'v1:cGxhbm5lci9wcmVzcy9vZmZlci0y::project:',
    ]);
  });

  // Harm: a release the machine takes is refused by the window, and the person cannot release that work at all.
  test('a work of 300 emoji, a character assigned in Unicode 16.0 and a name with two dashes are signed', () async {
    stock.wanted = [_wanted('ahead-0000000a')];
    final release = _release(
      'planner/7',
      1,
      until,
      work: '${String.fromCharCode(0x1F600) * 299}${String.fromCharCode(0x1FAE9)}',
      repositories: const ['a--b'],
    );

    await _ask(host, 'there', 'planner/7', 1, until, release: release).toList();

    expect(signed.single.$4, release.value);
  });

  // Harm: a release the machine cannot read, or one wider than the person was shown, reaches the machine's stock or
  // the person's agent; a hidden character makes the work read as other work.
  final later = until.add(const Duration(seconds: 1));
  (String, BlockRelease Function(), String, int, DateTime) beside(String why, BlockRelease Function() release) =>
      (why, release, 'planner/7', 1, until);
  for (final (why, release, purpose, count, end) in <(String, BlockRelease Function(), String, int, DateTime)>[
    beside('a value of 2049 characters', () => _sized(2049, until)),
    beside('a work of 301 code points', () => _release('planner/7', 1, until, work: 'a' * 301)),
    beside('a work of 301 emoji', () => _release('planner/7', 1, until, work: String.fromCharCode(0x1F600) * 301)),
    for (final (name, rune) in [
      ('a line break', 0x0A),
      ('U+200B', 0x200B),
      ('U+202E', 0x202E),
      ('U+2028', 0x2028),
      ('U+E000', 0xE000), // not-a-citation
      ('U+1FAEA', 0x1FAEA),
      ('a lone high surrogate', 0xD800),
      ('a lone low surrogate', 0xDC00),
    ])
      beside(
        'a work holding $name',
        () => _release('planner/7', 1, until, work: 'story ${String.fromCharCode(rune)} x'),
      ),
    beside('a repository twice', () => _release('planner/7', 1, until, repositories: const ['web', 'web'])),
    beside('repositories not sorted', () => _release('planner/7', 1, until, repositories: const ['web', 'api'])),
    for (final name in ['Web', '.', '..', '-a', 'a.', 'a..b', 'a/b', '', 'a' * 64])
      beside('the repository "$name"', () => _release('planner/7', 1, until, repositories: [name])),
    beside('no repository without the whole project', () => _release('planner/7', 1, until, repositories: const [])),
    ('0 tasks', () => _release('planner/7', 0, until), 'planner/7', 0, until),
    ('1001 tasks', () => _release('planner/7', 1001, until), 'planner/7', 1001, until),
    ('another purpose beside it', () => _release('planner/7', 1, until), 'planner/8', 1, until),
    ('another count beside it', () => _release('planner/7', 1, until), 'planner/7', 2, until),
    ('another end beside it', () => _release('planner/7', 1, until), 'planner/7', 1, later),
  ]) {
    test('a release with $why is wrong use, refused before the stock and the agent are asked', () async {
      stock.wanted = [_wanted('ahead-0000000a')];

      await expectLater(
        _ask(host, 'there', purpose, count, end, release: release()).toList(),
        throwsA(isA<BlockCertifyRefused>().having((each) => each.failure, 'failure', BlockCertifyFailure.wrongUse)),
      );
      expect(stock.asked, isEmpty);
      expect(signed, isEmpty);
      expect(stock.handed, isEmpty);
    });
  }

  // Harm: the person reads a refusal they cannot act on where a release is too large to sign.
  test('a release too large to sign says so in the words the person reads', () async {
    await expectLater(
      _ask(host, 'there', 'planner/7', 1, until, release: _sized(2049, until)).toList(),
      throwsA(
        isA<BlockCertifyRefused>().having(
          (each) => each.words,
          'words',
          'This release is too large to be signed in one go. Release less of it at once.',
        ),
      ),
    );
  });

  // Harm: a block offers a release longer than the account lets a certificate live, or one with no end known.
  test("the latest end of a release is the account's certificate days from now, and unknown without its settings", () {
    final from = DateTime.now().toUtc();
    final latest = host.latestReleaseEnd()!;
    final to = DateTime.now().toUtc();
    expect(latest.isUtc, isTrue);
    expect(latest.isBefore(from.add(const Duration(days: 7))), isFalse);
    expect(latest.isAfter(to.add(const Duration(days: 7))), isFalse);

    machineSettings.forget(machineLimits.local ?? '');
    expect(host.latestReleaseEnd(), isNull);
  });
}

/// Asks [host] to certify [count] keys of [purpose] in `acme` on [machine] until [until], releasing [release] or one
/// that matches the order.
Stream<BlockCertifyEvent> _ask(
  WindowBlockHost host,
  String machine,
  String purpose,
  int count,
  DateTime until, {
  BlockRelease? release,
}) => host.certify(machine, 'acme', purpose, count, until, release: release ?? _release(purpose, count, until));

/// A release of [purpose] for [tasks] tasks until [until]: the story `CCNG 7` in the repository `web` unless named.
BlockRelease _release(
  String purpose,
  int tasks,
  DateTime until, {
  String work = 'story “CCNG 7”',
  List<String> repositories = const ['web'],
  bool wholeProject = false,
}) => BlockRelease(
  work: work,
  purpose: purpose,
  repositories: repositories,
  wholeProject: wholeProject,
  tasks: tasks,
  until: until,
);

/// A release of `planner/7` with an empty work whose value has [length] characters, 2048 to 2100, by 338 repositories.
BlockRelease _sized(int length, DateTime until) {
  final names = [for (var i = 0; i < 338; i++) 'r${'$i'.padLeft(4, '0')}'];
  names[names.length - 1] += 'x' * (length - 2048);
  final release = _release('planner/7', 1, until, work: '', repositories: names);
  expect(release.value, hasLength(length));
  return release;
}
