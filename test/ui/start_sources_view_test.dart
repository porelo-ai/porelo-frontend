import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_sources.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_parts.dart';
import 'package:porelo_frontend/src/ui/start_sources_view.dart';

import '../features/support/world.dart';
import '../support/forge_accounts.dart';
import '../support/real_letters.dart';
import '../support/sent_semantics.dart';

void main() {
  late StartWork starting;
  late StartSources sources;
  late FakeBackend machine;

  Future<void> open(
    WidgetTester tester, {
    required bool thisComputer,
    double width = 800,
    double aside = 0,
    List<ReachedRepository> reached = const <ReachedRepository>[],
  }) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    machine = FakeBackend(const <Task>[])..sources.reached = reached;
    starting = StartWork();
    sources = StartSources(machine);
    addTearDown(starting.dispose);
    addTearDown(sources.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    await starting.chooseWay(StartWay.myForges);
    starting.putIn(const ChosenSource('https://me:secret@forge.example.org/me/api.git'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: aside),
            child: ListenableBuilder(
              listenable: starting,
              builder: (_, _) => StartSourcesPanel(
                starting: starting,
                sources: sources,
                machine: 'saturn',
                thisComputer: thisComputer,
              ),
            ),
          ),
        ),
      ),
    );
    await World.settle(tester);
  }

  // Harm: a folder of this computer is named to another machine, which makes the checkout somewhere else or nowhere.
  testWidgets('the folder a checkout is made in is chosen among the machine\'s own, wherever it stands', (
    tester,
  ) async {
    for (final thisComputer in const <bool>[true, false]) {
      await open(tester, thisComputer: thisComputer);
      machine.sources.putAFolder('/home/me/work');
      await tester.tap(find.text('Choose folder'));
      await World.settle(tester);
      await tester.tap(find.byKey(const ValueKey<String>('folder /home/me/work')));
      await World.settle(tester);
      await tester.tap(find.byKey(const Key('folder-use')));
      await World.settle(tester);
      expect(starting.checkoutFolder, '/home/me/work');
      expect(find.text('/home/me/work'), findsOneWidget);
    }
  });

  // Harm: a person with a screen reader cannot tell which repository a box takes into the work.
  testWidgets('the box of each repository is sent with its name', (tester) async {
    await open(tester, thisComputer: false);
    expect(find.byType(Checkbox), findsWidgets);
    expect(tester.namelessButtons, isEmpty);
  });

  // Harm: a branch nobody could read passes as known, or a forge that does not answer once keeps the work from starting.
  testWidgets('a default branch that could not be read is said, holds nothing and is read again', (tester) async {
    const address = 'https://forge.example.org/me/web.git';
    await open(tester, thisComputer: false);
    final served = machine.sources;
    served.failing['RepositoryBranches'] = const DaemonRefusal('Failed', {'message': 'the forge did not answer.'});
    starting.putIn(const ChosenSource(address));
    await World.settle(tester);
    expect(find.text('Not read'), findsWidgets);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey<String>('start-source-branch-said $address'))).data,
      contains('could not be read: the forge did not answer. '),
    );
    expect(starting.repositoryProblem, isNull);
    served.failing.clear();
    served.defaults[address] = 'trunk';
    await tester.tap(find.byKey(const ValueKey<String>('start-source-branch $address')));
    await World.settle(tester);
    expect(find.byKey(const ValueKey<String>('start-source-branch-said $address')), findsNothing);
    expect(find.text('trunk'), findsWidgets);
  });

  // Harm: somebody working with the keyboard loses their place with every repository they choose.
  for (final width in const <double>[1280, 390]) {
    testWidgets('at $width wide, a row chosen with the keyboard keeps the keyboard', (tester) async {
      await open(
        tester,
        thisComputer: false,
        width: width,
        reached: const <ReachedRepository>[
          ReachedRepository(
            instance: 'https://github.com/',
            adapter: 'github',
            fullName: 'acme/web',
            https: 'https://github.com/acme/web.git',
            ssh: 'git@github.com:acme/web.git',
            defaultBranch: 'main',
            private: true,
            push: true,
          ),
        ],
      );
      final box = find.byType(Checkbox).last;
      FocusNode focus() => Focus.of(tester.element(find.descendant(of: box, matching: find.byType(CustomPaint)).first));
      final node = focus()..requestFocus();
      await tester.pump();
      final before = starting.sources.length;

      for (final chosen in const <int>[1, 0]) {
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await World.settle(tester);
        expect(starting.sources.length, before + chosen);
        expect(focus(), same(node));
        expect(node.hasPrimaryFocus, isTrue);
      }
    });
  }

  // Harm: a token in an address is shown to whoever looks at the screen.
  testWidgets('no row shows what an address carries beside it', (tester) async {
    await open(tester, thisComputer: false);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.textContaining('forge.example.org/me/api.git'), findsWidgets);
  });

  testWidgets('the step fits a narrow window with several long names', (tester) async {
    await open(tester, thisComputer: true, width: 390);
    for (var at = 0; at < 3; at++) {
      starting.putIn(
        ChosenSource(
          'https://forge.example.org/an-organization-with-a-long-name/a-repository-with-quite-a-long-name-$at.git',
          branch: 'feature/a-branch-whose-name-does-not-fit-on-a-narrow-window-either',
        ),
      );
    }
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    final last = find.textContaining('a-repository-with-quite-a-long-name-2.git');
    await tester.scrollUntilVisible(
      last,
      100,
      scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
    );
    expect(last, findsOneWidget);
  });

  // Harm: on a narrow window the list of machines or branches opens beside the screen, where nothing can be chosen.
  testWidgets('a list opens whole on a narrow window, wherever its field stands', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final at in const <double>[0, 150, 300]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.only(left: at, top: 100),
              child: DropDown(
                key: ValueKey<double>(at),
                field: (_, toggle, {required open}) => TextButton(onPressed: toggle, child: const Text('open')),
                list: (_, _) => const SizedBox(key: Key('list'), height: 100),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      final list = tester.getRect(find.byKey(const Key('list')));
      expect(list.left, greaterThanOrEqualTo(0));
      expect(list.right, lessThanOrEqualTo(390));
    }
  });

  // Harm: one branch is read on the screen and another one is sent.
  test('a branch is shown as it is sent, whatever its name looks like', () {
    expect(branchShown(const ChosenSource('api', branch: 'me@work:wip'), null), 'me@work:wip');
  });

  group('from my forges, on a narrow window', () {
    setUpAll(loadRealLetters);

    /// The step at 390 wide, with the room the start's dialog leaves it there.
    Future<void> narrow(WidgetTester tester) => open(
      tester,
      thisComputer: false,
      width: 390,
      aside: 40,
      reached: [
        reachedAt('github.com', 'acme/payments-settlement-api'),
        reachedAt('forge.example.org', 'acme/payments-settlement-web'),
      ],
    );

    bool whole(WidgetTester tester, Finder words) => !tester
        .renderObject<RenderParagraph>(find.descendant(of: words, matching: find.byType(RichText)))
        .didExceedMaxLines;

    // Harm: a person cannot read which repository they chose, and starts work in another.
    testWidgets('a chosen repository keeps its name on one line, its branch beside nothing it covers', (tester) async {
      await narrow(tester);
      final name = find.text('payments-settlement-api');
      final before = tester.getSize(name).height;
      starting.putIn(const ChosenSource('https://github.com/acme/payments-settlement-api.git'));
      await World.settle(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(name).height, before, reason: 'the name stands as it did before it was chosen');
      final branch = find.byKey(
        const ValueKey<String>('start-source-branch https://github.com/acme/payments-settlement-api.git'),
      );
      expect(tester.getRect(branch).overlaps(tester.getRect(name)), isFalse);
      expect(tester.getRect(branch).right, lessThanOrEqualTo(350));
    });

    // Harm: a person does not see what the field searches, or which forges it leaves out.
    testWidgets('what to search and the forges searched are both readable', (tester) async {
      await narrow(tester);
      final hint = find.text('Search the repositories of my forges');
      final searched = find.byKey(const Key('start-forges-searched'));
      expect(whole(tester, hint), isTrue, reason: 'the hint is cut');
      expect(whole(tester, searched), isTrue, reason: 'the forges are cut');
      expect(tester.getRect(hint).overlaps(tester.getRect(searched)), isFalse);
    });
  });
}
