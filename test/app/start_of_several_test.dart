import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_refusals.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

const _utils = ChosenSource('https://forge.example.org/me/utils.git');
const _shop = ChosenSource('https://forge.example.org/me/shop.git', branch: 'next');

void main() {
  setUpAll(() => StartWork.askAfterTyping = Duration.zero);

  late FakeBackend machine;
  late StartWork starting;

  setUp(() async {
    machine = FakeBackend(const <Task>[]);
    starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    starting.chooseMode(Mode.agent);
  });

  Future<void> choose(StartWay way, List<ChosenSource> sources) async {
    await starting.chooseWay(way);
    sources.forEach(starting.putIn);
    await pumpEventQueue();
  }

  Future<void> start() async {
    final pressed = starting.press()!;
    unawaited(pressed.send().drain<void>());
    await pumpEventQueue();
  }

  // Harm: the window suggests a checkout name Porelo refuses, also after a name is taken.
  test('four long repository names fit with one and two digit checkout numbers', () {
    final sources = [
      for (final letter in ['a', 'b', 'c', 'd']) ChosenSource(letter * 40),
    ];
    final joined = '${'a' * 40}-${'b' * 40}-plus-2';
    final taken = <String>{};
    for (var number = 1; number <= 12; number++) {
      final suffix = number == 1 ? '' : '-$number';
      final name = suggestedCheckoutName(sources, taken);
      expect(name, '${joined.substring(0, 63 - suffix.length)}$suffix');
      expect(name.length, lessThanOrEqualTo(63));
      expect(name.endsWith('-'), isFalse);
      expect(taken.add(name), isTrue);
    }
  });

  test('a checkout cut at a hyphen drops it before the end or the number', () {
    final sources = [ChosenSource('a' * 62), const ChosenSource('b')];
    expect(suggestedCheckoutName(sources), 'a' * 62);
    final numbered = [ChosenSource('a' * 60), const ChosenSource('bbbb')];
    final first = suggestedCheckoutName(numbered);
    expect(suggestedCheckoutName(numbered, {first}), '${'a' * 60}-2');
  });

  test('a long suggested checkout is numbered on after the machine reports names taken', () async {
    final sources = [
      for (final letter in ['a', 'b', 'c', 'd']) ChosenSource(letter * 40),
    ];
    final joined = '${'a' * 40}-${'b' * 40}-plus-2';
    machine.checkoutsTaken[''] = {
      joined.substring(0, 63),
      for (var number = 2; number <= 9; number++) '${joined.substring(0, 61)}-$number',
    };
    await choose(StartWay.theProjects, sources);
    expect(starting.checkoutName, '${joined.substring(0, 60)}-10');
    expect(starting.checkoutNameProblem, isNull);
    expect(
      machine.askedAboutSources.where((each) => each != null).map((each) => each!.checkout.name),
      contains(starting.checkoutName),
    );
  });

  // Harm: an overlong typed name reaches the machine instead of being refused in the form.
  test('a typed checkout accepts 63 characters and refuses 64 before asking the machine', () async {
    await choose(StartWay.myForges, const [_utils, _shop]);
    starting.callTheCheckout('a' * 63);
    await pumpEventQueue();
    expect(starting.checkoutNameProblem, isNull);
    final asked = machine.askedAboutSources.length;
    starting.callTheCheckout('a' * 64);
    await pumpEventQueue();
    expect(starting.checkoutNameProblem, 'The name of a checkout holds at most 63 characters; this one has 64.');
    expect(starting.ready, isFalse);
    expect(starting.press(), isNull);
    expect(machine.askedAboutSources.length, asked);
    expect(machine.starts, isEmpty);
  });

  test('repositories of the person\'s forges start in Default, with their branches and the new checkout', () async {
    await choose(StartWay.myForges, const [_utils, _shop]);
    starting.makeItIn('/home/me/work');
    await pumpEventQueue();
    expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    await start();
    expect(machine.starts.single.project, 'default');
    expect(machine.starts.single.repository, isNull);
    expect(machine.startedSources.single?.sources, const [_utils, _shop]);
    expect(machine.startedSources.single?.checkout, const NewCheckout('utils-shop', folder: '/home/me/work'));
  });

  test('the project\'s own repositories start in the project', () async {
    await choose(StartWay.theProjects, const [ChosenSource('api'), ChosenSource('web')]);
    await start();
    expect(machine.starts.single.project, 'checkout');
    expect(machine.startedSources.single?.checkout, const NewCheckout('api-web'));
  });

  for (final (names, suggested) in const [
    (['utils'], 'utils'),
    (['utils', 'Shop'], 'utils-shop'),
    (['utils', 'shop', 'web.git'], 'utils-shop-web'),
    (['utils', 'shop', 'web', 'api'], 'utils-shop-plus-2'),
    (['utils', 'shop', 'web', 'api', 'docs'], 'utils-shop-plus-3'),
    (['porelo', 'porelo-adapters', 'porelo-frontend'], 'porelo-adapters-frontend'),
    (['porelo-adapters'], 'porelo-adapters'),
    (['porelo', 'porelos-tools'], 'porelo-porelos-tools'),
    (['porelo', 'porelo-adapters', 'porelo-frontend', 'porelo-pi'], 'porelo-adapters-plus-2'),
  ]) {
    test('the checkout of ${names.join(', ')} is suggested as $suggested', () {
      expect(
        suggestedCheckoutName([for (final name in names) ChosenSource('https://forge.example.org/me/$name')]),
        suggested,
      );
    });
  }

  test('a directory given names its part, and a name the person typed stays', () async {
    await choose(StartWay.myForges, const [ChosenSource('git@forge.example.org:me/utils.git', directory: 'tools')]);
    expect(starting.checkoutName, 'tools');
    expect(starting.name, 'tools', reason: 'the work is called after it');
    starting
      ..callTheCheckout('mine')
      ..putIn(_shop);
    expect(starting.checkoutName, 'mine');
  });

  // Harm: work starts with other repositories than the ones the machine said yes to.
  final changes = <String, void Function(StartWork)>{
    'a repository more': (starting) => starting.putIn(const ChosenSource('https://forge.example.org/me/web.git')),
    'a repository less': (starting) => starting.takeOut(_shop.address),
    'another branch': (starting) => starting.putIn(ChosenSource(_shop.address, branch: 'other')),
    'another directory': (starting) => starting.putIn(ChosenSource(_shop.address, directory: 'store')),
    'another folder': (starting) => starting.makeItIn('/srv/elsewhere'),
    'another name': (starting) => starting.callTheCheckout('elsewhere'),
  };
  for (final MapEntry(key: what, value: change) in changes.entries) {
    test('an answer still out before $what never makes the start ready', () async {
      await choose(StartWay.myForges, const [_utils, _shop]);
      expect(starting.ready, isTrue);
      final early = machine.heldReadiness = Completer<void>();
      unawaited(starting.askAgain());
      await pumpEventQueue();
      final late = machine.heldReadiness = Completer<void>();
      change(starting);
      await pumpEventQueue();
      expect(starting.readiness, isNull, reason: 'what was said is about other choices');
      early.complete();
      await pumpEventQueue();
      expect(starting.readiness, isNull);
      expect(starting.ready, isFalse);
      late.complete();
      await pumpEventQueue();
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
      expect(machine.askedAboutSources.last?.sources, starting.sources);
      expect(machine.askedAboutSources.last?.checkout, starting.newCheckout);
    });
  }

  for (final mode in const [Mode.shell, Mode.agent, Mode.unattended]) {
    test('a repository the machine refuses holds a start as ${mode.name}, with no way around it', () async {
      machine.sourceOutcomes['shop'] = SourceOutcome.pushRefused;
      await choose(StartWay.myForges, const [_utils, _shop]);
      starting
        ..chooseMode(mode)
        ..ask('do it');
      await pumpEventQueue();
      expect(starting.ready, isFalse);
      expect(starting.whatItWouldCost, isNull);
      expect(starting.repositoryProblem, contains('the reason stands above'));
      expect(starting.sourceChecks.map((each) => each.ready), [true, false]);
    });
  }

  // Harm: the window offers a start the machine refuses in every mode, and names a cost it does not have.
  for (final mode in const [Mode.shell, Mode.agent, Mode.unattended]) {
    test('a subtree the machine refuses holds a start in one repository as ${mode.name}', () async {
      machine.nextReadiness = const Readiness(
        ready: false,
        outcome: StartOutcome.sourcesRefused,
        agent: 'an-agent',
        provider: '',
        credential: '',
        detail: 'lib was added without --squash',
        agentSource: 'ONLY_ONE',
      );
      starting
        ..chooseMode(mode)
        ..ask('do it');
      await starting.askAgain();
      expect(starting.ready, isFalse);
      expect(starting.whatItWouldCost, isNull);
      expect(starting.taskProblem, 'lib was added without --squash');
    });
  }

  // Harm: the form breaks while it is still being filled in, or says the machine answered what nobody asked.
  test('a way without a repository yet says only that one is missing', () async {
    starting.chooseAgent('an-agent');
    await choose(StartWay.myForges, const []);
    expect(starting.taskProblem, isNull);
    expect(starting.ready, isFalse);
    expect(starting.repositoryProblem, 'Choose at least one repository.');
  });

  // Harm: what a machine says late of one repository goes out beside the several chosen since.
  test('a repository left as the only one offered never joins several chosen since', () async {
    final project = Project.from(
      answers.said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'porelo',
        'file': '/home/me/porelo/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'porelo-project'},
          <String, dynamic>{'name': 'core'},
          <String, dynamic>{'name': 'web'},
        ],
      }),
    );
    machine.theProjectsItHas = <Project>[project];
    await starting.open(machine, project);
    starting.chooseMode(Mode.agent);
    await choose(StartWay.myForges, const [_utils]);
    starting.offerOnly(const {'core'}, null);
    await pumpEventQueue();
    expect(starting.repository, isNull);
    expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
  });

  test('what belongs to a new checkout leaves the answer for one repository alone', () async {
    await starting.open(machine, machine.theProjectsItHas.first);
    final said = starting.readiness;
    expect(said, isNotNull);
    starting
      ..callTheCheckout('elsewhere')
      ..makeItIn('/srv')
      ..takeOut(_utils.address);
    expect(starting.readiness, same(said));
  });

  test('a name typed can be emptied, and is suggested again once the repositories change', () async {
    await starting.open(machine, machine.theProjectsItHas.first);
    await starting.chooseWay(StartWay.myForges);
    starting
      ..putIn(const ChosenSource('https://forge.example.org/me/api.git'))
      ..callTheCheckout('a')
      ..callTheCheckout('');
    expect(starting.checkoutName, '');
    expect(starting.checkoutNameProblem, 'Give the new checkout a name.');
    starting.putIn(const ChosenSource('https://forge.example.org/me/web.git'));
    expect(starting.checkoutName, 'api-web');
  });

  // Harm: each letter of a name has the machine ask every forge again.
  test('a name being typed is asked about once', () async {
    await choose(StartWay.myForges, const [_utils]);
    final before = machine.askedAboutSources.length;
    for (final typed in const ['m', 'mi', 'min', 'mine']) {
      starting.callTheCheckout(typed);
      expect(starting.taskProblem, 'Wait for the machine to say whether work can start.');
    }
    await pumpEventQueue();
    expect(machine.askedAboutSources.length, before + 1);
    expect(machine.askedAboutSources.last?.checkout.name, 'mine');
    expect(starting.ready, isTrue);
  });

  // Harm: the start is closed by a name nobody but the window chose.
  test('a suggested name a repository of the project has is numbered on, and the start is open', () async {
    machine.checkoutsTaken[''] = {'probe-tools'};
    await choose(StartWay.theProjects, const [ChosenSource('probe-tools'), ChosenSource('probe')]);
    expect(starting.checkoutName, 'probe-tools-2');
    expect(starting.repositoryProblem, isNull);
    expect(starting.ready, isTrue);
  });

  test('a second and a third start of the same repositories in one folder are numbered on', () async {
    machine.checkoutsTaken['/home/me/work'] = {'utils-shop', 'utils-shop-2'};
    await choose(StartWay.myForges, const [_utils, _shop]);
    expect(starting.checkoutName, 'utils-shop');
    starting.makeItIn('/home/me/work');
    await pumpEventQueue();
    expect(starting.checkoutName, 'utils-shop-3');
    expect(starting.ready, isTrue);
    starting.makeItIn(null);
    await pumpEventQueue();
    expect(starting.checkoutName, 'utils-shop', reason: 'it is taken in the other folder alone');
  });

  // Harm: work goes into a checkout of another name than the person gave it.
  test('a taken name the person typed is never changed, and the refusal stands', () async {
    machine.checkoutsTaken[''] = {'mine'};
    await choose(StartWay.myForges, const [_utils, _shop]);
    starting.callTheCheckout('mine');
    await pumpEventQueue();
    expect(starting.checkoutName, 'mine');
    expect(starting.repositoryProblem, contains('already holds something of that name'));
    expect(starting.ready, isFalse);
  });

  // Harm: the machine is asked without end, and every repository's forge with it.
  test('a machine that takes no name is not asked without end, and its refusal is said', () async {
    machine.checkoutRefusedAs = 'NAME_TAKEN';
    await choose(StartWay.myForges, const [_utils]);
    expect(machine.askedAboutSources.length, lessThan(20));
    expect(starting.repositoryProblem, contains('already holds something of that name'));
    expect(starting.ready, isFalse);
  });

  // Harm: a start the person closed goes on asking the machine, and every repository's forge with it.
  test('a taken name answered after the start was closed asks nothing more', () async {
    machine.checkoutsTaken[''] = {'utils'};
    final closed = StartWork();
    await closed.open(machine, machine.theProjectsItHas.first);
    closed.chooseMode(Mode.agent);
    await closed.chooseWay(StartWay.myForges);
    final held = machine.heldReadiness = Completer<void>();
    closed.putIn(_utils);
    await pumpEventQueue();
    final asked = machine.askedAboutSources.length;
    expect(machine.askedAboutSources.last?.checkout.name, 'utils');
    closed.dispose();
    machine.heldReadiness = null;
    held.complete();
    await pumpEventQueue();
    expect(machine.askedAboutSources.length, asked);
  });

  // Harm: checks nobody waits for any more run on beside the one that counts, and a start waits seconds longer.
  test('a check is ended once another one replaces it, and only then', () async {
    await choose(StartWay.myForges, const [_utils]);
    expect(machine.checksEnded, 0);
    final early = machine.heldReadiness = Completer<void>();
    starting.putIn(_shop);
    await pumpEventQueue();
    expect(machine.checksEnded, 0, reason: 'its answer is waited for');
    machine.heldReadiness = null;
    starting.putIn(const ChosenSource('https://forge.example.org/me/web.git'));
    await pumpEventQueue();
    expect(machine.checksEnded, 1);
    expect(starting.ready, isFalse, reason: 'a question is still out');
    machine.readinessFails = const Disconnected('nobody waits', reason: DisconnectionReason.noLongerWanted);
    early.complete();
    await pumpEventQueue();
    machine.readinessFails = null;
    expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    expect(starting.problem, isNull, reason: 'the ended one says nothing');
    expect(starting.mayAskWhetherAgain, isFalse);
    expect(machine.checksEnded, 1);
  });

  for (final (what, end) in <(String, void Function(StartWork))>[
    ('closing the form', (starting) => starting.close()),
    ('its end', (starting) => starting.dispose()),
    ('a checkout changed', (starting) => starting.dropTheAnswer()),
  ]) {
    test('$what ends the check that runs', () async {
      final form = StartWork();
      await form.open(machine, machine.theProjectsItHas.first);
      await form.chooseWay(StartWay.myForges);
      final held = machine.heldReadiness = Completer<void>();
      form.putIn(_utils);
      await pumpEventQueue();
      final before = machine.checksEnded;
      end(form);
      await pumpEventQueue();
      expect(machine.checksEnded, before + 1);
      held.complete();
      await pumpEventQueue();
      expect(form.readiness, isNull);
    });
  }

  // Harm: the answer about a repository the machine does not have is taken for one about what is chosen now.
  test('a repository no longer offered takes the check about it along', () async {
    final form = StartWork();
    addTearDown(form.dispose);
    await form.open(machine, machine.theProjectsItHas.first);
    final held = machine.heldReadiness = Completer<void>();
    form.chooseRepository('api');
    await pumpEventQueue();
    final before = machine.checksEnded;
    form.offerOnly(const {}, null);
    await pumpEventQueue();
    expect(machine.checksEnded, before + 1);
    held.complete();
    await pumpEventQueue();
    expect(form.readiness, isNull);
  });

  test('a place the machine refuses holds the start and says why', () async {
    machine.checkoutRefusedAs = 'NAME_TAKEN';
    await choose(StartWay.myForges, const [_utils]);
    expect(starting.repositoryProblem, contains('already holds something of that name'));
    expect(starting.ready, isFalse);
  });

  // Harm: a person told that the folder holds the name looks there and finds nothing, where the machine keeps the
  // gate of an earlier repository of that name.
  test('a name the machine holds elsewhere is said as the machine says it', () async {
    machine
      ..checkoutRefusedAs = 'NAME_TAKEN'
      ..checkoutRefusedWhy = "'default' had a repository called 'utils' before, whose gate is kept: take another name";
    await choose(StartWay.myForges, const [_utils]);
    expect(starting.repositoryProblem, contains('whose gate is kept: take another name.'));
    expect(starting.repositoryProblem, isNot(contains('the folder already holds')));
  });

  // Harm: a yes that checked one of two repositories starts both.
  test('a yes without a check for each repository holds the start', () async {
    machine.checksOnly = 1;
    await choose(StartWay.myForges, const [_utils, _shop]);
    expect(starting.readiness?.ready, isTrue);
    expect(starting.ready, isFalse);
    expect(starting.mayAskWhetherAgain, isTrue);
  });

  for (final (how, failure) in <(String, Object)>[
    ('is refused', const DaemonRefusal('Failed', {'message': 'no'})),
    ('is too late', TimeoutException('nothing came')),
    ('cannot be read', const FormatException('no such shape')),
    ('is not served', const FeatureNotSupported('CanStart(sources)')),
  ]) {
    test('a question that $how holds the start until it is asked again', () async {
      machine.readinessFails = failure;
      await choose(StartWay.myForges, const [_utils]);
      expect(starting.ready, isFalse);
      expect(starting.taskProblem, contains('did not say whether work can start'));
      expect(starting.mayAskWhetherAgain, isTrue);
      machine.readinessFails = null;
      await starting.askAgain();
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    });
  }

  test('a checkout without a repository, a name or a whole path is not asked about', () async {
    await choose(StartWay.myForges, const []);
    expect(starting.repositoryProblem, 'Choose at least one repository.');
    starting.putIn(_utils);
    starting.callTheCheckout('No Such');
    expect(starting.repositoryProblem, contains('lowercase'));
    starting
      ..callTheCheckout('fine')
      ..makeItIn('relative/folder');
    expect(starting.repositoryProblem, contains('whole path'));
    await pumpEventQueue();
    final before = machine.canStartAsked;
    await starting.askAgain();
    expect(machine.canStartAsked, before);
  });

  // Harm: the next start silently carries the repositories of the one before.
  test('a form opened again starts with one repository', () async {
    await choose(StartWay.myForges, const [_utils]);
    await starting.open(machine, machine.theProjectsItHas.first);
    expect(starting.inANewCheckout, isFalse);
    expect(starting.sources, isEmpty);
  });

  test('going back to one repository asks the machine again about that one', () async {
    await choose(StartWay.myForges, const [_utils]);
    await starting.chooseWay(StartWay.oneRepository);
    await pumpEventQueue();
    expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
  });

  test('what Start refuses of the repositories is said for each that holds it', () {
    final said = startRefusalWords(
      const DaemonRefusal('SourcesRefused', {
        'sources': [
          {'directory': 'utils', 'outcome': 'READY', 'detail': 'fine'},
          {'directory': 'shop', 'outcome': 'SUBMODULE', 'detail': 'it holds a submodule'},
        ],
      }),
      machine: 'saturn',
    );
    expect(said, 'Nothing was started on saturn. shop: it holds a submodule.');
    expect(
      startRefusalWords(const DaemonRefusal('CheckoutRefused', {'reason': 'FOLDER_MISSING'}), machine: 'saturn'),
      'Nothing was started on saturn: the folder for the checkout is not there. Choose another.',
    );
  });
}
