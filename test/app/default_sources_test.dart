import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/default_sources.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

/// The entry a start in the checkout `/home/me/x` makes.
const _ofTheCheckout = DefaultRepository(name: 'x', upstream: '/home/me/x', checkout: '/home/me/x', source: 'CHECKOUT');

DefaultRepository _held(String name, {String? upstream}) =>
    DefaultRepository(name: name, upstream: upstream ?? 'git@example.org:acme/$name.git', checkout: '');

/// A machine that holds back its answer to putting a repository into Default until [held].
class _Slow extends FakeBackend {
  _Slow() : super(const <Task>[]);
  Completer<void>? answered;
  Completer<void>? asked;
  Completer<void>? repositoriesAnswer;

  @override
  Future<List<DefaultRepository>> defaultRepositories() async {
    await repositoriesAnswer?.future;
    return super.defaultRepositories();
  }

  @override
  Future<FirstStart> firstStart(String checkout) async {
    await asked?.future;
    return super.firstStart(checkout);
  }

  @override
  Future<DefaultRepository> addToDefault({String? upstream, String? checkout, String? name}) async {
    final added = await super.addToDefault(upstream: upstream, checkout: checkout, name: name);
    await answered?.future;
    return added;
  }
}

typedef _Open = ({
  _Slow machine,
  StartWork starting,
  DefaultSources sources,
  List<String> said,
  List<FirstStart> asked,
});

Future<_Open> _open({
  List<DefaultRepository> holds = const <DefaultRepository>[],
  String? origin,
  Set<String>? only,
  String? repository,
  void Function(_Slow machine)? prepare,
  bool read = true,
}) async {
  final its = Project.from(answers.said(contract.Project.fromJson, const <String, dynamic>{'name': defaultProject}));
  final machine = _Slow()
    ..inDefault = holds
    ..theProjectsItHas = <Project>[its];
  if (only != null) machine.offersOnly(only);
  prepare?.call(machine);
  final starting = StartWork();
  await starting.open(machine, its, repository: repository, namesFirst: true);
  final said = <String>[];
  final asked = <FirstStart>[];
  final sources = DefaultSources(
    starting,
    DefaultStart(
      machineName: 'saturn',
      readAgain: () async => Project.from(
        answers.said(contract.Project.fromJson, <String, dynamic>{
          'name': defaultProject,
          'repositories': <Map<String, dynamic>>[
            for (final each in machine.inDefault) <String, dynamic>{'name': each.name},
          ],
        }),
      ),
      say: said.add,
    ),
    ask: (first) async {
      asked.add(first);
      return null;
    },
    chooseACheckout: () async =>
        CheckoutReading(path: '/home/me/x', branch: null, origin: origin ?? '', central: origin ?? ''),
  );
  addTearDown(sources.dispose);
  addTearDown(starting.dispose);
  if (read) await sources.read();
  return (machine: machine, starting: starting, sources: sources, said: said, asked: asked);
}

DefaultSources _again(_Open o) {
  final sources = DefaultSources(
    o.starting,
    DefaultStart(machineName: 'saturn', readAgain: () async => o.starting.project, say: o.said.add),
    ask: (_) async => null,
    chooseACheckout: () async => null,
  );
  addTearDown(sources.dispose);
  return sources;
}

List<String> _names(_Open o) => <String>[for (final each in o.machine.inDefault) each.name];

void main() {
  const address = 'git@example.org:acme/tools.git';

  const utils = DefaultRepository(
    name: 'utils4j',
    upstream: '/home/me/utils4j',
    checkout: '/home/me/utils4j',
    source: 'CHECKOUT',
  );

  // Harm: starting from a row loses the chosen checkout and cannot proceed to the task.
  test('the utils4j checkout row opens worked on before with its machine reading', () async {
    final o = await _open(
      holds: [utils],
      repository: 'utils4j',
      prepare: (machine) {
        machine.sources.putACheckout(utils.upstream, branch: 'main', origin: address);
      },
    );
    expect(o.sources.place, DefaultPlace.before);
    expect(o.sources.held, 'utils4j');
    expect(o.starting.givenByThePerson, isFalse, reason: 'leaving it untouched asks about nothing');
    expect(o.sources.startsFrom, utils.upstream);
    expect(o.sources.central, address);
    expect(o.sources.whyNot, isNull);
    expect(await o.sources.settle(), isTrue);
    expect(o.starting.repository, 'utils4j');
    await o.sources.leave();
    expect(o.machine.leftDefault, isEmpty);
    expect(_names(o), ['utils4j']);
  });

  // Harm: starting from an address row requires choosing the same repository again.
  test('an address row is chosen and can be replaced on any tab', () async {
    final o = await _open(holds: [_held('utils4j'), _held('other')], repository: 'utils4j');
    expect(o.sources.place, DefaultPlace.before);
    expect(o.sources.held, 'utils4j');
    expect(o.sources.startsFrom, isNull);
    expect(await o.sources.settle(), isTrue);
    o.sources.chooseHeld('other');
    expect(o.sources.held, 'other');
    o.sources.choosePlace(DefaultPlace.address);
    o.sources.typeAddress(address);
    expect(await o.sources.settle(), isTrue);
    o.sources.choosePlace(DefaultPlace.checkout);
    await o.sources.pickACheckout();
    expect(o.sources.folder, '/home/me/x');
    await o.sources.leave();
    expect(_names(o), contains('utils4j'));
  });

  // Harm: a deleted checkout remains selected and its reason is hidden with the cleared choice.
  test('a checkout that is gone chooses nothing and visibly says why', () async {
    final o = await _open(holds: [utils], repository: 'utils4j');
    expect(o.sources.place, DefaultPlace.before);
    expect(o.sources.held, isNull);
    expect(o.sources.problem, contains('finds no checkout in /home/me/utils4j any more.'));
    expect(o.sources.speaksOfThis, isTrue);
    expect(o.sources.whyNot, isNotNull);
  });

  // Harm: a removed entry is silently replaced or still offered for work.
  test('an entry that is gone chooses nothing and visibly says why', () async {
    final o = await _open(repository: 'utils4j');
    expect(o.sources.place, DefaultPlace.before);
    expect(o.sources.held, isNull);
    expect(o.sources.problem, contains('utils4j is not in Default any more'));
    expect(o.sources.speaksOfThis, isTrue);
  });

  // Harm: silence from the machine is mistaken for a checkout that is gone.
  test('an unanswered checkout stays chosen as after a choice by hand', () async {
    final o = await _open(
      holds: [utils],
      repository: 'utils4j',
      prepare: (machine) {
        machine.sources.failing['Checkout'] = const Disconnected('gone');
      },
    );
    expect(o.sources.held, 'utils4j');
    expect(o.sources.centralNotRead, contains('gone'));
    expect(o.sources.busy, isFalse);
  });

  // Harm: a failed first read permanently loses the row the form opened from.
  test('try again also chooses the row after Default could not be read', () async {
    final o = await _open(
      holds: [_held('utils4j')],
      repository: 'utils4j',
      prepare: (machine) {
        machine.defaultReadFails = const Disconnected('gone');
      },
    );
    expect(o.sources.notRead, isNotNull);
    expect(o.sources.place, DefaultPlace.before);
    expect(o.sources.held, isNull);
    o.machine.defaultReadFails = null;
    await o.sources.read();
    expect(o.sources.held, 'utils4j');
  });

  // Harm: a late answer overwrites the person's replacement choice.
  test('a person choosing before the list arrives keeps that choice', () async {
    final o = await _open(holds: [_held('utils4j')], repository: 'utils4j', read: false);
    final answer = o.machine.repositoriesAnswer = Completer<void>();
    final reading = o.sources.read();
    await pumpEventQueue();
    o.sources.choosePlace(DefaultPlace.address);
    o.sources.typeAddress(address);
    answer.complete();
    await reading;
    expect(o.sources.place, DefaultPlace.address);
    expect(o.sources.held, isNull);
    expect(o.sources.address, address);
  });

  // Harm: a late checkout answer changes a form already left, or permits competing choices while busy.
  test('reading the row checkout holds busy and leaves no answer after leaving', () async {
    final answer = Completer<void>();
    final o = await _open(
      holds: [utils],
      repository: 'utils4j',
      read: false,
      prepare: (machine) {
        machine.sources.putACheckout(utils.upstream, branch: 'main', origin: address);
        machine.sources.held['Checkout'] = answer;
      },
    );
    final reading = o.sources.read();
    await pumpEventQueue();
    expect(o.sources.busy, isTrue);
    o.sources.chooseHeld('other');
    expect(o.sources.held, 'utils4j');
    await o.sources.leave();
    answer.complete();
    await reading;
    expect(o.sources.central, isNull);
    expect(o.machine.leftDefault, isEmpty);
  });

  // Harm: a late Default reading chooses a repository after the form was left.
  test('leaving before Default answers keeps the row unchosen', () async {
    final o = await _open(holds: [_held('utils4j')], repository: 'utils4j', read: false);
    final answer = o.machine.repositoriesAnswer = Completer<void>();
    final reading = o.sources.read();
    await pumpEventQueue();
    await o.sources.leave();
    answer.complete();
    await reading;
    expect(o.sources.repositories, isNull);
    expect(o.sources.held, isNull);
    expect(o.machine.leftDefault, isEmpty);
  });

  // Harm: rebuilding before the first answer loses the row the form was opened from.
  test('sources made again can take the row once before anyone chooses', () async {
    final o = await _open(holds: [_held('utils4j')], repository: 'utils4j', read: false);
    final again = _again(o);
    await again.read();
    expect(again.place, DefaultPlace.before);
    expect(again.held, 'utils4j');
    await o.sources.read();
    expect(o.sources.held, isNull);
  });

  // Harm: rebuilding the sources repeats the opening choice over a later one.
  test('the opening repository is chosen only once across sources made again', () async {
    final o = await _open(holds: [_held('utils4j'), _held('other')], repository: 'utils4j');
    o.sources.chooseHeld('other');
    final again = _again(o);
    await again.read();
    expect(again.held, isNull);
    expect(again.place, DefaultPlace.checkout);
  });

  // Harm: rebuilding after a person chooses applies the row over that choice.
  test('sources made again before the first read do not restore an abandoned row choice', () async {
    final o = await _open(holds: [_held('utils4j')], repository: 'utils4j', read: false);
    o.sources.choosePlace(DefaultPlace.address);
    final again = _again(o);
    await again.read();
    expect(again.held, isNull);
  });

  // Harm: a repository row on one machine becomes a choice on another machine.
  test('moving to another machine drops the opening repository', () async {
    final o = await _open(holds: [_held('utils4j')], repository: 'utils4j', read: false);
    final other = _Slow()..inDefault = [_held('utils4j')];
    o.starting.leaveTheMachine();
    await o.starting.openOrGoOn(other, o.machine.theProjectsItHas.single);
    final again = _again(o);
    await again.read();
    expect(again.held, isNull);
    expect(again.place, DefaultPlace.checkout);
    await o.sources.read();
    expect(o.sources.held, isNull);
  });

  // Harm: returning to Default restores the row after another project was chosen.
  test('moving away from Default and back drops the opening repository', () async {
    final o = await _open(holds: [_held('utils4j')], repository: 'utils4j', read: false);
    final project = o.starting.project!;
    o.starting.moveTo(const Project.named('other'));
    o.starting.moveTo(project);
    final again = _again(o);
    await again.read();
    expect(again.held, isNull);
  });

  // Harm: starting Default as a whole silently chooses one repository.
  test('nothing named keeps the checkout tab and chooses nothing', () async {
    final o = await _open(holds: [utils]);
    expect(o.sources.place, DefaultPlace.checkout);
    expect(o.sources.held, isNull);
    expect(o.sources.folder, isNull);
  });

  // Harm: a person who only looks around leaves a repository in Default nobody asked for.
  test('naming an address puts nothing into Default until the person goes on', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    expect(o.machine.addedToDefault, isEmpty);
    expect(await o.sources.settle(), isTrue);
    expect(o.starting.repository, 'tools');
    expect(_names(o), <String>['tools']);
  });

  // Harm: the form opens on a choice of a folder the machine cannot list, and the person reads a failure.
  test('a checkout on the machine is the first choice only where its folders can be read', () async {
    expect((await _open()).sources.place, DefaultPlace.checkout);
    expect((await _open(only: {'Gate', 'Projects'})).sources.place, DefaultPlace.before);
  });

  test('leaving takes out again what the form put in', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    await o.sources.settle();
    await o.sources.leave();
    expect(_names(o), isEmpty);
  });

  // Harm: leaving throws out a repository the person works on since long ago.
  test('leaving keeps a repository Default held before, chosen or named by its address', () async {
    final o = await _open(holds: <DefaultRepository>[_held('tools')]);
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    expect(await o.sources.settle(), isTrue);
    await o.sources.leave();
    expect(_names(o), <String>['tools']);
    expect(o.machine.leftDefault, isEmpty);
  });

  // Harm: another window's repository is taken out, as its name is the one this form once put in.
  test('leaving takes out nothing that became another repository meanwhile', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    await o.sources.settle();
    o.machine.inDefault = <DefaultRepository>[_held('tools', upstream: 'git@example.org:other/tools.git')];
    await o.sources.leave();
    expect(o.machine.leftDefault, isEmpty);
  });

  // Harm: the person chose Default, and the work starts in a project of their organization, with its reach.
  test('a checkout of a project\'s repository starts in Default and asks nothing about its file', () async {
    for (final first in const <FirstStart>[
      FirstStart(outcome: FirstStart.known, project: 'payments'),
      FirstStart(outcome: 'NO_PLUGIN'),
      FirstStart(outcome: 'NOTHING_RECOGNIZED'),
    ]) {
      final o = await _open(origin: address);
      o.machine.theFirstStartSays = first;
      o.sources.choosePlace(DefaultPlace.checkout);
      await o.sources.pickACheckout();
      expect(o.asked, isEmpty, reason: first.outcome);
      expect(await o.sources.settle(), isTrue);
      expect(o.starting.project?.name, defaultProject);
      expect(o.starting.repository, 'x');
      expect(o.machine.firstStartsConfirmed, isEmpty);
      await o.sources.leave();
      expect(_names(o), isEmpty, reason: 'left, nothing of it stays in Default');
    }
  });

  // Harm: the first start stops on the address of a subtree the person confirmed a step before.
  test(
    'a checkout is named with its repository each time the step is left, also for one Default held before',
    () async {
      for (final holds in <List<DefaultRepository>>[
        const <DefaultRepository>[],
        const <DefaultRepository>[_ofTheCheckout],
      ]) {
        final o = await _open(holds: holds, origin: address);
        o.sources.choosePlace(DefaultPlace.checkout);
        await o.sources.pickACheckout();
        expect(await o.sources.settle(), isTrue);
        expect(o.machine.checkoutsEntered, <String>['/home/me/x']);
        expect(o.machine.addedToDefault, isEmpty, reason: 'its origin is not named beside it');
        // Back, where another address was confirmed, and on again.
        expect(await o.sources.settle(), isTrue);
        expect(o.machine.checkoutsEntered, hasLength(2));
        await o.sources.leave();
        expect(_names(o), <String>[for (final each in holds) each.name]);
      }
    },
  );

  // Harm: a refusal is swallowed, or said in the machine's own terms, and the person does not know what to do.
  test('a checkout the machine refuses holds the step and is said', () async {
    for (final (refusal, words) in const <(DaemonRefusal, String)>[
      (DaemonRefusal('NoSuchCheckout', <String, dynamic>{'checkout': '/home/me/x'}), 'Choose it again'),
      (DaemonRefusal('InvalidParameter', <String, dynamic>{'parameter': 'checkout'}), 'holds no commit yet'),
    ]) {
      for (final holds in <List<DefaultRepository>>[
        const <DefaultRepository>[],
        const <DefaultRepository>[_ofTheCheckout],
      ]) {
        final o = await _open(holds: holds, origin: address);
        o.sources.choosePlace(DefaultPlace.checkout);
        await o.sources.pickACheckout();
        o.machine.checkoutRefused = refusal;
        expect(await o.sources.settle(), isFalse);
        expect(o.sources.problem, allOf(contains('/home/me/x'), contains(words)));
        expect(_names(o), <String>[for (final each in holds) each.name]);
      }
    }
  });

  // Harm: a checkout with no origin cannot be worked in, though its approved work goes back into it.
  test('a checkout with no origin is entered as any other', () async {
    final o = await _open(origin: '');
    o.sources.choosePlace(DefaultPlace.checkout);
    await o.sources.pickACheckout();
    expect(await o.sources.settle(), isTrue, reason: '${o.sources.problem}');
    expect(o.starting.repository, 'x');
  });

  // Harm: the start takes an entry of the same origin, and approved work goes to the forge instead of the checkout.
  test('a checkout is an entry of its own beside one of the same origin', () async {
    final o = await _open(holds: <DefaultRepository>[_held('x')], origin: 'git@example.org:acme/x.git');
    o.sources
      ..choosePlace(DefaultPlace.checkout)
      ..callIt('mine');
    await o.sources.pickACheckout();
    expect(await o.sources.settle(), isTrue, reason: '${o.sources.problem}');
    expect(o.starting.repository, 'mine');
    await o.sources.leave();
    expect(_names(o), <String>['x']);
  });

  // Harm: a repository nobody started work on stays in Default, since the machine put it in and then failed.
  test('what went into Default before the machine failed goes out again with the form', () async {
    final o = await _open(origin: address);
    o.sources.choosePlace(DefaultPlace.checkout);
    await o.sources.pickACheckout();
    o.machine.addressesNotKept = () {};
    for (final _ in <String>['added', 'there already']) {
      expect(await o.sources.settle(), isFalse);
      expect(o.sources.problem, contains('the disk is full'));
      expect(_names(o), <String>['x']);
    }
    await o.sources.leave();
    expect(_names(o), isEmpty);
  });

  // Harm: the machine's own reason is lost, and nobody hears that a repository may be left in Default.
  test('a machine that fails and is gone is said with its reason and what is not known', () async {
    final o = await _open(origin: address);
    o.sources.choosePlace(DefaultPlace.checkout);
    await o.sources.pickACheckout();
    o.machine.addressesNotKept = () => o.machine.defaultReadFails = const Disconnected('gone');
    expect(await o.sources.settle(), isFalse);
    expect(o.sources.problem, allOf(contains('the disk is full'), contains('is not known')));
  });

  // Harm: work starts on a repository that goes out of Default under it as the form closes.
  test('what a start was sent for stays in Default', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    await o.sources.settle();
    o.sources.keep();
    await o.sources.leave();
    expect(_names(o), <String>['tools']);
  });

  // Harm: the form is closed while the machine adds, and what it adds stays though nothing starts on it.
  test('a form left while the machine puts it in takes it out once that is done', () async {
    final o = await _open();
    o.machine.answered = Completer<void>();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    final settling = o.sources.settle();
    await pumpEventQueue();
    expect(_names(o), <String>['tools']);
    await o.sources.leave();
    o.machine.answered!.complete();
    expect(await settling, isFalse);
    expect(_names(o), isEmpty);
    expect(o.starting.repository, isNull);
  });

  // Harm: the work starts on the repository named first, while another one is on screen.
  test('another repository named after going on is the one that counts, and the first goes out', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    await o.sources.settle();
    o.sources.typeAddress('git@example.org:acme/other.git');
    expect(o.starting.repository, isNull);
    expect(o.sources.settled, isFalse);
    expect(await o.sources.settle(), isTrue);
    expect(o.starting.repository, 'other');
    expect(_names(o), <String>['other']);
  });

  // Harm: a password typed within an address goes to the machine and into its list, for everyone to read.
  test('an address that carries a password is not sent', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress('https://me:hunter2@example.org/acme/tools.git');
    expect(await o.sources.settle(), isFalse);
    expect(o.machine.addedToDefault, isEmpty);
    expect(o.sources.problem, isNot(contains('hunter2')));
  });

  // Harm: a repository that stayed in Default is nowhere said, as the form that put it in is gone.
  test('what could not be taken out again is said once the form is gone', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    await o.sources.settle();
    o.machine.defaultReadFails = const Disconnected('gone');
    await o.sources.leave();
    expect(o.said.single, contains('tools could not be taken out of Default again on saturn'));
  });

  // Harm: the repository just named goes out of Default as the person chooses it there, and cannot be chosen any more.
  test('what the form put in can be chosen among those worked on before, and is still its own to take out', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    await o.sources.settle();
    o.sources.choosePlace(DefaultPlace.before);
    expect(o.sources.repositories!.map((each) => each.name), <String>['tools']);
    o.sources.chooseHeld('tools');
    expect(await o.sources.settle(), isTrue, reason: '${o.sources.problem}');
    expect(o.starting.repository, 'tools');
    expect(o.machine.leftDefault, isEmpty);
    await o.sources.leave();
    expect(_names(o), isEmpty);
  });

  // Harm: the form is closed while a checkout is asked about, and what it put in before stays in Default.
  test('a form left while the machine is asked of something else takes out what it put in', () async {
    final o = await _open();
    o.sources
      ..choosePlace(DefaultPlace.address)
      ..typeAddress(address);
    await o.sources.settle();
    o.machine
      ..asked = Completer<void>()
      ..theFirstStartSays = const FirstStart(outcome: FirstStart.askNew, fileName: 'porelo.yml', hash: 'h1');
    final picking = o.sources.pickACheckout();
    await pumpEventQueue();
    await o.sources.leave();
    o.machine.asked!.complete();
    await picking;
    await pumpEventQueue();
    expect(_names(o), isEmpty);
    expect(o.asked, isEmpty, reason: 'nothing is asked by a form that is gone');
  });

  group('the class of a start from a checkout', () {
    Future<_Open> fromACheckout({List<DefaultRepository> holds = const <DefaultRepository>[], String? origin}) async {
      final o = await _open(holds: holds, origin: origin ?? address);
      o.machine.sources.putACheckout('/home/me/x', branch: 'main', origin: origin ?? address);
      o.sources.choosePlace(DefaultPlace.checkout);
      await o.sources.pickACheckout();
      return o;
    }

    Future<void> start(_Open o) async {
      await pumpEventQueue();
      o.starting
        ..callIt('work')
        ..chooseAgent('an-agent')
        ..chooseMode(Mode.shell);
      await pumpEventQueue();
      o.starting.press()!.send().listen((_) {});
    }

    // Harm: work goes to the forge without a review though nobody chose that.
    test('is guarded unless the person chooses online, which the check and the start both carry', () async {
      final guarded = await fromACheckout();
      expect(guarded.sources.offersTheClass, isTrue);
      expect(guarded.sources.online, isFalse);
      expect(await guarded.sources.settle(), isTrue);
      await start(guarded);
      expect(guarded.machine.askedOnline, everyElement(isFalse));
      expect(guarded.machine.startedOnline, <bool>[false]);

      final online = await fromACheckout();
      expect(online.sources.central, address, reason: 'said before anything is entered or made');
      expect(online.machine.checkoutsEntered, isEmpty);
      online.sources.goOnline(chosen: true);
      expect(await online.sources.settle(), isTrue);
      await start(online);
      expect(online.machine.askedOnline, isNotEmpty);
      expect(online.machine.askedOnline, everyElement(isTrue));
      expect(online.machine.startedOnline, <bool>[true]);
      expect(online.starting.readiness?.target?.address, address);
    });

    test('changed after the step was left asks the machine anew', () async {
      final o = await fromACheckout();
      await o.sources.settle();
      o.sources.goOnline(chosen: true);
      expect(o.sources.settled, isFalse);
      expect(o.starting.readiness, isNull);
      await o.sources.settle();
      await pumpEventQueue();
      expect(o.machine.askedOnline.last, isTrue);
    });

    // Harm: an online choice moves on to a repository the person did not make it for.
    test('goes back to guarded with another checkout, way, project or machine', () async {
      Future<_Open> online() async {
        final o = await fromACheckout();
        o.sources.goOnline(chosen: true);
        await o.sources.settle();
        expect(o.starting.online, isTrue);
        return o;
      }

      for (final (what, change) in <(String, void Function(_Open))>[
        ('place', (o) => o.sources.choosePlace(DefaultPlace.before)),
        ('way', (o) => unawaited(o.starting.chooseWay(StartWay.myForges))),
        ('project', (o) => o.starting.moveTo(o.starting.project!)),
        ('machine', (o) => o.starting.leaveTheMachine()),
        ('repository', (o) => o.starting.chooseRepository('other')),
        ('form', (o) => o.starting.close()),
      ]) {
        final o = await online();
        change(o);
        expect(o.starting.online, isFalse, reason: what);
      }
      final again = await online();
      await again.sources.pickACheckout();
      expect(again.starting.online, isTrue, reason: 'the same checkout chosen again');
    });

    // Harm: a start that failed goes online again for another checkout that took its name in Default meanwhile.
    test('opened again after a failure is online for the same checkout alone', () async {
      for (final (folder, online) in const <(String, bool)>[('/home/me/x', true), ('/home/me/y', false)]) {
        final o = await fromACheckout();
        o.sources.goOnline(chosen: true);
        await o.sources.settle();
        await start(o);
        final pressed = o.starting.press()!;
        final project = o.starting.project!;
        o.starting.close();
        o.machine.sources.putACheckout('/home/me/y', branch: 'main', origin: 'https://forge.example.org/acme/y.git');
        o.machine.inDefault = <DefaultRepository>[
          for (final each in o.machine.inDefault)
            if (each.upstream == '/home/me/x')
              DefaultRepository(name: each.name, upstream: folder, checkout: folder, source: 'CHECKOUT', remote: '')
            else
              each,
        ];
        o.machine.askedOnline.clear();
        await o.starting.openAgain(o.machine, project, pressed.choices, null);
        await pumpEventQueue();
        expect(o.starting.online, online, reason: folder);
        expect(o.machine.askedOnline, isNotEmpty);
        expect(o.machine.askedOnline, everyElement(online), reason: folder);
      }
    });

    // Harm: the address confirmed for a subtree is never kept for the entry, and the start is refused for it for good.
    test('names the checkout of one worked on before again, so what was confirmed for it counts', () async {
      final o = await _open(holds: <DefaultRepository>[_ofTheCheckout]);
      o.machine.sources.putACheckout('/home/me/x', branch: 'main', origin: address);
      o.sources
        ..choosePlace(DefaultPlace.before)
        ..chooseHeld('x');
      await pumpEventQueue();
      expect(await o.sources.settle(), isTrue);
      expect(o.machine.checkoutsEntered, isEmpty, reason: 'a guarded start needs none of it');
      o.sources.goOnline(chosen: true);
      expect(await o.sources.settle(), isTrue);
      expect(o.machine.checkoutsEntered, <String>['/home/me/x']);
      expect(o.starting.repository, 'x');
      await o.sources.leave();
      expect(_names(o), contains('x'), reason: 'it was there before this form');
    });

    // Harm: a start is sent online though the machine names nowhere for its work to go.
    test('cannot be online where the machine names no central forge', () async {
      final o = await fromACheckout(origin: '');
      expect(o.sources.central, isEmpty);
      o.sources.goOnline(chosen: true);
      expect(o.sources.online, isFalse);
    });

    test('is offered for a checkout worked on before, and not for an address', () async {
      final o = await _open(holds: <DefaultRepository>[_ofTheCheckout, _held('tools')]);
      o.machine.sources.putACheckout(
        '/home/me/x',
        branch: 'main',
        origin: address,
        central: 'https://central.example/x',
      );
      o.sources
        ..choosePlace(DefaultPlace.before)
        ..chooseHeld('x');
      expect(o.sources.offersTheClass, isTrue);
      expect(o.sources.central, isNull, reason: 'not answered yet');
      o.sources.goOnline(chosen: true);
      expect(o.sources.online, isFalse, reason: 'not chosen before its address is on screen');
      await pumpEventQueue();
      expect(o.sources.central, 'https://central.example/x');
      o.sources.goOnline(chosen: true);
      expect(await o.sources.settle(), isTrue);
      await pumpEventQueue();
      expect(o.machine.askedOnline.last, isTrue);
      expect(o.starting.checkoutBranch, 'main');
      o.sources.chooseHeld('tools');
      expect(o.sources.offersTheClass, isFalse);
      expect(o.sources.online, isFalse);
      o.sources
        ..choosePlace(DefaultPlace.address)
        ..typeAddress(address);
      expect(o.sources.offersTheClass, isFalse);
    });

    test('says why the machine could not name the address of one worked on before', () async {
      final o = await _open(holds: const <DefaultRepository>[_ofTheCheckout]);
      o.sources
        ..choosePlace(DefaultPlace.before)
        ..chooseHeld('x');
      await pumpEventQueue();
      expect(o.sources.central, isNull);
      expect(o.sources.centralNotRead, contains('/home/me/x'));
    });
  });
}
