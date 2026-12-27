import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/checkout_subtrees.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart';
import '../support/fake_sources.dart';
import '../support/said.dart' as answers;

Subtree _subtree(
  String directory, {
  String? address = 'https://example.org/lib.git',
  String? from = 'kept',
  String? branch = 'main',
  bool? moved = false,
  bool squashed = true,
}) => Subtree(
  directory: directory,
  address: address,
  addressFrom: from,
  branch: branch,
  split: 'c1',
  squashed: squashed,
  moved: moved,
);

Project _project({bool known = false}) => Project.from(
  answers.said(contract.Project.fromJson, <String, dynamic>{
    'name': 'checkout',
    'file': '/home/me/checkout/project.yml',
    'repositories': <Map<String, dynamic>>[
      <String, dynamic>{
        'name': 'shop',
        'own': true,
        if (known)
          'subtrees': <Map<String, dynamic>>[
            <String, dynamic>{'directory': 'lib', 'split': 'c1', 'squashed': true},
          ],
      },
      <String, dynamic>{'name': 'web', 'own': false},
    ],
  }),
);

void main() {
  late FakeBackend machine;
  late FakeSources sources;
  late StartWork starting;
  late CheckoutSubtrees subtrees;

  Future<void> open({bool known = false, String repository = 'shop'}) async {
    final project = _project(known: known);
    machine.theProjectsItHas = <Project>[project];
    await starting.open(machine, project, repository: repository);
    subtrees = CheckoutSubtrees(starting);
    await pumpEventQueue();
  }

  setUp(() {
    machine = FakeBackend(const <Task>[]);
    sources = machine.sources;
    starting = StartWork();
    addTearDown(starting.dispose);
  });

  List<String> shown() => <String>[for (final each in subtrees.rows) each.directory];
  Subtree subtree(String directory) => subtrees.rows.singleWhere((each) => each.directory == directory).subtree!;

  group('an address', () {
    for (final address in const [
      'https://example.org/lib.git',
      'https://example.org:8443/me/lib',
      'git@example.org:me/lib.git',
      'example.org:me/lib.git',
      'ssh://git@example.org/me/lib.git',
      'ssh://git@example.org:2222/me/lib.git',
      '/srv/git/lib.git',
      'file:///srv/git/lib.git',
      'git@[::1]:me/lib.git',
    ]) {
      test('$address is taken', () => expect(whyNotAnAddress(address), isNull));
    }

    // Harm: a password is sent on, written into the machine's record and shown with it.
    for (final address in const [
      'https://me:secret@example.org/lib.git',
      'https://secret@example.org/lib.git',
      'HTTPS://me:secret@example.org/lib.git',
      'https://me:se/cret@example.org/lib.git',
      'https://me:12/secret@example.org/lib.git',
      'https://me:se#cret@example.org/lib.git',
      'ssh://git:secret@example.org/lib.git',
      'ssh://git:se/cret@example.org/lib.git',
      'me:secret@example.org:lib.git',
      'https:/me:secret@example.org/lib.git',
      'me:secret@example.org/lib.git',
      'https://example.org/lib.git?token=secret',
      'https://example.org/lib.git#secret',
      'https://me:sec ret@example.org/lib.git',
    ]) {
      test('$address is refused without repeating it', () {
        final why = whyNotAnAddress(address);
        expect(why, isNotNull);
        expect(why, isNot(contains('secret')));
      });
    }

    for (final address in const [
      '',
      'lib',
      'ext::sh -c x',
      'ext::x',
      'https://',
      // Read as an option by the program that gets it.
      '-oProxyCommand=x:lib.git',
      '-oProxyCommand=x@example.org:lib.git',
      'ssh://-oProxyCommand=x/lib.git',
    ]) {
      test('"$address" is none', () => expect(whyNotAnAddress(address), isNotNull));
    }

    test('suggested is shown and kept the same: without a credential, with the user ssh needs', () {
      String? of(String address) => suggestedAddress(_subtree('lib', address: address, from: 'remote'));
      expect(of('git@example.org:me/lib.git'), 'git@example.org:me/lib.git');
      expect(of('https://me:secret@example.org/lib.git'), 'https://example.org/lib.git');
      expect(of('ssh://git:secret@example.org/lib.git'), isNull, reason: 'without its user it is another address');
      expect(suggestedAddress(_subtree('lib')), isNull, reason: 'kept already');
    });
  });

  // Harm: work starts before what holds it was ever seen.
  test('the start waits for the first reading, whether or not the machine named subtrees before', () async {
    sources.hold('shop', _subtree('lib', from: 'remote'));
    final reading = sources.held['Subtrees'] = Completer<void>();
    await open();
    expect(starting.repositoryProblem, contains('Wait for the machine to read the subtrees'));
    reading.complete();
    await pumpEventQueue();
    expect(starting.repositoryProblem, contains('its row says why'));
    subtrees.dispose();
  });

  group('a start whose work all goes back into its checkout', () {
    setUp(() => machine.theTargets['shop'] = const WorkTarget(kind: WorkTarget.checkout, address: '/home/me/shop'));

    // Harm: the start is held for an address and a branch nothing is ever sent to.
    test('shows its subtrees and is held by none of them', () async {
      sources
        ..hold('shop', _subtree('lib', from: 'remote'))
        ..hold('shop', _subtree('old', address: null, from: null, squashed: false));
      await open();
      expect(shown(), <String>['lib', 'old']);
      expect(subtrees.rows.where((each) => each.holds), isEmpty);
      expect(subtrees.unchecked, isFalse);
      expect(starting.repositoryProblem, isNull);
      subtrees.dispose();
    });

    // Harm: work starts on a checkout a pull is writing into.
    test('still waits for a pull into the checkout', () async {
      sources.hold('shop', _subtree('lib', moved: true));
      await open();
      final pull = StreamController<SubtreePull>();
      sources.nextPull = pull.stream;
      subtrees.bringCurrent(subtree('lib'));
      await pumpEventQueue();
      expect(starting.repositoryProblem, contains('Wait until lib'));
      unawaited(pull.close());
      subtrees.dispose();
    });
  });

  // Harm: closing the form breaks a pull off without a question.
  test('a form whose checkout a pull was started in is not left without asking', () async {
    sources.hold('shop', _subtree('lib', moved: true));
    await open();
    expect(starting.givenByThePerson, isFalse);
    subtrees.bringCurrent(subtree('lib'));
    expect(starting.givenByThePerson, isTrue);
    await pumpEventQueue();
    subtrees.dispose();
  });

  test('nothing is pulled into a directory added without squash', () async {
    sources.hold('shop', _subtree('lib', moved: true, squashed: false));
    await open();
    expect(subtrees.mayBringCurrent(subtree('lib')), isFalse);
    subtrees.bringCurrent(subtree('lib'));
    await pumpEventQueue();
    expect(sources.asked.where((each) => each.startsWith('PullSubtrees')), isEmpty);
    subtrees.dispose();
  });

  test('a keep whose answer never came says so, and what the machine keeps is read again', () async {
    sources.hold('shop', _subtree('lib', from: 'remote'));
    await open();
    sources.failing['KeepSubtreeSource'] = const DaemonRefusal('Broken', <String, dynamic>{});
    final before = sources.asked.where((each) => each.startsWith('Subtrees')).length;
    await subtrees.keep(subtree('lib'));
    await pumpEventQueue();
    expect(subtrees.saidOf('lib')!.words, contains('did not say that it did it'));
    expect(sources.asked.where((each) => each.startsWith('Subtrees')).length, before + 1);
    expect(subtrees.busy, isFalse);
    subtrees.dispose();
  });

  // Harm: the subtrees of one repository are shown, and kept, for another.
  test('an answer about the repository chosen before is dropped', () async {
    sources.checkouts['shop'] = const SubtreeListing(subtrees: [], submodules: [], origin: '', branch: '');
    sources
      ..hold('shop', _subtree('of-shop'))
      ..hold('web', _subtree('of-web'));
    final early = sources.held['Subtrees'] = Completer<void>();
    await open();
    sources.held.clear();
    starting.chooseRepository('web');
    await pumpEventQueue();
    expect(shown(), ['of-web']);
    early.complete();
    await pumpEventQueue();
    expect(shown(), ['of-web']);
    subtrees.dispose();
  });

  test('a form closed or put together anew shows no subtree, and nothing is said after dispose', () async {
    sources.hold('shop', _subtree('lib', from: 'remote'));
    await open();
    expect(starting.repositoryProblem, contains('its row says why'));
    await starting.chooseWay(StartWay.myForges);
    expect(shown(), isEmpty);
    expect(starting.repositoryProblem, 'Choose at least one repository.');
    final late = sources.held['Subtrees'] = Completer<void>();
    await starting.chooseWay(StartWay.oneRepository);
    starting.chooseRepository('shop');
    await pumpEventQueue();
    var told = 0;
    subtrees
      ..addListener(() => told++)
      ..dispose();
    late.complete();
    await pumpEventQueue();
    expect(told, 0);
    expect(starting.subtreesProblem, isNull);
  });

  // Harm: work goes to an address the machine was told to forget, on what it said before.
  test('after a kept address the subtrees and then the start are asked anew, on no earlier answer', () async {
    sources.hold('shop', _subtree('lib', from: 'project'));
    await open();
    final early = machine.heldReadiness = Completer<void>();
    unawaited(starting.askAgain());
    await pumpEventQueue();
    final late = machine.heldReadiness = Completer<void>();
    final listed = sources.held['Subtrees'] = Completer<void>();
    final asked = machine.canStartAsked;
    unawaited(subtrees.keep(subtree('lib')));
    await pumpEventQueue();
    expect(sources.asked.last, 'Subtrees shop');
    expect(starting.readiness, isNull);
    early.complete();
    await pumpEventQueue();
    expect(starting.readiness, isNull, reason: 'the early answer is about the address before');
    expect(machine.canStartAsked, asked + 1, reason: 'only the early question came through');
    expect(starting.repositoryProblem, startsWith('Wait'));
    listed.complete();
    await pumpEventQueue();
    expect(starting.ready, isFalse);
    late.complete();
    await pumpEventQueue();
    expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    subtrees.dispose();
  });

  test('an address typed over the suggestion is kept without the branch of the other', () async {
    sources.hold('shop', _subtree('lib', from: 'remote', branch: 'next'));
    await open();
    subtrees.typeAddress('lib', 'https://example.org/fork.git');
    await subtrees.keep(subtree('lib'));
    expect(sources.asked, contains('KeepSubtreeSource shop lib https://example.org/fork.git'));
    expect(starting.givenByThePerson, isTrue);
    subtrees.dispose();
  });

  test('a way to have found the address this window does not know only suggests it', () async {
    sources.hold('shop', _subtree('lib', from: 'guessed'));
    machine.sourceOutcomes['lib'] = SourceOutcome.ready;
    await open();
    expect(subtrees.rows.single.holds, isTrue);
    expect(starting.ready, isFalse);
    subtrees.dispose();
  });

  // Harm: work starts on an old copy that the window calls current.
  for (final (how, said, words) in <(String, List<SubtreePull>, String)>[
    ('says nothing', const [], 'is not known'),
    ('stops while it pulls', const [SubtreePull(directory: 'lib', state: 'pulling')], 'is not known'),
    ('ends without a state', const [SubtreePull(directory: 'lib', state: '')], 'is not known'),
    ('ends in an unknown state', const [SubtreePull(directory: 'lib', state: 'parked')], 'is not known'),
    ('ends for another directory', const [SubtreePull(directory: 'else', state: 'pulled')], 'is not known'),
    ('ends for no directory', const [SubtreePull(directory: '', state: 'pulled')], 'is not known'),
    (
      'fails',
      const [SubtreePull(directory: 'lib', state: 'failed', detail: 'from https://me:secret@example.org/lib.git')],
      'was not brought up to its source’s branch. from https://example.org/lib.git',
    ),
  ]) {
    test('a pull that $how is never said as current', () async {
      sources.hold('shop', _subtree('lib', moved: true));
      await open();
      sources.nextPull = Stream<SubtreePull>.fromIterable(said);
      subtrees.bringCurrent(subtree('lib'));
      await pumpEventQueue();
      expect(subtrees.saidOf('lib')!.words, contains(words));
      expect(subtrees.saidOf('lib')!.wrong, isTrue);
      expect(sources.asked.last, 'Subtrees shop', reason: 'read again, whatever came of it');
      subtrees.dispose();
    });
  }

  test('a pull that breaks off says so, though it had said pulled', () async {
    sources.hold('shop', _subtree('lib', moved: true));
    await open();
    final pull = StreamController<SubtreePull>();
    sources.nextPull = pull.stream;
    subtrees.bringCurrent(subtree('lib'));
    pull
      ..add(const SubtreePull(directory: 'lib', state: 'pulled'))
      ..addError(const Disconnected('gone'));
    await pumpEventQueue();
    expect(subtrees.saidOf('lib')!.words, contains('broke off, so whether it is up to date is not known'));
    unawaited(pull.close());
    subtrees.dispose();
  });

  // Harm: two pulls write into one checkout at a time.
  test('one pull runs at a time, though another repository was chosen meanwhile, and ends with the form', () async {
    sources
      ..hold('shop', _subtree('lib', moved: true))
      ..hold('shop', _subtree('tools', moved: true));
    await open();
    var let = false;
    final pull = StreamController<SubtreePull>(onCancel: () => let = true);
    sources.nextPull = pull.stream;
    List<String> pulls() => sources.asked.where((each) => each.startsWith('PullSubtrees')).toList();
    subtrees.bringCurrent(subtree('lib'));
    await pumpEventQueue();
    subtrees.bringCurrent(subtree('tools'));
    starting.chooseRepository('web');
    await pumpEventQueue();
    expect(starting.repositoryProblem, isNull, reason: 'the pull is none of this repository');
    starting.chooseRepository('shop');
    await pumpEventQueue();
    subtrees.bringCurrent(subtree('tools'));
    await pumpEventQueue();
    expect(pulls(), ['PullSubtrees shop lib']);
    expect(starting.repositoryProblem, contains('Wait until lib'));
    subtrees.dispose();
    await pumpEventQueue();
    expect(let, isTrue);
  });

  test('a moved source whose address is only suggested is not pulled from', () async {
    sources.hold('shop', _subtree('lib', from: 'remote', moved: true));
    await open();
    subtrees.bringCurrent(subtree('lib'));
    await pumpEventQueue();
    expect(sources.asked.where((each) => each.startsWith('PullSubtrees')), isEmpty);
    subtrees.dispose();
  });

  group('subtrees that were not read', () {
    test('are nothing to say where the repository has no checkout here', () async {
      await open();
      expect(sources.asked, ['Subtrees shop']);
      expect(subtrees.problem, isNull);
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
      subtrees.dispose();
    });

    for (final known in const [true, false]) {
      test('${known ? 'hold' : 'are said but do not hold'} a start whose checkout is '
          '${known ? '' : 'not '}known to have some', () async {
        sources.failing['Subtrees'] = TimeoutException('nothing came');
        await open(known: known);
        expect(subtrees.problem, contains('could not be read'));
        expect(starting.repositoryProblem, known ? contains('Try again') : isNull);
        expect(starting.ready, !known);
        sources.failing.clear();
        sources.hold('shop', _subtree('lib'));
        await subtrees.askAgain();
        expect(subtrees.problem, isNull);
        expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
        subtrees.dispose();
      });
    }

    test('hold nothing on a machine that does not serve them', () async {
      sources.failing['Subtrees'] = const FeatureNotSupported('Subtrees');
      await open(known: true);
      expect(subtrees.problem, isNull);
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
      subtrees.dispose();
    });
  });

  // Harm: a yes that left out one repository starts it unchecked.
  test('a yes without a check for each subtree holds the start', () async {
    sources.hold('shop', _subtree('lib'));
    machine.subtreesNotChecked.add('lib');
    await open();
    expect(starting.readiness?.ready, isTrue);
    expect(starting.repositoryProblem, contains('did not check every subtree'));
    subtrees.dispose();
  });

  test('a check of a directory the checkout named nothing for has a row of its own', () async {
    sources.hold('shop', _subtree('lib'));
    machine.sourceOutcomes['elsewhere'] = SourceOutcome.notOnBase;
    await open();
    expect(shown(), ['lib', 'elsewhere']);
    expect(subtrees.rows.last.holds, isTrue);
    expect(starting.ready, isFalse);
    subtrees.dispose();
  });
}
