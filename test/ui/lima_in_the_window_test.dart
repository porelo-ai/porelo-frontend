// Lima runs on a Mac alone, and these run its lines through a POSIX shell.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show Backend, Disconnected, NotNow;
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart' show Reachability;
import 'package:porelo_frontend/src/app/lima.dart' show Lima;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/other_account.dart';
import 'package:porelo_frontend/src/app/run_here.dart' show WorkspaceRefused;
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart' show AddMachineWizard;

import '../features/support/explanations.dart';
import '../features/support/world.dart';
import '../support/lima.dart';
import '../support/lima_stand_in.dart';

void main() {
  late FakeLima mac;
  setUp(() {
    final before = desk;
    desk = MacDesk({...Platform.environment, 'HOME': '/Users/alice', 'XDG_CACHE_HOME': '/Users/alice/.cache'});
    addTearDown(() => desk = before);
    mac = FakeLima()
      ..vms = {'default': 'Running', 'work': 'Running', 'lab': 'Stopped'}
      ..withPorelo = {'default', 'work'};
    World.lima = mac.lima;
    addTearDown(() => World.lima = null);
  });

  /// The page of the VM that is this computer, whose daemon went away after [change].
  Future<void> withoutDaemon(WidgetTester tester, void Function() change) async {
    await World.startBackend([]);
    await World.startApp(tester);
    change();
    World.daemonIsMissing = true;
    addTearDown(() => World.daemonIsMissing = false);
    World.backend.absent = const Disconnected('Nothing answers.');
    await World.machines.watching(World.machines.all.first)!.connect(onItsOwn: true);
    World.shell.openMachine(World.machines.all.first);
    await World.settle(tester);
  }

  String? pageWords(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('machine-signal-words'))).data;

  // Harm: a person who made the VM anew is told to start a daemon that was never there, and has no way to one.
  testWidgets('a kept VM without a Porelo says so and offers to set it up', (tester) async {
    await withoutDaemon(tester, () => mac.withPorelo = {});
    expect(pageWords(tester), 'Porelo is not installed in it.');
    expect(find.text('Set it up in a Lima VM…'), findsOneWidget);
  });

  // Harm: the same where the packages are there and nobody set Porelo up.
  testWidgets('a kept VM whose Porelo was never set up says so and offers to set it up', (tester) async {
    await withoutDaemon(tester, () => mac.neverSetUp = {'default'});
    expect(
      pageWords(tester),
      'Porelo is installed, and its daemon does not answer. Setting it up as its user starts it.',
    );
    expect(find.text('Set it up in a Lima VM…'), findsOneWidget);
  });

  // Harm: a daemon that merely stopped, or a VM that did not say, is offered to be set up over the Porelo that is there.
  testWidgets('a kept VM that was set up, or could not be asked, names the line that starts it', (tester) async {
    await withoutDaemon(tester, () {});
    for (final silent in [
      <String>{},
      {'default'},
    ]) {
      mac.silent = silent;
      await World.machines.watching(World.machines.all.first)!.connect(onItsOwn: true);
      await World.settle(tester);
      expect(pageWords(tester), contains('systemctl --user start porelod'));
      expect(find.text('Set it up in a Lima VM…'), findsNothing);
    }
  });

  // Harm: a person who set Porelo up in the VM by hand stays on a page that offers it, which has no button to try again;
  // or the VM is asked over and over in between the tries.
  testWidgets('a kept VM set up by hand answers on its page with nothing pressed', (tester) async {
    await withoutDaemon(tester, () => mac.neverSetUp = {'default'});
    expect(find.text('Set it up in a Lima VM…'), findsOneWidget);
    int asked() => mac.insideOf('default').where((each) => each.last == Lima.whetherSetUp).length;
    final (questions, tries) = (asked(), World.forwardsAsked.length);
    for (var second = 0; second < 20; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(World.forwardsAsked.length, greaterThan(tries));
    expect(asked() - questions, World.forwardsAsked.length - tries, reason: 'one question for each try');

    mac.neverSetUp = {};
    World.daemonIsMissing = false;
    World.backend.absent = null;
    for (var second = 0; second < 20; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await World.settle(tester);
    expect(World.machines.watching(World.machines.all.first)!.reachability, Reachability.connected);
    expect(find.text('Not answering'), findsNothing);
    expect(find.text('Set it up in a Lima VM…'), findsNothing);
  });

  // Harm: the VM is on the list already, so it cannot be set up at all, or it stands there twice.
  testWidgets('the button sets Porelo up in that very VM, whose page answers again', (tester) async {
    final home = Directory.systemTemp.createTempSync('porelo-lima-');
    addTearDown(() => home.deleteSync(recursive: true));
    final standIn = LimaStandIn(home.path)
      ..status['other'] = 'Running'
      ..status['default'] = 'Running'
      ..porelo = true
      ..isSetUp = true;
    World.lima = standIn.lima;
    await withoutDaemon(tester, () => standIn.porelo = standIn.isSetUp = false);
    final before = [...World.machines.all];
    expect(before.first.vm, 'default');
    await tester.tap(find.text('Set it up in a Lima VM…'));
    await World.settle(tester);
    expect(find.byKey(const Key('setup-agent porelo-agent-claude')), findsOneWidget, reason: 'it goes on in that VM');
    // The person set Porelo up in it meanwhile, so it is only taken.
    standIn.porelo = standIn.isSetUp = true;
    World.backend.absent = null;
    World.daemonIsMissing = false;
    await World.tapInView(tester, 'wizard-back');
    await World.tapInView(tester, 'wizard-next');
    await World.tapInView(tester, 'wizard-add');
    expect(find.byType(AlertDialog), findsNothing);
    expect(World.machines.all, before);
    expect(World.machines.watching(before.first)!.reachability, Reachability.connected);
    expect(find.text('Not answering'), findsNothing);
  });

  // Harm: Lima fails once, and the page says that this Mac has no Porelo and offers to make a second VM.
  testWidgets('a look for the VMs that failed is said with its reason, and Try again looks anew', (tester) async {
    await World.startBackend([]);
    World.backend.absent = const Disconnected('Nothing answers here.');
    mac.listAnswer = ranWith(1, '', 'level=fatal msg="no such folder"');
    await World.startApp(tester, poreloInstalled: false);
    World.shell.openMachine(World.machines.all.first);
    await World.settle(tester);
    final words = tester.widget<Text>(find.byKey(const Key('machine-signal-words'))).data;
    expect(words, contains('no such folder'));
    expect(find.text('This computer has no Porelo'), findsNothing);
    mac
      ..listAnswer = null
      ..vms = {};
    await tester.tap(find.text('Try again'));
    await World.settle(tester);
    expect(find.text('This computer has no Porelo'), findsOneWidget);
  });

  // Harm: another program on the Mac that answers in the VM's place is trusted without the person's yes.
  testWidgets('another key is taken only by the button that says so', (tester) async {
    await World.startBackend([]);
    World.backend.absent = const NotNow('default answers with another host key.', anotherKey: true);
    await World.startApp(tester);
    World.shell.openMachine(World.machines.all.first);
    await World.settle(tester);
    mac.answersWith = FakeLima.otherKey;

    Future<void> answer(String button) async {
      await tester.tap(find.text('Look at the new key…'));
      await World.settle(tester);
      await tester.tap(find.byKey(Key(button)));
      await World.settle(tester);
    }

    await answer('host-key-refuse');
    expect(World.machines.all.first.hostKey, FakeLima.key);
    await answer('host-key-accept');
    expect(World.machines.all.first.hostKey, FakeLima.otherKey);
  });

  /// This Mac with Porelo in [vms], set up in none of them in Lima's own account, and in `journey` of each where
  /// [there]; answers what was asked of another account.
  Future<List<String>> elsewhere(WidgetTester tester, {Set<String> vms = const {'work'}, bool there = true}) async {
    mac
      ..vms = {for (final each in vms) each: 'Running'}
      ..withPorelo = vms
      ..neverSetUp = vms;
    final asked = <String>[];
    World.inOtherAccount = (account, command) {
      asked.add(account);
      if (command.last == Lima.whetherSetUp) return there ? 'set up' : 'installed';
      return command.contains(OtherAccount.letInScript) ? 'added' : 'out';
    };
    addTearDown(() => World.inOtherAccount = (_, _) => '');
    await World.startBackend([]);
    final runtime = Backend.runtimeDirectory;
    Backend.runtimeDirectory = null;
    addTearDown(() => Backend.runtimeDirectory = runtime);
    World.backend.absent = const Disconnected('Nothing answers here.');
    await World.startApp(tester, poreloInstalled: false);
    await World.settle(tester);
    await closeTheExplanations(tester);
    World.shell.openMachine(World.machines.all.first);
    await World.settle(tester);
    return asked;
  }

  // Harm: a second, empty Porelo is set up beside the person's own, whose tasks and sign-ins seem lost.
  testWidgets('a Porelo in another account is named, and used after the yes, which alone has it looked at', (
    tester,
  ) async {
    final asked = await elsewhere(tester);
    expect(pageWords(tester), allOf(contains('the Lima VM work'), contains('the account alice')));
    expect(find.byTooltip('Not set up'), findsOneWidget);
    await tester.tap(find.byKey(const Key('signal.account')));
    await World.settle(tester);
    expect(find.text('journey'), findsOneWidget, reason: 'one alone is chosen');
    expect(asked, isEmpty);
    World.backend.absent = null;
    await tester.tap(find.byKey(const Key('account-yes')));
    await World.settle(tester);
    expect(find.byKey(const Key('other-account-dialog')), findsNothing);
    final kept = World.machines.all.single;
    expect((kept.vm, kept.account, kept.isHere), ('work', 'journey', true));
    expect(asked.toSet(), {'journey'});
    expect((await World.settings.machines()).single.account, 'journey');
  });

  testWidgets('an account without a Porelo is refused, and the dialog stays for another one', (tester) async {
    mac.accounts = [...mac.accounts, 'bob:x:1001:1001::/home/bob:/bin/sh'];
    await elsewhere(tester, there: false);
    await tester.tap(find.byKey(const Key('signal.account')));
    await World.settle(tester);
    expect(tester.widget<FilledButton>(find.byKey(const Key('account-yes'))).onPressed, isNull, reason: 'none chosen');
    await tester.tap(find.byKey(const Key('account-name')));
    await World.settle(tester);
    await tester.tap(find.text('bob').last);
    await World.settle(tester);
    World.backend.absent = null;
    await tester.tap(find.byKey(const Key('account-yes')));
    await World.settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('account-refused'))).data,
      'Porelo is not set up in the account bob of work. Nothing was changed.',
    );
    expect(World.machines.porelosElsewhere, isNotEmpty);
  });

  testWidgets('without another account only a new Porelo is offered', (tester) async {
    mac.accounts = [];
    await elsewhere(tester);
    await tester.tap(find.byKey(const Key('signal.account')));
    await World.settle(tester);
    expect(find.byKey(const Key('no-other-account')), findsOneWidget);
    expect(find.byKey(const Key('account-yes')), findsNothing);
    await tester.tap(find.byKey(const Key('account-new')));
    await World.settle(tester);
    expect(find.byType(AddMachineWizard), findsOneWidget);
  });

  testWidgets('of several such VMs the one is chosen whose account is used', (tester) async {
    await elsewhere(tester, vms: {'one', 'two'});
    await tester.tap(find.byKey(const Key('signal.account')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('account-vm')));
    await World.settle(tester);
    await tester.tap(find.text('two').last);
    await World.settle(tester);
    World.backend.absent = null;
    await tester.tap(find.byKey(const Key('account-yes')));
    await World.settle(tester);
    expect(World.machines.all.single.vm, 'two');
  });

  // Harm: this computer's entry cannot be forgotten, so a person whose account is gone never gets to their Porelo.
  testWidgets('an account that lets nobody in any more gives way to another one, on the same entry', (tester) async {
    mac.accounts = [...mac.accounts, 'bob:x:1001:1001::/home/bob:/bin/sh'];
    await elsewhere(tester);
    World.backend.absent = null;
    final first = await World.machines.useAccount(vm: 'work', account: 'journey');
    World.backend.absent = const NotNow('It does not let this window in.', otherAccount: true);
    await World.machines.watching(first)!.connect(onItsOwn: true);
    World.shell.openMachine(first);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('signal.account')));
    await World.settle(tester);
    World.backend.absent = null;
    await tester.tap(find.byKey(const Key('account-name')));
    await World.settle(tester);
    await tester.tap(find.text('bob').last);
    await World.settle(tester);
    World.backend.absent = null;
    await tester.tap(find.byKey(const Key('account-yes')));
    await World.settle(tester);
    expect((World.machines.all.single.name, World.machines.all.single.account), (first.name, 'bob'));
    // An entry that changed meanwhile is never replaced.
    await expectLater(
      World.machines.useAccount(vm: 'work', account: 'journey', instead: first),
      throwsA(isA<WorkspaceRefused>()),
    );
  });

  // Harm: a new Porelo is set up, and this window goes on asking for the account that is gone.
  testWidgets('a new Porelo set up for such an entry takes its place', (tester) async {
    await elsewhere(tester);
    World.backend.absent = null;
    final first = await World.machines.useAccount(vm: 'work', account: 'journey');
    mac.accounts = [];
    World.backend.absent = const NotNow('It does not let this window in.', otherAccount: true);
    await World.machines.watching(first)!.connect(onItsOwn: true);
    World.shell.openMachine(first);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('signal.account')));
    await World.settle(tester);
    // Harm: what runs there runs in another VM that took the place of the one whose key is kept.
    expect((World.machines.tunnels as FakeTunnels).ranOverLima, contains(Lima.accountsQuestion.join(' ')));
    await tester.tap(find.byKey(const Key('account-new')));
    await World.settle(tester);
    final wizard = tester.element(find.byType(AddMachineWizard));
    World.backend.absent = null;
    Navigator.of(wizard).pop(Machine.lima(name: 'work', vm: 'work', hostKey: FakeLima.key));
    await World.settle(tester);
    expect((World.machines.all.single.name, World.machines.all.single.account), ('work', ''));
    expect(World.machines.watching(World.machines.all.single)!.reachability, Reachability.connected);
  });
}
