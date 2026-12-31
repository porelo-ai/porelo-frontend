import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/root_there.dart' show ToRoot;
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart';
import 'package:porelo_frontend/src/ui/other_account_dialog.dart' show OtherAccountAnswer;

import '../features/support/world.dart';
import '../support/install_stand_in.dart';
import '../support/real_letters.dart';
import '../support/wsl_stand_in.dart';

/// The step *The VM* of *Add a machine* on Windows, against a `wsl.exe` that does what it is told.
void main() {
  setUpAll(loadRealLetters);

  final answered = <Machine?>[];
  final installed = <({String distribution, String login})>[];
  final asked = <({String name, String distribution})>[];
  OtherAccountAnswer? answer;
  Map<String, Object?>? kept;
  late AddMachine adding;
  setUp(() {
    answered.clear();
    installed.clear();
    asked.clear();
    answer = null;
    kept = null;
  });

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await World.settle(tester);
  }

  Future<WslStandIn> show(
    WidgetTester tester,
    Map<String, DistributionStandIn> distributions, {
    Set<String> watched = const <String>{},
    Set<String> told = const <String>{},
    Map<String, Object?>? left,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final windows = WslStandIn(distributions);
    final install = InstallStandIn();
    adding = AddMachine(place: MachinePlace.here);
    addTearDown(adding.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            key: const Key('open'),
            onPressed: () async => answered.add(
              await showDialog<Machine>(
                context: context,
                builder: (_) => AddMachineWizard(
                  adding: adding,
                  onMachine: install.onMachine,
                  inTheVm: install.inTheVm,
                  desk: WindowsDesk(const {}),
                  left: left,
                  keep: (answers) async => kept = answers,
                  askForTheOtherAccount: (_, {required name, required distribution}) async {
                    asked.add((name: name, distribution: distribution));
                    return answer;
                  },
                  wsl: windows.way(watched: watched, told: told, (adding, {required distribution, required login}) {
                    installed.add((distribution: distribution, login: login));
                    install.setup.prints(['== Porelo =='], null);
                    return install.onMachine(adding, login: login, toRoot: ToRoot.isRoot, password: () => '');
                  }),
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tap(tester, 'open');
    await tap(tester, left == null ? 'wizard-next' : 'setup-go-on');
    return windows;
  }

  bool isAsked(String key) => find.byKey(Key(key)).evaluate().isNotEmpty;
  bool canPress(WidgetTester tester, String key) => tester.widget<FilledButton>(find.byKey(Key(key))).onPressed != null;

  // Harm: one that is on the list already is set up a second time, or one is taken that nobody chose.
  testWidgets('the distributions are offered but for one on the list, and none is chosen among several', (
    tester,
  ) async {
    final windows = await show(
      tester,
      {
        'Ubuntu-26.04': DistributionStandIn(),
        'Debian': DistributionStandIn(running: false),
        'old': DistributionStandIn(),
      },
      watched: {'old'},
    );
    expect(find.text('Ubuntu-26.04 (running)'), findsOneWidget);
    expect(find.text('Debian (stopped)'), findsOneWidget);
    expect(isAsked('wsl-distribution old'), isFalse, reason: 'it is on the list already');
    expect(canPress(tester, 'wizard-next'), isFalse);
    expect(windows.ran, isEmpty, reason: 'nothing is called in one before it is chosen');
  });

  testWidgets('without a distribution the line that installs one is shown, and it is looked for again', (tester) async {
    final windows = await show(tester, {});
    expect(find.text('wsl --install -d Ubuntu-26.04'), findsOneWidget);
    expect(isAsked('wizard-next'), isFalse);
    windows.distributions['Ubuntu-26.04'] = DistributionStandIn();
    await tap(tester, 'setup-look-again');
    expect(canPress(tester, 'wizard-next'), isTrue, reason: 'the only one is no choice');
  });

  testWidgets('with every distribution on the list there is none to add', (tester) async {
    await show(tester, {'old': DistributionStandIn()}, watched: {'old'});
    expect(isAsked('wsl-all-added'), isTrue);
    expect(isAsked('wizard-next'), isFalse);
  });

  // Harm: Porelo set up a second time over one that runs.
  testWidgets('a distribution Porelo runs in is only added', (tester) async {
    final windows = await show(tester, {'Ubuntu-26.04': DistributionStandIn(porelo: true, daemon: true)});
    await tap(tester, 'wizard-next');
    await tap(tester, 'wizard-add');
    expect(windows.changing, isEmpty);
    expect(installed, isEmpty);
    final machine = answered.single!;
    expect((machine.name, machine.kind, machine.distribution), ('Porelo', 'wsl', 'Ubuntu-26.04'));
  });

  // Harm: the window offers to go on with a setup that is finished.
  testWidgets('nothing is kept of the setup once the distribution is added', (tester) async {
    await show(tester, {'Ubuntu-26.04': DistributionStandIn(porelo: true, daemon: true)});
    await tap(tester, 'wizard-next');
    expect(kept, isNotNull, reason: 'one that is left now is offered again');
    await tap(tester, 'wizard-add');
    expect(answered.single, isNotNull);
    expect(kept, isNull);
  });

  // Harm: a stopped distribution is started by being looked at, or an unsupported one is set up.
  testWidgets('one that cannot be used says why, and nothing is changed', (tester) async {
    final windows = await show(tester, {
      'off': DistributionStandIn(running: false),
      'first': DistributionStandIn(version: 1),
      'older': DistributionStandIn(system: ('ubuntu', '24.04', 'Ubuntu 24.04 LTS')),
    });
    for (final (name, finding) in [('off', 'wsl2'), ('first', 'wsl2'), ('older', 'supported')]) {
      await tap(tester, 'wsl-distribution $name');
      await tap(tester, 'wizard-next');
      expect(isAsked('wsl-finding $finding'), isTrue, reason: name);
      expect(isAsked('wizard-next'), isFalse, reason: name);
      expect(isAsked('setup-look-again'), isTrue, reason: name);
    }
    expect(windows.changing, isEmpty);
  });

  // Harm: tasks run as root, or in an account this window does not reach.
  testWidgets('one whose own user is root is refused', (tester) async {
    await show(tester, {'Ubuntu-26.04': DistributionStandIn(user: 'root')});
    await tap(tester, 'wizard-next');
    expect(isAsked('wsl-no-user'), isTrue);
    expect(isAsked('wizard-next'), isFalse);
  });

  // Harm: everything that runs in a distribution ends without the person having said yes to it.
  testWidgets('systemd is turned on and the distribution restarted only after a yes that says what ends', (
    tester,
  ) async {
    final windows = await show(tester, {'Ubuntu-26.04': DistributionStandIn(systemd: false)});
    await tap(tester, 'wizard-next');
    expect(find.textContaining('everything running in it ends'), findsOneWidget);
    expect(isAsked('wizard-next'), isFalse);
    expect(windows.changing, isEmpty);

    await tap(tester, 'wsl-restart');
    expect(windows.changing, [
      allOf(startsWith('root@Ubuntu-26.04'), contains('/etc/wsl.conf')),
      '--terminate Ubuntu-26.04',
      'started Ubuntu-26.04',
    ]);
    expect(canPress(tester, 'wizard-next'), isTrue);
    await tap(tester, 'wizard-next');
    await tap(tester, 'setup-agent porelo-agent-pi');
    await tap(tester, 'wizard-next');
    expect(find.textContaining('Nothing was changed until now'), findsNothing);
    expect(find.textContaining('only systemd was turned on in Ubuntu-26.04'), findsOneWidget);
  });

  // Harm: Porelo goes into another distribution, or for another account, than the page said.
  testWidgets('the distribution checked is the one named and installed in, for its own user', (tester) async {
    final windows = await show(tester, {'Debian': DistributionStandIn(), 'Ubuntu-26.04': DistributionStandIn()});
    await tap(tester, 'wsl-distribution Ubuntu-26.04');
    await tap(tester, 'wizard-next');
    expect((adding.system?.id, adding.system?.version, adding.system?.processor), ('ubuntu', '26.04', 'x86_64'));
    await tap(tester, 'setup-agent porelo-agent-pi');
    await tap(tester, 'wizard-next');
    expect(find.text('Porelo, the WSL distribution Ubuntu-26.04 on this computer'), findsOneWidget);
    expect(find.text('Everything on this computer outside Ubuntu-26.04'), findsOneWidget);
    await tap(tester, 'review-show-lines');
    expect(find.textContaining('--user rowan --with porelo-agent-pi'), findsOneWidget);
    expect(installed, isEmpty, reason: 'nothing is asked for before the yes');
    expect(windows.changing, isEmpty);
    await tap(tester, 'wizard-install');
    expect(installed, [(distribution: 'Ubuntu-26.04', login: 'rowan')]);
  });

  group('a distribution whose Porelo is not set up for its own user', () {
    const name = 'Ubuntu-26.04';

    // Harm: a second, empty Porelo beside the person's own, set up without a word.
    testWidgets('is set up only once the person chose a new one', (tester) async {
      final windows = await show(tester, {name: DistributionStandIn(porelo: true)});
      await tap(tester, 'wizard-next');
      expect(find.textContaining('not set up in the account rowan'), findsOneWidget);
      expect(isAsked('wsl-finding daemon'), isFalse, reason: 'it advises the setup');
      expect(isAsked('wizard-next'), isFalse);
      expect(isAsked('setup-agent porelo-agent-pi'), isFalse);
      expect(windows.changing, isEmpty);
      await tap(tester, 'wsl-new-one');
      await tap(tester, 'setup-agent porelo-agent-pi');
      await tap(tester, 'wizard-next');
      await tap(tester, 'wizard-install');
      expect(installed, [(distribution: name, login: 'rowan')]);
    });

    testWidgets('is added in the account the person names, and nothing is set up', (tester) async {
      const machine = Machine(name: 'Porelo', socketPath: '', kind: 'wsl', distribution: name, account: 'journey');
      final windows = await show(tester, {name: DistributionStandIn(porelo: true, user: 'root')});
      await tap(tester, 'wizard-next');
      expect(isAsked('wsl-elsewhere'), isTrue);
      expect(isAsked('wsl-no-user'), isTrue, reason: 'for a person who wants a new one');
      expect(isAsked('wsl-new-one'), isFalse, reason: 'none is set up for root');
      await tap(tester, 'wsl-other-account');
      expect(asked, [(name: 'Porelo', distribution: name)]);
      expect(isAsked('wsl-elsewhere'), isTrue, reason: 'the question was left');
      answer = (anew: true, machine: null);
      await tap(tester, 'wsl-other-account');
      expect(isAsked('wsl-no-user'), isTrue, reason: 'none is set up for root');
      answer = (anew: false, machine: machine);
      await tap(tester, 'wsl-other-account');
      expect(answered, [machine]);
      expect(installed, isEmpty);
      expect(windows.changing, isEmpty);
    });

    // Harm: the page shows two ways, one of which changes WSL's default for nothing, or offers to set Porelo up for root.
    testWidgets('that starts with root and has another account offers that one alone', (tester) async {
      await show(tester, {
        name: DistributionStandIn(porelo: true, user: 'root', accounts: ['journey']),
      });
      await tap(tester, 'wizard-next');
      expect(isAsked('wsl-elsewhere'), isTrue);
      expect(isAsked('wsl-no-user'), isFalse);
      expect(canPress(tester, 'wsl-other-account'), isTrue);
      expect(isAsked('setup-look-again'), isTrue);
      expect(isAsked('wsl-new-one'), isFalse, reason: 'none is set up for root');
      await tap(tester, 'wsl-other-account');
      expect(isAsked('wsl-elsewhere'), isTrue, reason: 'the question was left');
      expect(isAsked('wsl-no-user'), isFalse);
    });

    // Harm: a look that failed is taken for a distribution without another Porelo.
    testWidgets('is not gone on with where it does not say so', (tester) async {
      await show(tester, {name: DistributionStandIn(porelo: true, setUp: null)});
      await tap(tester, 'wizard-next');
      expect(find.textContaining('did not say whether Porelo is set up'), findsOneWidget);
      expect(isAsked('wizard-next'), isFalse);
      expect(isAsked('setup-look-again'), isTrue);
    });

    testWidgets('is gone on with where only its daemon does not run, or the person was told before', (tester) async {
      for (final (setUp, told) in [
        ('set up', <String>{}),
        ('installed', {name}),
      ]) {
        await show(tester, {name: DistributionStandIn(porelo: true, setUp: setUp)}, told: told);
        await tap(tester, 'wizard-next');
        expect(isAsked('setup-agent porelo-agent-pi'), isTrue, reason: setUp);
        await tap(tester, 'wizard-leave');
      }
    });

    // Harm: a person who left at the question gets a second Porelo by going on with what they left.
    testWidgets('is asked about again where the setup was left at the question, and not where it went past it', (
      tester,
    ) async {
      for (final (step, asks) in [(AddStep.vm, true), (AddStep.gets, false)]) {
        await show(
          tester,
          {name: DistributionStandIn(porelo: true)},
          left: {'place': 'here', 'name': 'Porelo', 'distribution': name, 'step': step.name},
        );
        expect((isAsked('wsl-elsewhere'), isAsked('setup-agent porelo-agent-pi')), (asks, !asks), reason: step.name);
        await tap(tester, 'wizard-leave');
      }
    });
  });
}
