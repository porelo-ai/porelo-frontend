import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/support/world.dart';
import '../support/said.dart';

void main() {
  late FakeBackend machine;

  Subtree lib(String directory, {String from = 'remote', String? branch = 'main', bool? moved = true}) => Subtree(
    directory: directory,
    address: 'https://example.org/a-group-with-a-long-name/another-group-below-it/lib.git',
    addressFrom: from,
    remote: 'lib',
    branch: branch,
    split: 'c1',
    squashed: true,
    moved: moved,
  );

  Future<StartWork> open(
    WidgetTester tester, {
    bool checkoutsHere = true,
    bool fromACheckout = true,
    bool online = false,
    double width = 1280,
  }) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final starting = StartWork();
    addTearDown(starting.dispose);
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': defaultProject,
        'file': '/home/me/.local/state/porelo/default/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'shop', 'own': false, 'upstream': '/home/me/shop'},
        ],
      }),
    );
    machine.theProjectsItHas = <Project>[project];
    await starting.open(machine, project, repository: 'shop');
    if (fromACheckout) {
      starting.takeInDefault(
        project,
        'shop',
        checkout: const CheckoutHere(branch: 'main', origin: '', path: '/home/me/shop', repository: 'shop'),
      );
      if (online) {
        machine
          ..inDefault = const <DefaultRepository>[
            DefaultRepository(name: 'shop', upstream: '/home/me/shop', checkout: '/home/me/shop', source: 'CHECKOUT'),
          ]
          ..sources.putACheckout('/home/me/shop', branch: 'main', origin: 'https://forge.example.org/acme/shop.git');
        starting.online = true;
        await starting.askAgain();
      }
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StartWorkDialog(
            starting: starting,
            onStart: () => true,
            machine: 'saturn',
            checkoutsHere: checkoutsHere,
          ),
        ),
      ),
    );
    await World.settle(tester);
    return starting;
  }

  setUp(() => machine = FakeBackend(const <Task>[]));

  /// Opens a start from a repository worked on before, and goes to the task, whose card names its checkout.
  Future<void> openOnTheTask(WidgetTester tester, {double width = 1280}) async {
    await open(tester, fromACheckout: false, width: width);
    await World.toStartStep(tester, StartPage.task);
  }

  final movedLine = find.byWidgetPredicate(
    (each) => each.key is ValueKey<String> && (each.key! as ValueKey<String>).value.startsWith('subtree-moved '),
  );

  testWidgets('a start from a checkout here that holds subtrees shows them first', (tester) async {
    machine.sources.hold('shop', lib('lib'));
    await open(tester);
    expect(World.startStepShown(tester), 'Repositories');
    expect(find.byKey(const ValueKey<String>('subtree lib')), findsOneWidget);
  });

  // Harm: the checkout of another computer is read and changed as if it were this one's.
  testWidgets('a checkout of another machine is not read for subtrees', (tester) async {
    machine.sources.hold('shop', lib('lib'));
    await open(tester, checkoutsHere: false);
    expect(machine.sources.asked, isEmpty);
    expect(find.byKey(const ValueKey<String>('subtree lib')), findsNothing);
  });

  // Harm: online work of a server's checkout reaches a subtree's repository at an address nobody confirmed.
  testWidgets('an online start from a checkout on a server shows its subtrees and waits for their addresses', (
    tester,
  ) async {
    machine.sources.hold('shop', lib('lib'));
    final starting = await open(tester, checkoutsHere: false, online: true);
    expect(find.byKey(const ValueKey<String>('subtree lib')), findsOneWidget);
    expect(starting.ready, isFalse);
    expect(starting.subtreesProblem?.call(), isNotNull);
  });

  testWidgets('the rows fit a narrow window and name a deep directory whole', (tester) async {
    const deep = 'vendor/third-party/a-directory-with-a-long-name/and-one-below-it/lib';
    machine.sources
      ..hold('shop', lib(deep))
      ..hold('shop', lib('kept', from: 'kept'))
      ..holdASubmodule('shop', 'docs/theme');
    await open(tester, width: 390);
    expect(tester.takeException(), isNull);
    expect(find.text('$deep/'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtree-pull kept')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtree-pull $deep')), findsNothing);
  });

  testWidgets('the form lets go of the checkout when it is left', (tester) async {
    machine.sources.hold('shop', lib('lib'));
    final starting = await open(tester);
    expect(starting.subtreesProblem, isNotNull);
    await tester.pumpWidget(const SizedBox());
    expect(starting.subtreesProblem, isNull);
    starting.dropTheAnswer();
    expect(tester.takeException(), isNull);
  });

  group('the task of a start from one worked on before', () {
    // Harm: work starts on an old copy although its source has newer commits.
    testWidgets('names a directory whose source moved on and brings it current there, once', (tester) async {
      machine.sources
        ..hold('shop', lib('lib', from: 'kept'))
        ..hold('shop', lib('tools', from: 'kept', moved: false))
        ..held['PullSubtrees'] = Completer<void>();
      await openOnTheTask(tester);
      expect(movedLine, findsOneWidget);
      expect(find.text('lib/'), findsOneWidget);
      final press = find.byKey(const ValueKey<String>('subtree-pull lib'));
      await tester.ensureVisible(press);
      await tester.tap(press);
      await World.settle(tester);
      expect(tester.widget<OutlinedButton>(press).onPressed, isNull);
      await tester.tap(press, warnIfMissed: false);
      machine.sources.held['PullSubtrees']!.complete();
      await World.settle(tester);
      expect(machine.sources.asked.where((each) => each.startsWith('PullSubtrees')), <String>['PullSubtrees shop lib']);
      expect(movedLine, findsNothing);
    });

    testWidgets('says nothing of a directory that is current or could not be checked', (tester) async {
      machine.sources
        ..hold('shop', lib('lib', from: 'kept', moved: false))
        ..hold('shop', lib('tools', from: 'kept', moved: null));
      await openOnTheTask(tester);
      expect(find.byKey(const Key('start-chosen')), findsOneWidget);
      expect(movedLine, findsNothing);
    });

    // Harm: a pull that broke off takes its line away and reads as done.
    testWidgets('keeps the line of a pull that broke off, though its source cannot be asked after it', (tester) async {
      machine.sources.hold('shop', lib('lib', from: 'kept'));
      await openOnTheTask(tester);
      machine.sources
        ..failing['PullSubtrees'] = const Disconnected('the line broke')
        ..move('shop', 'lib', moved: null, why: 'no answer');
      final press = find.byKey(const ValueKey<String>('subtree-pull lib'));
      await tester.ensureVisible(press);
      await tester.tap(press);
      await World.settle(tester);
      expect(movedLine, findsOneWidget);
      expect(find.textContaining('The pull broke off'), findsOneWidget);
    });

    // Harm: two deep directories cannot be told apart.
    testWidgets('names a deep directory whole in a narrow window', (tester) async {
      final deep = '${'a-directory-with-a-long-name/' * 12}lib';
      machine.sources.hold('shop', lib(deep, from: 'kept'));
      await openOnTheTask(tester, width: 390);
      expect(tester.takeException(), isNull);
      expect(find.text('$deep/'), findsOneWidget);
      expect(find.byKey(ValueKey<String>('subtree-pull $deep')), findsOneWidget);
    });
  });
}
