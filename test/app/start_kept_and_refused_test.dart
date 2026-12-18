import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/templates.dart';

import '../features/support/world.dart';

const _api = ChosenSource('https://forge.example.org/me/api.git', branch: 'next');
const _web = ChosenSource('https://forge.example.org/me/web.git', directory: 'site');

Project _project(String name, {bool holdsTheCheckout = false, bool kept = true, String from = 'made'}) =>
    Project.from(<String, dynamic>{
      'name': name,
      'securityClass': 'standard',
      'mirror': '/srv/mirror',
      'repositories': <dynamic>[
        for (final each in const ['tool', 'api', 'web'])
          <String, dynamic>{'name': each, 'upstream': 'https://forge.example.org/me/$each.git'},
        if (holdsTheCheckout)
          <String, dynamic>{
            'name': 'api-site',
            'keptHere': kept,
            'subtrees': <dynamic>[
              for (final (directory, address, branch) in const [
                ('api', 'https://forge.example.org/me/api.git', 'next'),
                ('site', 'https://forge.example.org/me/web.git', 'main'),
              ])
                <String, dynamic>{
                  'directory': directory,
                  'address': address,
                  'addressFrom': from,
                  'branch': branch,
                  'split': 'a' * 40,
                  'squashed': true,
                },
            ],
          },
      ],
    });

Task _work(String project, {bool unread = false}) => Task.from(<String, dynamic>{
  'name': 'c',
  'project': project,
  'task': 'old',
  'prompt': 'more',
  'mode': 'UNATTENDED',
  'checkoutMade': <String, dynamic>{'path': '/srv/made/api-site', 'project': project, 'repository': 'api-site'},
  'sources': <dynamic>[
    <String, dynamic>{'directory': 'api', 'address': 'https://forge.example.org/me/api.git', 'branch': 'porelo/old'},
    <String, dynamic>{
      'directory': 'site',
      'address': unread ? '' : 'https://forge.example.org/me/web.git',
      'branch': 'porelo/old',
    },
  ],
});

void main() {
  setUpAll(() => StartWork.askAfterTyping = Duration.zero);

  late FakeBackend machine;
  late StartWork starting;

  setUp(() {
    machine = FakeBackend(const <Task>[]);
    starting = StartWork();
    addTearDown(starting.dispose);
  });

  Future<void> chooseBoth() async {
    await starting.open(machine, machine.theProjectsItHas.first);
    starting
      ..chooseMode(Mode.agent)
      ..chooseAgent('an-agent');
    await starting.chooseWay(StartWay.myForges);
    starting
      ..putIn(_api)
      ..putIn(_web);
    await pumpEventQueue();
  }

  Template job() {
    starting.callTheTemplate('nightly');
    return Template.fromStored(starting.asTemplate!.stored);
  }

  group('a job', () {
    // Harm: the job starts on fewer repositories, or at another branch, than was kept.
    test('keeps every repository with its branch and directory, and no folder', () async {
      await chooseBoth();
      starting.makeItIn('/home/me/work');
      final kept = job();
      expect((kept.project, kept.repository), ('default', 'api-site'));
      expect(kept.sources, const [_api, _web]);
      expect('${kept.stored}', isNot(contains('/home/me/work')));
      expect(kept.startable, isTrue);
    });

    test('starts in its checkout while the machine has it', () async {
      await chooseBoth();
      await starting.openFrom(machine, _project('default', holdsTheCheckout: true), job());
      expect((starting.repository, starting.inANewCheckout), ('api-site', false));
    });

    test('makes its checkout anew once it is gone, asking for the folder and the name again', () async {
      await chooseBoth();
      starting.makeItIn('/home/me/work');
      await starting.openFrom(machine, _project('default'), job());
      await pumpEventQueue();
      expect(starting.way, StartWay.myForges);
      expect(starting.sources, const [_api, _web]);
      expect((starting.checkoutFolder, starting.checkoutName), (null, 'api-site'));
      expect(starting.goneCheckout, 'api-site');
      expect(starting.sourceChecks, hasLength(2), reason: 'the machine is asked about them');
    });

    // Harm: the work starts in somebody's own repository that happens to have the name.
    test('never takes another repository of the same name for its checkout', () async {
      await chooseBoth();
      await starting.openFrom(machine, _project('default', holdsTheCheckout: true, kept: false), job());
      expect((starting.repository, starting.inANewCheckout), (null, true));
    });

    test('kept from the checkout itself holds the repositories it is made of, by name in their project', () async {
      await starting.open(machine, _project('checkout', holdsTheCheckout: true), repository: 'api-site');
      starting.chooseAgent('an-agent');
      final kept = job();
      expect(kept.sources, const [
        ChosenSource('api', branch: 'next'),
        ChosenSource('web', branch: 'main', directory: 'site'),
      ]);
      await starting.openFrom(machine, _project('checkout'), kept);
      expect((starting.way, starting.startsIn), (StartWay.theProjects, 'checkout'));
    });

    // Harm: a checkout is later made from an address nobody confirmed.
    for (final from in const ['remote', 'project', 'a word of later']) {
      test('is not kept from a checkout whose addresses are only suggested by "$from"', () async {
        final project = _project('checkout', holdsTheCheckout: true, from: from);
        await starting.open(machine, project, repository: 'api-site');
        starting
          ..chooseAgent('an-agent')
          ..chooseMode(Mode.agent)
          ..callTheTemplate('nightly');
        expect(starting.asTemplate, isNull);
        expect(starting.templateProblem, contains('cannot be kept as a job'));
      });
    }

    for (final (what, sources) in <(String, Object?)>[
      ('no list', 'api'),
      ('none', <Object?>[]),
      (
        'an entry that is no repository',
        <Object?>[
          <String, Object?>{'address': 'https://f.example.org/a.git'},
          7,
        ],
      ),
      (
        'one without an address',
        <Object?>[
          <String, Object?>{'branch': 'next'},
        ],
      ),
      (
        'a branch that is no name',
        <Object?>[
          <String, Object?>{'address': 'https://f.example.org/a.git', 'branch': 7},
        ],
      ),
      (
        'a secret',
        <Object?>[
          <String, Object?>{'address': 'https://me:secret@f.example.org/a.git'},
        ],
      ),
    ]) {
      test('whose stored repositories are $what is not started, says why, and loses nothing', () {
        final stored = <String, Object?>{
          'name': 'nightly',
          'project': 'default',
          'agent': 'an-agent',
          'mode': 'AGENT',
          'prompt': '',
          'repository': 'a',
          'sources': sources,
          'sourcesFrom': 'forges',
        };
        final read = Template.fromStored(stored);
        expect(read.startable, isFalse);
        expect(read.whyNot, contains('cannot be read'));
        expect(read.stored, stored);
      });
    }

    test('is not kept with an address that carries a secret', () async {
      await chooseBoth();
      starting
        ..callTheTemplate('nightly')
        ..putIn(const ChosenSource('https://me:secret@forge.example.org/me/shop.git'));
      expect(starting.asTemplate, isNull);
      expect(starting.templateProblem, contains('is not kept'));
    });
  });

  group('work whose checkout is gone', () {
    test('holds, and is made anew as new work with the branches asked again', () async {
      await starting.continueFrom(machine, _project('default'), _work('default'));
      expect(starting.ready, isFalse);
      expect(starting.repositoryProblem, contains('api-site is no longer on this machine'));
      await starting.makeItAnew();
      await pumpEventQueue();
      expect(starting.continuing, isNull);
      expect(starting.sources, const [
        ChosenSource('https://forge.example.org/me/api.git'),
        ChosenSource('https://forge.example.org/me/web.git', directory: 'site'),
      ]);
      expect((starting.checkoutFolder, starting.prompt, starting.mode), (null, 'more', Mode.unattended));
      expect(starting.name, isNot('old'));
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    });

    // Harm: the work is started without any word of the checkout it belongs to.
    test('holds too where the project has no other repository to choose', () async {
      final empty = Project.from(const <String, dynamic>{'name': 'default', 'securityClass': 'standard', 'mirror': ''});
      await starting.continueFrom(machine, empty, _work('default'));
      await pumpEventQueue();
      expect(starting.repositoryProblem, contains('api-site is no longer on this machine'));
      expect(starting.press(), isNull);
    });

    // Harm: work is continued in a repository it never was in.
    test('is never moved to another repository, the only one offered included', () async {
      await starting.continueFrom(machine, _project('default'), _work('default'));
      starting
        ..offerOnly(const {'tool'}, null)
        ..chooseRepository('tool');
      await pumpEventQueue();
      expect(starting.repository, isNull);
      expect(starting.ready, isFalse);
    });

    test('in a project names its repositories as the project does', () async {
      await starting.restartFrom(machine, _project('checkout'), _work('checkout'));
      await starting.makeItAnew();
      expect(starting.sources, const [ChosenSource('api'), ChosenSource('web', directory: 'site')]);
      expect((starting.restarting, starting.startsIn), (null, 'checkout'));
    });

    test('is not made anew of fewer repositories than it had', () async {
      await starting.continueFrom(machine, _project('default'), _work('default', unread: true));
      expect(starting.madeAnewFrom, isNull);
      await starting.makeItAnew();
      expect(starting.continuing, isNotNull);
      expect(starting.ready, isFalse);
    });
  });

  group('a start refused once its repositories were fetched', () {
    final submodule = SourcesRefused(
      const VarlinkException('org.fuin.porelo.Tasks1.SourcesRefused', <String, dynamic>{
        'sources': <dynamic>[
          <String, dynamic>{'directory': 'api', 'outcome': 'READY', 'detail': ''},
          <String, dynamic>{'directory': 'site', 'outcome': 'SUBMODULE', 'detail': 'lib/x'},
        ],
      }),
    );

    Future<void> openedAgainOn(Object refusal) async {
      final pressed = starting.press()!;
      final project = machine.theProjectsItHas.first;
      starting.close();
      await starting.openAgain(machine, project, pressed.choices, refusal);
      await pumpEventQueue();
    }

    // Harm: everything chosen is lost, and the same start is refused again without a word of it on the screen.
    test('opens on the same choices and holds, though the machine says it can start', () async {
      await machine.writeDestination(name: 'a-destination', upstream: 'https://api.example.org');
      await chooseBoth();
      starting
        ..chooseMode(Mode.unattended)
        ..prompt = 'Do it'
        ..allowMinutes('45')
        ..makeItIn('/home/me/work')
        ..grant('an-entry', 'a-destination');
      await pumpEventQueue();
      await openedAgainOn(submodule);
      expect(starting.sources, const [_api, _web]);
      expect((starting.checkoutFolder, starting.checkoutName), ('/home/me/work', 'api-site'));
      expect((starting.mode, starting.prompt, starting.minutesText), (Mode.unattended, 'Do it', '45'));
      expect(starting.credentials, {'an-entry': 'a-destination'});
      expect(starting.readiness?.ready, isTrue);
      expect(starting.ready, isFalse);
      expect((starting.checkOf(0)?.ready, starting.checkOf(1)?.outcome.name), (true, 'SUBMODULE'));
    });

    test('for its place says nothing of a start in one repository chosen instead', () async {
      await chooseBoth();
      await openedAgainOn(
        CheckoutRefused(
          const VarlinkException('org.fuin.porelo.Tasks1.CheckoutRefused', <String, dynamic>{'reason': 'EXISTS'}),
        ),
      );
      expect(starting.refusedOnStarting, isNotNull);
      await starting.chooseWay(StartWay.oneRepository);
      expect(starting.refusedOnStarting, isNull);
    });

    test('of work gone on with keeps the model it ran, and says so', () async {
      final work = Task.from(const <String, dynamic>{
        'name': 'c',
        'project': 'checkout',
        'task': 'old',
        'prompt': 'more',
        'mode': 'UNATTENDED',
        'repository': 'tool',
        'agent': 'an-agent',
        'model': 'a-model',
      });
      final project = _project('checkout');
      await starting.continueFrom(machine, project, work);
      if (starting.repository == null) starting.chooseRepository('tool');
      starting.chooseAgent('an-agent');
      await pumpEventQueue();
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
      final pressed = starting.press()!;
      starting.close();
      await starting.openAgain(machine, project, pressed.choices, submodule);
      expect(starting.model, 'a-model');
      expect(starting.modelHelp, startsWith('The model it ran last time'));
      expect(starting.refusedOnStarting, isNotNull, reason: 'a refusal of one repository is said too');
    });

    test('is free again once that repository is changed or taken out, not another one', () async {
      await chooseBoth();
      await openedAgainOn(submodule);
      starting.putIn(const ChosenSource('https://forge.example.org/me/api.git', branch: 'main'));
      await pumpEventQueue();
      expect(starting.ready, isFalse);
      starting.takeOut(_web.address);
      await pumpEventQueue();
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    });

    test('can be tried once more as it is', () async {
      await chooseBoth();
      await openedAgainOn(submodule);
      starting.tryAgainAsItIs();
      await pumpEventQueue();
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    });

    test('for its place holds until the folder or the name changes', () async {
      await chooseBoth();
      await openedAgainOn(
        CheckoutRefused(
          const VarlinkException('org.fuin.porelo.Tasks1.CheckoutRefused', <String, dynamic>{
            'reason': 'EXISTS',
            'detail': '/srv/made/api-site',
          }),
        ),
      );
      expect(starting.repositoryProblem, contains('could not be made'));
      starting.callTheCheckout('another');
      await pumpEventQueue();
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    });

    test('that names no repository chosen still says so and holds', () async {
      await chooseBoth();
      await openedAgainOn(
        SourcesRefused(const VarlinkException('org.fuin.porelo.Tasks1.SourcesRefused', <String, dynamic>{})),
      );
      expect(starting.ready, isFalse);
      expect(starting.repositoryProblem, isNotNull);
      expect(starting.repositoryProblem, starting.refusedOnStarting);
    });
  });
}
