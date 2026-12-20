import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart';

const _api = ChosenSource('https://forge.example.org/me/api.git', branch: 'next');
const _web = ChosenSource('https://forge.example.org/me/web.git', directory: 'site');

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

    test('keeps the model that was typed', () async {
      final project = machine.theProjectsItHas.first;
      await starting.open(machine, project);
      starting
        ..chooseMode(Mode.agent)
        ..chooseAgent('an-agent')
        ..chooseModel('a-model');
      if (starting.repository == null && starting.offeredRepositories.isNotEmpty) {
        starting.chooseRepository(starting.offeredRepositories.first);
      }
      await pumpEventQueue();
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
      await openedAgainOn(submodule);
      expect(starting.model, 'a-model');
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
