import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/ui/gate_view.dart';

/// Forwarding offers the repository's branches, the default first and chosen, and a new branch is
/// checked before anything is sent.
void main() {
  void desktop(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }

  /// Opens the dialog; the answer is read once it closed.
  Future<String? Function()> ask(
    WidgetTester tester, {
    List<String> branches = const <String>[],
    String? defaultBranch,
    String initialBranch = '',
    String branchSource = '',
    WorkTarget? target = const WorkTarget(kind: WorkTarget.forge, address: 'https://forge.example.org/acme/shop.git'),
    String? refused,
  }) async {
    desktop(tester);
    String? answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await askWhichBranch(
              context,
              subject: 'Round to the nearest penny',
              branches: branches,
              defaultBranch: defaultBranch,
              initialBranch: initialBranch,
              branchSource: branchSource,
              target: target,
              refused: refused,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    return () => answer;
  }

  testWidgets('the default branch is offered first and chosen', (tester) async {
    desktop(tester);
    String? answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await askWhichBranch(
              context,
              subject: 'Round',
              branches: const <String>['dev', 'main'],
              defaultBranch: 'main',
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.text('main (its default branch)'), findsOneWidget);
    expect(find.byKey(const Key('forward-new-branch')), findsNothing);
    await tester.tap(find.text('Forward it'));
    await settle(tester);
    expect(answer, 'main');
  });

  testWidgets('where no forge said the branches, one is typed, and a name git refuses is not sent', (tester) async {
    await ask(tester);
    await tester.enterText(find.byKey(const Key('forward-new-branch')), 'Round to the nearest penny');
    await settle(tester);
    expect(find.text('A branch name has no spaces.'), findsOneWidget);
    await tester.tap(find.text('Forward it'));
    await settle(tester);
    expect(find.byKey(const Key('forward-new-branch')), findsOneWidget, reason: 'still open, nothing sent');
  });

  // Harm: a prefilled branch absent from the forge is replaced by its default at submission, or a branch the person
  // typed over it is not the one sent.
  testWidgets('a prefilled unlisted branch is sent as shown, or as typed over it', (tester) async {
    final answer = await ask(
      tester,
      branches: ['dev', 'main'],
      defaultBranch: 'main',
      initialBranch: 'porelo/sluice',
      branchSource: "this task's branch",
    );
    final field = find.byKey(const Key('forward-new-branch'));
    expect(tester.widget<TextField>(field).controller!.text, 'porelo/sluice');
    await tester.enterText(field, 'replacement');
    await settle(tester);
    await tester.tap(find.text('Forward it'));
    await settle(tester);
    expect(answer(), 'replacement');
  });

  // Harm: the forge's default is sent despite a different existing task branch being shown.
  testWidgets('a prefilled existing branch is sent, not the default', (tester) async {
    final answer = await ask(
      tester,
      branches: ['dev', 'main'],
      defaultBranch: 'main',
      initialBranch: 'dev',
      branchSource: 'last used for this task',
    );
    await tester.tap(find.text('Forward it'));
    await settle(tester);
    expect(answer(), 'dev');
  });

  const checkout = WorkTarget(kind: WorkTarget.checkout, address: '/home/me/shop', branch: 'porelo/round');

  // Harm: the person is asked for a branch of a forge the work does not go to, or reads that it was pushed.
  testWidgets('work for a checkout names its path and branch, asks for none and says it is not pushed', (tester) async {
    final answer = await ask(tester, target: checkout);
    expect(find.text('Put it into the checkout'), findsOneWidget);
    expect(
      find.text('Into the checkout /home/me/shop as porelo/round. Nothing is pushed: you push it from there.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(const Key('forward-branch')), findsNothing);
    expect(find.textContaining('upstream'), findsNothing);
    await tester.tap(find.text('Put it there'));
    await settle(tester);
    expect(answer(), '');
  });

  testWidgets('after a refused branch another is asked for, and an empty one is not sent', (tester) async {
    final answer = await ask(tester, target: checkout, refused: 'porelo/round');
    expect(find.textContaining('porelo/round was not written there'), findsOneWidget);
    await tester.tap(find.text('Put it there'));
    await settle(tester);
    expect(find.byKey(const Key('forward-new-branch')), findsOneWidget, reason: 'still open, nothing sent');
    await tester.enterText(find.byKey(const Key('forward-new-branch')), 'porelo/round-2');
    await settle(tester);
    await tester.tap(find.text('Put it there'));
    await settle(tester);
    expect(answer(), 'porelo/round-2');
  });

  testWidgets('work for a forge names its address, and an offline project says nothing leaves', (tester) async {
    await ask(tester);
    expect(find.text('Forward it upstream'), findsOneWidget);
    expect(find.textContaining('forge.example.org/acme/shop'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    await ask(tester, target: null);
    expect(find.textContaining('nothing leaves the machine'), findsOneWidget);
  });

  test('what git takes and refuses as a branch name', () {
    for (final good in <String>['main', 'fix-rounding', 'feature/x.y', 'release-1.2']) {
      expect(whyNotABranch(good), isNull, reason: good);
    }
    for (final bad in <String>['a b', 'a..b', '-x', 'x/', 'x.lock', 'a:b', 'x.', 'a/.b', 'a@{b', 'a//b']) {
      expect(whyNotABranch(bad), isNotNull, reason: bad);
    }
  });
}
