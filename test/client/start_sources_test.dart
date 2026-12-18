@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// Every input and method a start of several repositories needs, as the machine declares them.
const _declared = '''
method Start(task: ?string, sources: ?[]ChosenSource, checkout: ?NewCheckout) -> (exitCode: ?int)
method CanStart(task: ?string, sources: ?[]ChosenSource, checkout: ?NewCheckout) -> (ready: bool)
method ForgeRepositories(search: ?string, reading: ?string) -> (reading: string)
method RepositoryBranches(address: ?string) -> (reading: string)
''';

const _sources = <ChosenSource>[
  ChosenSource('https://forge.example.org/me/utils.git', branch: 'next', directory: 'tools'),
  ChosenSource('https://forge.example.org/me/shop.git'),
];
const _checkout = NewCheckout('tools-shop', folder: '/home/me/work');

Map<String, dynamic> _check(String directory, String outcome) => <String, dynamic>{
  'directory': directory,
  'outcome': outcome,
  'detail': 'said by the machine',
};

/// The calls and the models of a start of several repositories, over a real socket.
void main() {
  late MockDaemon daemon;
  final asked = <String, Map<String, dynamic>>{};

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    daemon.description = _declared;
    asked.clear();
  });
  tearDown(() => daemon.stop());

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  void answers(String method, Map<String, dynamic> reply) => daemon.method(method, (parameters) {
    asked[method] = parameters;
    return reply;
  });

  void startAnswers() => daemon.stream('Start', (parameters) async* {
    asked['Start'] = parameters;
    yield <String, dynamic>{
      'exitCode': 0,
      'checkoutMade': <String, dynamic>{
        'path': '/home/me/work/tools-shop',
        'project': 'default',
        'repository': 'tools-shop',
      },
    };
  });

  test('a start sends each repository with its branch and directory, and where the checkout is made', () async {
    startAnswers();
    final client = await connect();
    final last = await client.start(project: 'default', sources: _sources, checkout: _checkout).last;
    expect(asked['Start'], <String, dynamic>{
      'project': 'default',
      'sources': <Map<String, dynamic>>[
        <String, dynamic>{'address': 'https://forge.example.org/me/utils.git', 'branch': 'next', 'directory': 'tools'},
        <String, dynamic>{'address': 'https://forge.example.org/me/shop.git'},
      ],
      'checkout': <String, dynamic>{'folder': '/home/me/work', 'name': 'tools-shop'},
    });
    expect(last.checkoutMade?.path, '/home/me/work/tools-shop');
    expect(last.checkoutMade?.repository, 'tools-shop');
  });

  // Harm: a machine that does not know the input starts work without the repositories the person chose.
  for (final missing in const <String>['sources', 'checkout']) {
    test('a machine whose Start or CanStart has no $missing is never sent a start without it', () async {
      startAnswers();
      answers('CanStart', <String, dynamic>{'ready': true, 'outcome': 'READY'});
      daemon.description = _declared.replaceAll(RegExp(', $missing: [^,)]+'), '');
      final client = await connect();
      await expectLater(
        client.start(project: 'default', sources: _sources, checkout: _checkout).toList(),
        throwsA(isA<FeatureNotSupported>()),
      );
      await expectLater(
        client.canStart(project: 'default', sources: _sources, checkout: _checkout),
        throwsA(isA<FeatureNotSupported>()),
      );
      expect(asked, isEmpty);
      expect(await client.whyNoSources(const <String>[]), contains('needs a newer Porelo'));
    });
  }

  // Harm: an empty list is a start in no repository, which nobody chose.
  test('a start of several repositories without any, or without its checkout, is not sent', () async {
    startAnswers();
    final client = await connect();
    await expectLater(
      client.start(sources: const <ChosenSource>[], checkout: _checkout).toList(),
      throwsA(isA<ArgumentError>()),
    );
    await expectLater(client.start(sources: _sources).toList(), throwsA(isA<ArgumentError>()));
    expect(asked, isEmpty);
  });

  test('a way is offered only where the machine has its inputs and the methods that list its rows', () async {
    final client = await connect();
    expect(await client.whyNoSources(const <String>['ForgeRepositories', 'RepositoryBranches']), isNull);
    expect(await client.whyNoSources(const <String>['ForgeRepositories', 'Subtrees']), isNotNull);
  });

  // Harm: work starts on an answer that checked fewer repositories than were chosen, or others.
  test('an answer counts for the repositories asked about only with a passed check for each of them', () async {
    Future<bool> readyWith(List<Map<String, dynamic>> checks) async {
      answers('CanStart', <String, dynamic>{'ready': true, 'outcome': 'READY', 'sources': checks});
      final answer = await (await connect()).canStart(sources: _sources, checkout: _checkout);
      return answer.readyFor(_sources);
    }

    expect(await readyWith([_check('tools', 'READY'), _check('shop', 'READY')]), isTrue);
    expect(await readyWith([_check('tools', 'READY')]), isFalse);
    expect(await readyWith(const []), isFalse);
    expect(await readyWith([_check('shop', 'READY'), _check('tools', 'READY')]), isFalse);
    expect(await readyWith([_check('tools', 'READY'), _check('other', 'READY')]), isFalse);
    expect(await readyWith([_check('tools', 'READY'), _check('shop', 'PUSH_REFUSED')]), isFalse);
    expect(await readyWith([_check('tools', 'READY'), _check('shop', 'A_LATER_WORD')]), isFalse);
  });

  test('a check says whether the push was asked, and what is not said is not asked', () {
    SourceCheck read(Object? pushChecked) =>
        SourceCheck.from(<String, dynamic>{..._check('shop', 'READY'), 'pushChecked': pushChecked});
    expect(read(true).pushUnchecked, isFalse);
    expect(read(false).pushUnchecked, isTrue);
    expect(read(null).pushUnchecked, isTrue);
    expect(SourceCheck.from('no map').ready, isFalse);
  });

  test('the repositories the forges list come with the forge that refused and where the rest is', () async {
    answers('ForgeRepositories', <String, dynamic>{
      'repositories': [
        {
          'instance': 'https://forge.example.org',
          'adapter': 'forgejo',
          'fullName': 'me/shop',
          'https': 'https://forge.example.org/me/shop.git',
          'private': true,
        },
      ],
      'refused': [
        {'instance': 'https://other.example.org', 'reason': 'unreachable', 'detail': 'nothing answered'},
      ],
      'reading': 'r1',
      'paged': {'reading': 'p1', 'total': 41, 'next': 1},
    });
    final listing = await (await connect()).sources.forgeRepositories(search: 'shop');
    expect(asked['ForgeRepositories'], <String, dynamic>{'search': 'shop'});
    expect(listing.repositories.single.fullName, 'me/shop');
    expect(listing.repositories.single.push, isNull, reason: 'the forge did not say');
    expect(listing.refused.single.reason, 'unreachable');
    expect((listing.paged?.reading, listing.paged?.total, listing.paged?.next), ('p1', 41, 1));
  });

  // Harm: a list cut short, or one that lacks a part, reads as all there is.
  test('an answer whose rows cannot be read whole is a failure, never a shorter list', () async {
    final client = await connect();
    for (final broken in <Map<String, dynamic>>[
      {'reading': 'r1', 'refused': <Object>[]},
      {'repositories': <Object>[], 'reading': 'r1'},
      {
        'repositories': [
          {'fullName': 'me/shop'},
        ],
        'refused': <Object>[],
        'reading': 'r1',
      },
      {
        'repositories': <Object>[],
        'refused': <Object>[],
        'reading': 'r1',
        'paged': {'total': 41},
      },
    ]) {
      answers('ForgeRepositories', broken);
      await expectLater(client.sources.forgeRepositories(), throwsA(isA<FormatException>()), reason: '$broken');
    }
  });

  // Harm: the window asks the same page for ever.
  test('a page that does not move on is a failure', () async {
    final client = await connect();
    answers('RepositoryBranchesPage', <String, dynamic>{
      'branches': [
        {'name': 'main', 'commit': 'c1'},
      ],
      'next': 40,
    });
    final page = await client.sources.repositoryBranchesPage('p1', 20);
    expect((page.rows.single.name, page.next), ('main', 40));
    await expectLater(client.sources.repositoryBranchesPage('p1', 40), throwsA(isA<FormatException>()));
  });

  test('branches are read by an address or by a project and its repository, never by both', () async {
    final client = await connect();
    answers('RepositoryBranches', <String, dynamic>{'branches': <Object>[], 'reading': 'r1'});
    final empty = await client.sources.repositoryBranches(const BranchesOf.address('https://forge.example.org/a.git'));
    expect(asked['RepositoryBranches'], <String, dynamic>{'address': 'https://forge.example.org/a.git'});
    expect(empty.branches, isEmpty);
    expect(empty.defaultBranch, isNull);
    await client.sources.repositoryBranches(const BranchesOf.repository('shop', 'api'), search: 'fix', reading: 'r1');
    expect(asked['RepositoryBranches'], <String, dynamic>{
      'project': 'shop',
      'repository': 'api',
      'search': 'fix',
      'reading': 'r1',
    });
  });

  test('a reading no longer kept, a wrong address and a checkout with open work are refusals of their own', () async {
    final client = await connect();
    const at = CheckoutAt.path('/home/me/shop');
    daemon.fails('ForgeRepositories', 'org.fuin.porelo.Tasks1.ForgeReadingGone', {'reading': 'r1'});
    await expectLater(client.sources.forgeRepositories(reading: 'r1'), throwsA(isA<ForgeReadingGone>()));
    daemon.method('KeepSubtreeSource', (parameters) {
      asked['KeepSubtreeSource'] = parameters;
      throw const MockRefusal('org.fuin.porelo.Tasks1.NotThatSource', {'address': 'a', 'detail': 'does not hold it'});
    });
    await expectLater(
      client.sources.keepSubtreeSource(at, directory: 'vendor/lib', address: 'a'),
      throwsA(isA<NotThatSource>().having((refusal) => refusal.detail, 'detail', 'does not hold it')),
    );
    expect(asked['KeepSubtreeSource'], <String, dynamic>{
      'checkout': '/home/me/shop',
      'directory': 'vendor/lib',
      'address': 'a',
    });
    daemon.fails('PullSubtrees', 'org.fuin.porelo.Tasks1.CheckoutNotClean', {
      'files': ['a.txt'],
    });
    await expectLater(
      client.sources.pullSubtrees(at, const <String>['vendor/lib']).toList(),
      throwsA(isA<CheckoutNotClean>().having((refusal) => refusal.files, 'files', ['a.txt'])),
    );
  });

  test('bringing a directory up to its source says each state, and one without a word is no end', () async {
    daemon.stream('PullSubtrees', (parameters) async* {
      asked['PullSubtrees'] = parameters;
      yield <String, dynamic>{'directory': 'lib', 'state': 'pulling'};
      yield <String, dynamic>{'directory': 'lib', 'state': 'pulled', 'commit': 'c2'};
      yield <String, dynamic>{};
    });
    final said = await (await connect()).sources.pullSubtrees(
      const CheckoutAt.repository('default', 'shop'),
      const <String>['lib'],
    ).toList();
    expect(asked['PullSubtrees'], <String, dynamic>{
      'project': 'default',
      'repository': 'shop',
      'directories': ['lib'],
    });
    expect(said.map((each) => each.current), [isFalse, isTrue, isFalse]);
  });

  // Harm: a submodule that refuses the start is not shown, as the list was read without it.
  test('the subtrees of a checkout come with its submodules, or not at all', () async {
    final client = await connect();
    const at = CheckoutAt.path('/home/me/shop');
    answers('Subtrees', <String, dynamic>{
      'subtrees': [
        {'directory': 'vendor/lib', 'split': 'c1', 'squashed': true},
      ],
      'submodules': ['docs/theme'],
      'origin': 'https://forge.example.org/me/shop.git',
      'branch': 'main',
    });
    final listing = await client.sources.subtrees(at);
    expect(listing.subtrees.single.directory, 'vendor/lib');
    expect((listing.submodules.single, listing.branch), ('docs/theme', 'main'));
    answers('Subtrees', <String, dynamic>{'subtrees': <Object>[]});
    await expectLater(client.sources.subtrees(at), throwsA(isA<FormatException>()));
  });

  test('the step that adds a repository names its directory', () {
    final step = StartStep.from(const <String, dynamic>{'step': 'CHECKOUT', 'state': 'STARTED', 'directory': 'shop'});
    expect(step.directory, 'shop');
    expect(StartStep.from(step.toStored().cast<String, dynamic>()).directory, 'shop');
  });

  // Harm: the window names a folder the machine never said it makes checkouts in.
  test('the place for checkouts is the machine\'s, or not known', () {
    AccountSettings read(Object? checkouts) => AccountSettings.from(<String, dynamic>{
      'certificateDays': 7,
      'cardDays': 30,
      'renewNoticeDays': 7,
      'askedAboutDays': 7,
      'keptDays': 30,
      'checkouts': ?checkouts,
    });
    expect(read('/home/me/porelo-checkouts').checkouts, '/home/me/porelo-checkouts');
    expect(read(null).checkouts, isNull);
    expect(read('').checkouts, isNull);
  });
}
