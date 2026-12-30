import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart';
import 'package:porelo_frontend/src/ui/other_account_dialog.dart';

import '../features/support/world.dart';
import '../features/support/explanations.dart';
import '../support/wsl.dart';

/// The window on a Windows whose Porelo is set up in another account of a WSL distribution.
void main() {
  late Desk previous;
  late FakeWsl windows;
  setUp(() {
    previous = desk;
    desk = Desk.of('windows', const {'SystemRoot': r'D:\Windows'});
    windows = FakeWsl();
    World.wsl = windows.wsl;
    World.looksInWsl = true;
  });
  tearDown(() {
    desk = previous;
    World.wsl = null;
    World.looksInWsl = false;
    Machine.thisComputersDistribution = null;
    Machine.thisComputersAccount = '';
  });

  Future<void> start(WidgetTester tester) async {
    await World.startBackend([]);
    World.backend.absent = const Disconnected('Nothing answers here.');
    await World.startApp(tester, poreloInstalled: false);
    await World.settle(tester);
    await closeTheExplanations(tester);
    World.shell.openMachine(World.machines.all.first);
    await World.settle(tester);
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await World.settle(tester);
  }

  Future<void> choose(WidgetTester tester, String field, String choice) async {
    await press(tester, field);
    await tester.tap(find.text(choice).last);
    await World.settle(tester);
  }

  // Harm: a person whose Porelo runs in their own account sees none, as after a plain `wsl --import`.
  testWidgets('a Porelo in another account is named, and used after the yes, which alone has it looked at', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('Porelo is not set up in this account'), findsOneWidget);
    expect(find.textContaining('not set up in the account root'), findsOneWidget);
    await press(tester, 'signal.account');
    expect(find.text('journey'), findsOneWidget, reason: 'one alone is chosen');
    expect(windows.lookedInto.toSet(), {'root'});
    World.backend.absent = null;
    await press(tester, 'account-yes');
    expect(find.byKey(const Key('other-account-dialog')), findsNothing);
    final kept = World.machines.all.single;
    expect((kept.distribution, kept.account, kept.isHere), ('Ubuntu', 'journey', true));
    expect((await World.settings.machines()).single.account, 'journey');
  });

  testWidgets('of several such distributions the one is chosen whose account is used', (tester) async {
    windows.distributions = {'Ubuntu': true, 'Debian': true};
    await start(tester);
    await press(tester, 'signal.account');
    await choose(tester, 'account-vm', 'Debian');
    World.backend.absent = null;
    await press(tester, 'account-yes');
    expect(World.machines.all.single.distribution, 'Debian');
  });

  // Harm: the account chosen while adding a distribution is not looked at, or another one is.
  testWidgets('a distribution is added in the account chosen, which alone is looked at after the yes', (tester) async {
    windows
      ..distributions = {'Ubuntu': true, 'Debian': true}
      ..accounts = {'journey': 1000, 'bob': 1001}
      ..porelo = {'root': 'set up', 'journey': 'set up', 'bob': 'installed'};
    await start(tester);
    World.backend.absent = null;
    OtherAccountAnswer? answer;
    unawaited(
      askForTheOtherAccount(
        tester.element(find.byType(Scaffold).first),
        machines: World.machines,
        name: 'Mine',
        distribution: 'Debian',
      ).then((said) => answer = said),
    );
    await World.settle(tester);
    windows.inside.clear();
    await choose(tester, 'account-name', 'bob');
    expect(windows.lookedInto, isEmpty);
    await press(tester, 'account-yes');
    expect(find.byKey(const Key('account-refused')), findsOneWidget);
    expect(windows.lookedInto, ['bob']);
    await choose(tester, 'account-name', 'journey');
    await press(tester, 'account-yes');
    expect(windows.inside.map((each) => each.distribution).toSet(), {'Debian'});
    final machine = answer!.machine!;
    expect((machine.name, machine.distribution, machine.account), ('Mine', 'Debian', 'journey'));
    expect(World.machines.all.map((each) => each.distribution), ['Ubuntu', 'Debian']);
  });

  testWidgets('without another account only a new Porelo is offered', (tester) async {
    windows.accounts = {};
    await start(tester);
    await press(tester, 'signal.account');
    expect(find.byKey(const Key('no-other-account')), findsOneWidget);
    expect(find.byKey(const Key('account-yes')), findsNothing);
    await press(tester, 'account-new');
    expect(find.byType(AddMachineWizard), findsOneWidget);
  });

  // Harm: an entry this window kept before, or one whose account is gone, never gets to the person's Porelo.
  testWidgets('an entry already kept gets to the account from its own page', (tester) async {
    windows.accounts = {'journey': 1000, 'bob': 1001};
    windows.porelo['bob'] = 'set up';
    await start(tester);
    World.backend.absent = null;
    final first = await World.machines.useAccount(vm: 'Ubuntu', account: 'journey');
    World.backend.absent = const NotNow('Not set up here.', neverSetUp: true, otherAccount: true);
    await World.machines.watching(first)!.connect(onItsOwn: true);
    World.shell.openMachine(first);
    await World.settle(tester);
    expect(find.text('Porelo is not set up in this account'), findsOneWidget);
    expect(find.byKey(const Key('signal.wsl')), findsOneWidget);
    await press(tester, 'signal.account');
    await choose(tester, 'account-name', 'bob');
    World.backend.absent = null;
    await press(tester, 'account-yes');
    expect((World.machines.all.single.name, World.machines.all.single.account), (first.name, 'bob'));
  });
}
