import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/support/world.dart';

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
    double width = 1280,
  }) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final starting = StartWork();
    addTearDown(starting.dispose);
    final project = Project.from(const <String, dynamic>{
      'name': defaultProject,
      'file': '/home/me/.local/state/porelo/default/project.yml',
      'repositories': <Map<String, dynamic>>[
        <String, dynamic>{'name': 'shop', 'own': false, 'upstream': '/home/me/shop'},
      ],
    });
    machine.theProjectsItHas = <Project>[project];
    await starting.open(
      machine,
      project,
      repository: 'shop',
      checkout: fromACheckout ? const CheckoutHere(branch: 'main', origin: '', path: '/home/me/shop') : null,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StartWorkDialog(
            starting: starting,
            onStart: () => true,
            onKeep: () {},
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

  Finder onStep(String title) => find.textContaining(RegExp('^Step [1-4] of 4 — $title\$'));

  testWidgets('a start from a checkout here that holds subtrees shows them first', (tester) async {
    machine.sources.hold('shop', lib('lib'));
    await open(tester);
    expect(onStep('Repositories'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtree lib')), findsOneWidget);
  });

  testWidgets('a start from a checkout without one opens on the task, as before', (tester) async {
    await open(tester);
    expect(onStep('The task'), findsOneWidget);
  });

  // Harm: the checkout of another computer is read and changed as if it were this one's.
  testWidgets('a checkout of another machine is not read for subtrees', (tester) async {
    machine.sources.hold('shop', lib('lib'));
    await open(tester, checkoutsHere: false);
    expect(machine.sources.asked, isEmpty);
    expect(find.byKey(const ValueKey<String>('subtree lib')), findsNothing);
  });

  testWidgets('the rows fit a narrow window and name a deep directory whole', (tester) async {
    const deep = 'vendor/third-party/a-directory-with-a-long-name/and-one-below-it/lib';
    machine.sources
      ..hold('shop', lib(deep))
      ..hold('shop', lib('kept', from: 'kept'))
      ..holdASubmodule('shop', 'docs/theme');
    await open(tester, width: 390);
    expect(tester.takeException(), isNull);
    expect(find.text(deep), findsOneWidget);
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
}
