import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/waiting_changes.dart';
import 'package:porelo_frontend/src/ui/project_forge_view.dart';

import '../features/support/world.dart';
import '../support/said.dart';

final _commit = 'a' * 40;

void main() {
  late FakeBackend vm;
  late FakeBackend here;

  setUp(() {
    vm = FakeBackend(const <Task>[])
      ..theProjectsItHas = <Project>[
        Project.from(said(contract.Project.fromJson, <String, dynamic>{'name': 'api'})),
      ]
      ..theGate = GateState(
        mirror: '',
        mode: 'gatekeeping',
        seededFrom: '',
        pending: <PendingPush>[
          PendingPush(
            name: 'plan',
            commit: _commit,
            subject: 'What the machine says',
            waiting: 'a minute',
            at: '',
            fetch: 'git fetch ssh://agent@vm/home/agent/api.git refs/porelo/incoming/plan:refs/remotes/porelo/plan',
          ),
        ],
      );
    vm.sources.defaults['https://forge.example.org/acme/api.git'] = 'main';
    here = FakeBackend(const <Task>[]);
  });

  Future<WaitingChanges> open(
    WidgetTester tester, {
    bool signs = true,
    bool overSsh = true,
    Size size = const Size(1280, 800),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final changes = WaitingChanges(
      waiting: vm,
      machineName: 'vm',
      reach: overSsh
          ? (login: 'me@vm', sshConfig: null, whyNot: null)
          : (login: null, sshConfig: null, whyNot: 'vm is not reached by ssh.'),
      here: () => (backend: signs ? here : null, whyNot: 'No Porelo answers on this computer.'),
      address: 'https://forge.example.org/acme/api.git',
      project: 'api',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) =>
                TextButton(onPressed: () => unawaited(showWaitingChanges(context, changes)), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await World.settle(tester);
    return changes;
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey<String>(key)));
    await tester.tap(find.byKey(ValueKey<String>(key)));
    await World.settle(tester);
  }

  bool canPress(WidgetTester tester, String key) =>
      tester.widget<TextButton>(find.byKey(ValueKey<String>(key))).onPressed != null;

  // Harm: the person leaves while their key waits, and never learns that the merge was pushed or refused.
  testWidgets('it stays open while the key is waited for, and says so', (tester) async {
    here.makeHeld = Completer<void>();
    await open(tester);
    expect(canPress(tester, 'merge-change plan'), isFalse, reason: 'nothing was read yet');
    await press(tester, 'review-change plan');
    await press(tester, 'merge-change plan');

    expect(find.textContaining('Your key waits'), findsOneWidget);
    expect(canPress(tester, 'binding-close'), isFalse);
    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await World.settle(tester);
    expect(find.byKey(const Key('project-forge-dialog')), findsOneWidget);

    here.makeHeld!.complete();
    await World.settle(tester);
    expect(find.textContaining('is cleared at vm’s gate'), findsOneWidget);
    await press(tester, 'binding-close');
    expect(find.byKey(const Key('project-forge-dialog')), findsNothing);
  });

  // Harm: a mode, a binary file or a hidden character is left out of what a person takes for the whole diff.
  testWidgets('every line of the diff is there, and what would hide is written out', (tester) async {
    final turned = String.fromCharCode(0x202e);
    here.mergeDiff =
        'diff --git a/run b/run\nold mode 100644\nnew mode 100755\n'
        'diff --git a/logo.png b/logo.png\nBinary files a/logo.png and b/logo.png differ\n'
        'diff --git a/x b/x\n@@ -0,0 +1 @@\n+\tsafe$turned\n';
    await open(tester);
    await press(tester, 'review-change plan');
    for (final line in <String>[
      'new mode 100755',
      'Binary files a/logo.png and b/logo.png differ',
      '+\tsafe\\u{202e}',
    ]) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
  });

  // Harm: a diff too long for one view ends somewhere, and the person signs what they could not reach.
  testWidgets('a long diff is reached to its last line', (tester) async {
    here.mergeDiff = '${[for (var line = 0; line < 5000; line++) '+line $line'].join('\n')}\n';
    await open(tester);
    await press(tester, 'review-change plan');
    final list = tester.widget<ListView>(
      find.descendant(of: find.byKey(const Key('change-diff plan')), matching: find.byType(ListView)),
    );
    expect(list.semanticChildCount, 5000);
    // The rows not built yet are only guessed at, so the end is reached in more than one step.
    for (var step = 0; step < 5; step++) {
      list.controller!.jumpTo(list.controller!.position.maxScrollExtent);
      await tester.pump();
    }
    expect(find.text('+line 4999'), findsOneWidget);
  });

  // Harm: on a narrow window the end of a path, which tells two files apart, is cut off.
  testWidgets('a path and the address stand whole at 390 wide', (tester) async {
    final path = '${'deep/' * 20}project.yml';
    here.mergeFiles = <ReviewFile>[
      ReviewFile(path: path, status: 'M', added: 1, removed: 0, rank: 'ORDINARY', reason: ''),
    ];
    await open(tester, size: const Size(390, 800));
    await press(tester, 'review-change plan');
    expect(tester.takeException(), isNull);
    final row = find.byWidgetPredicate((each) => each is SelectableText && (each.data ?? '').contains(path));
    expect(row, findsOneWidget);
    expect(tester.widget<SelectableText>(row).maxLines, isNull);
    expect(tester.getRect(row).right, lessThanOrEqualTo(390));
    expect(find.textContaining('https://forge.example.org/acme/api.git'), findsOneWidget);
  });

  // Harm: the button to sign is there with nothing that can sign, or the steps are missing and the person is stuck.
  testWidgets('without a Porelo here the steps are shown, and saying it is pushed asks the machine', (tester) async {
    await open(tester, signs: false);
    await press(tester, 'review-change plan');
    expect(canPress(tester, 'merge-change plan'), isFalse);
    expect(find.textContaining('No Porelo answers on this computer.'), findsOneWidget);
    expect(find.text('git merge --no-ff -S $_commit'), findsOneWidget);
    expect(vm.landedAsked, isEmpty);
    await press(tester, 'pushed-change plan');
    expect(vm.landedAsked, <Object>[(name: 'plan', branch: 'main')]);
    expect(find.byKey(const Key('binding-no-changes')), findsOneWidget);
  });

  // Harm: a person with no way left sees a broken page in place of the reason.
  testWidgets('why neither this computer nor git can take it is said, where vm is not reached by ssh', (tester) async {
    await open(tester, signs: false, overSsh: false);
    await press(tester, 'review-change plan');
    expect(find.textContaining('No Porelo answers on this computer'), findsOneWidget);
    expect(find.textContaining('vm is not reached by ssh'), findsOneWidget);
  });

  // Harm: a change nobody pushed is told as pushed, in the place of being signed here.
  testWidgets('a change this computer can sign is not offered as pushed', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey<String>('pushed-change plan')), findsNothing);
    await press(tester, 'review-change plan');
    expect(canPress(tester, 'merge-change plan'), isTrue);
    expect(find.byKey(const ValueKey<String>('pushed-change plan')), findsNothing);
  });

  // Harm: a change is signed for a repository the person did not mean.
  testWidgets('the repository is named before anything is read', (tester) async {
    await open(tester, size: const Size(390, 800));
    expect(find.textContaining('acme/api at vm'), findsOneWidget);
  });

  // Harm: a change the branch already holds is said not to be on it, and stays at the gate for good.
  for (final named in [true, false]) {
    testWidgets('a change the branch holds already is cleared by saying so, its branch ${named ? '' : 'not '}named', (
      tester,
    ) async {
      if (!named) vm.sources.defaults.clear();
      here.prepareFails = AlreadyUpstream(DaemonRefusal('AlreadyUpstream', const <String, dynamic>{'name': 'plan'}));
      await open(tester);
      await press(tester, 'review-change plan');
      expect(find.textContaining('holds the change already'), findsOneWidget);
      expect(find.textContaining('still listed as not on'), findsNothing);
      expect(vm.landedAsked, isEmpty);
      if (named) {
        await press(tester, 'pushed-change plan');
      } else {
        await tester.enterText(find.byKey(const Key('merge-branch')), 'main');
        await tester.pump();
        await press(tester, 'merge-branch-named');
      }
      expect(vm.landedAsked, hasLength(1));
    });
  }

  // Harm: a branch nobody named is merged onto and pushed to.
  testWidgets('a branch the machine does not name is typed before a step is shown', (tester) async {
    vm.sources.defaults.clear();
    await open(tester, signs: false);
    await press(tester, 'review-change plan');
    expect(find.byKey(const ValueKey<String>('merge-step 0')), findsNothing);
    expect(find.byKey(const ValueKey<String>('pushed-change plan')), findsNothing);
    await tester.enterText(find.byKey(const Key('merge-branch')), 'trunk');
    await tester.pump();
    await press(tester, 'merge-branch-named');
    expect(find.text('git switch trunk'), findsOneWidget);
  });
}
