import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_sources.dart';

import '../features/support/world.dart';
import '../support/fake_sources.dart';

void main() {
  late FakeSources forges;
  late StartSources sources;

  setUp(() {
    final machine = FakeBackend(const <Task>[]);
    forges = machine.sources
      ..reached = [
        for (final name in const ['me/api', 'me/web', 'you/api-docs', 'you/shop'])
          ReachedRepository(
            instance: 'forge.example.org',
            adapter: 'forgejo',
            fullName: name,
            https: 'https://forge.example.org/$name.git',
            defaultBranch: 'main',
          ),
      ];
    sources = StartSources(machine);
    addTearDown(sources.dispose);
  });

  List<String> shown() => [for (final each in sources.reached.rows) each.fullName];

  // Harm: the rows of an earlier search stand under what is typed now, and the wrong repository is chosen.
  test('what is typed while the machine answers is asked next, from the same reading, and alone is shown', () async {
    final first = forges.held['ForgeRepositories'] = Completer<void>();
    unawaited(sources.reached.read());
    await pumpEventQueue();
    for (final typed in const ['a', 'ap', 'api']) {
      sources.reached.searchFor(typed);
    }
    forges.held.clear();
    first.complete();
    await pumpEventQueue();
    expect(shown(), ['me/api', 'you/api-docs']);
    expect(forges.asked, ['ForgeRepositories', 'ForgeRepositories api'], reason: 'not once for each letter');
  });

  test('a search typed while the first reading fails is asked all the same', () async {
    final first = forges.held['ForgeRepositories'] = Completer<void>();
    forges.failing['ForgeRepositories'] = TimeoutException('nothing came');
    unawaited(sources.reached.read());
    await pumpEventQueue();
    sources.reached.searchFor('shop');
    forges.held.clear();
    scheduleMicrotask(forges.failing.clear);
    first.completeError(TimeoutException('nothing came'));
    await pumpEventQueue();
    expect(shown(), ['you/shop']);
    expect(sources.reached.problem, isNull);
  });

  // Harm: the list ends where a page failed, and what is missing is taken for not there.
  test('a page that fails keeps the rows, says how many there are, and is read again', () async {
    forges.rows = 2;
    await sources.reached.read();
    forges.failing['ForgeRepositoriesPage'] = const VarlinkException('org.fuin.porelo.Tasks1.Failed', {
      'message': 'no answer',
    });
    await sources.reached.readOn();
    expect(shown(), ['me/api', 'me/web']);
    expect(sources.reached.problem, contains('no answer'));
    expect(sources.reached.complete, isFalse);
    expect(howManyShown(sources.reached, one: 'one', many: 'many'), '2 of 4 many, the rest not read yet');
    forges.failing.clear();
    await sources.reached.readOn();
    expect(shown(), hasLength(4));
    expect(sources.reached.complete, isTrue);
  });

  // Harm: rows of the list before stand as what was looked for, and more of them are read under it.
  test('a search that fails leaves the rows as those of the search before, and is itself tried again', () async {
    forges.rows = 2;
    await sources.reached.read();
    forges.failing['ForgeRepositories'] = TimeoutException('nothing came');
    sources.reached.searchFor('shop');
    await pumpEventQueue();
    expect(howManyShown(sources.reached, one: 'one', many: 'many'), '2 of 4 many, the rest not read yet');
    expect(sources.reached.complete, isFalse);
    forges.failing.clear();
    await sources.reached.readOn();
    expect(shown(), ['you/shop']);
    expect(sources.reached.problem, isNull);
  });

  // Harm: a forge that did not answer is taken for one that has nothing.
  test('rows are never all while a forge refused its own', () async {
    forges.refusing = const [ForgeRefusal(instance: 'other.example.org', reason: 'unreachable', detail: '')];
    await sources.reached.read();
    expect(sources.reached.complete, isFalse);
    expect(howManyShown(sources.reached, one: 'one', many: 'many'), '4 many from the forges that answered');
  });

  // Harm: a refusal shows the machine's error name and its fields instead of why, for any repository it cannot read.
  for (final (what, error, says) in const [
    (
      'a file address',
      VarlinkException('org.fuin.porelo.Tasks1.UpstreamUnreadable', {
        'cause': 'UNREADABLE',
        'detail': 'the project gives this repository no https or ssh address its branches can be read from',
        'fix': '',
      }),
      'the project gives this repository no https or ssh address its branches can be read from',
    ),
    (
      'an https address whose forge does not answer',
      VarlinkException('org.fuin.porelo.Tasks1.UpstreamUnreadable', {
        'cause': 'UNREACHABLE',
        'detail': 'asked forge.example.org',
        'fix': '',
      }),
      'Nothing answered from the repository’s server within ten seconds. asked forge.example.org',
    ),
    (
      'a host never met',
      VarlinkException('org.fuin.porelo.Tasks1.UnknownHostKey', {
        'host': 'forge.example.org',
        'hostKeys': <Object?>[],
        'detail': 'this machine has never met forge.example.org',
      }),
      'this machine has never met forge.example.org',
    ),
    (
      'a refusal that gives no words',
      VarlinkException('org.varlink.service.InvalidParameter', {'parameter': 'address'}),
      'the machine did not say why',
    ),
  ]) {
    test('a list refused for $what says why, never the name of the error or of its fields', () async {
      forges.failing['ForgeRepositories'] = error;
      await sources.reached.read();
      expect(sources.reached.why, says);
      expect(sources.reached.problem, 'The list could not be read: $says');
    });
  }

  test('a page the machine no longer keeps has the list read anew', () async {
    forges.rows = 2;
    await sources.reached.read();
    forges.forgetReadings();
    await sources.reached.readOn();
    expect(shown(), ['me/api', 'me/web']);
    await sources.reached.readOn();
    expect(shown(), hasLength(4));
  });

  test('a search in a reading the machine no longer keeps asks the forges anew', () async {
    await sources.reached.read();
    forges.forgetReadings();
    sources.reached.searchFor('shop');
    await pumpEventQueue();
    expect(shown(), ['you/shop']);
    expect(sources.reached.problem, isNull);
  });

  test('rows of a page that arrive after another search are not added to it', () async {
    forges.rows = 1;
    await sources.reached.read();
    final page = forges.held['ForgeRepositoriesPage'] = Completer<void>();
    unawaited(sources.reached.readOn());
    await pumpEventQueue();
    sources.reached.searchFor('shop');
    page.complete();
    await pumpEventQueue();
    expect(shown(), ['you/shop']);
    expect(sources.reached.more, isFalse);
  });

  test('a machine that names no place for checkouts, or cannot say it, names none', () async {
    await sources.readThePlace();
    expect(sources.place.value, isNull);
  });

  test('each check is said in words, one this window does not know too, and a credential in its address never', () {
    String? said(String outcome, {String detail = '', bool? pushChecked}) => sourceCheckWords(
      SourceCheck(directory: 'api', outcome: SourceOutcome(outcome), detail: detail, pushChecked: pushChecked),
    );
    expect(said('READY', pushChecked: true), isNull);
    expect(said('READY'), contains('Nobody could check'));
    expect(said('A_LATER_WORD'), contains('A_LATER_WORD'));
    expect(said(''), contains('did not say'));
    for (final outcome in const ['UNREADABLE', 'A_LATER_WORD', 'PUSH_REFUSED']) {
      final words = said(outcome, detail: 'asked https://me:secret@forge.example.org/me/api.git');
      expect(words, contains('forge.example.org/me/api.git'));
      expect(words, isNot(contains('secret')));
    }
  });
}
