import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/default_sources.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/default_start_view.dart';
import 'package:porelo_frontend/src/ui/first_start_view.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

void main() {
  const asks = FirstStart(
    outcome: FirstStart.askNew,
    found: <Finding>[
      Finding(what: 'package.maven', value: 'maven', source: 'pom.xml'),
      Finding(what: 'maven.version', source: 'pom.xml'),
      Finding(what: 'setting', value: 'unknown: a wrapper would have to run', source: 'mvnw'),
    ],
    hosts: <String>['repo.maven.apache.org', 'nexus.example'],
    marked: <String>['nexus.example'],
    file: 'project: x-project\n',
    project: 'x-project',
    fileName: 'porelo.yml',
    kinds: <ProjectKind>[ProjectKind(key: 'java', name: 'Java')],
    tools: <FirstStartTool>[
      FirstStartTool(key: 'java', name: 'Java', asks: []),
      FirstStartTool(key: 'maven', name: 'Maven', asks: []),
    ],
    hash: 'h1',
  );

  late StartWork starting;
  late DefaultSources named;

  Future<FakeBackend> open(
    WidgetTester tester,
    FirstStart first, {
    bool thisComputer = true,
    String origin = 'git@forge.example:me/x.git',
    String? branch = 'feature/x',
    String? picked = '/home/me/x',
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = FakeBackend(const <Task>[])..theFirstStartSays = first;
    final project = Project.from(
      answers.said(contract.Project.fromJson, const <String, dynamic>{'name': defaultProject}),
    );
    backend.theProjectsItHas = <Project>[project];
    starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(backend, project, namesFirst: true);
    late final DefaultSources sources;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (context) {
                sources = DefaultSources(
                  starting,
                  DefaultStart(
                    machineName: 'here',
                    thisComputer: thisComputer,
                    readAgain: () async => Project.from(
                      answers.said(contract.Project.fromJson, <String, dynamic>{
                        'name': defaultProject,
                        'repositories': <Map<String, dynamic>>[
                          for (final each in backend.inDefault) <String, dynamic>{'name': each.name},
                        ],
                      }),
                    ),
                    say: (_) {},
                  ),
                  ask: (first) => askFirstStart(context, first: first),
                  chooseACheckout: () async => picked == null
                      ? null
                      : CheckoutReading(path: picked, branch: branch, origin: origin, central: origin),
                );
                return DefaultStartPanel(sources: sources);
              },
            ),
          ),
        ),
      ),
    );
    addTearDown(sources.dispose);
    named = sources;
    await World.settle(tester);
    return backend;
  }

  Future<void> pick(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('default-checkout')));
    await World.settle(tester);
  }

  Future<void> goOn(WidgetTester tester) async {
    await named.settle();
    await World.settle(tester);
  }

  // Harm: failed tools are hidden or presented as ready, leading to approval of an unusable setup.
  testWidgets('tool failures and other failures are visible before the successful setup', (tester) async {
    await open(
      tester,
      const FirstStart(
        outcome: FirstStart.askNew,
        kinds: [ProjectKind(key: 'java', name: 'Java')],
        tools: [
          FirstStartTool(
            key: 'java',
            name: 'Java',
            version: '25',
            asks: [FirstStartAsk(value: '25', source: 'pom.xml')],
          ),
          FirstStartTool(key: 'maven', name: 'Maven', asks: []),
          FirstStartTool(
            key: 'node',
            name: 'Node',
            version: '20',
            failure: 'the requested range is unavailable',
            asks: [FirstStartAsk(value: '>=22', source: 'package.json')],
          ),
          FirstStartTool(key: 'npm', name: 'npm', failure: 'npm could not read package.json', asks: []),
        ],
        failures: ['a lookup did not answer'],
        notes: ['a remark, not a failure'],
      ),
    );
    await pick(tester);
    final failures = find.byKey(const Key('first-start-failures'));
    final setup = find.byKey(const Key('first-start-setup'));
    for (final words in [
      'Node: the requested range is unavailable',
      'npm could not read package.json',
      'a lookup did not answer',
    ]) {
      final warning = find.descendant(of: failures, matching: find.text(words));
      expect(warning, findsOneWidget);
      expect(warning.hitTestable(), findsOneWidget, reason: 'a failure must be readable before opening any detail');
      expect(find.descendant(of: setup, matching: find.textContaining(words)), findsNothing);
    }
    expect(tester.getTopLeft(failures).dy, lessThan(tester.getTopLeft(setup).dy));
    expect(find.descendant(of: setup, matching: find.textContaining('Node')), findsNothing);
    expect(find.descendant(of: setup, matching: find.textContaining('npm')), findsNothing);
    expect(find.descendant(of: setup, matching: find.textContaining('Maven')), findsOneWidget);
    expect(find.descendant(of: failures, matching: find.textContaining('a remark')), findsNothing);
  });

  // Harm: a tool's failure is missed when there are no successful tools to show.
  testWidgets('an empty failure still excludes a tool and keeps the warning visible', (tester) async {
    await open(
      tester,
      const FirstStart(
        outcome: FirstStart.askNew,
        tools: [FirstStartTool(key: 'future', name: 'Future tool', version: '1', failure: '', asks: [])],
      ),
    );
    await pick(tester);
    expect(find.byKey(const Key('first-start-failures')).hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('first-start-setup')), findsNothing);
  });

  // Harm: remarks or unreadable findings disappear when moved into the collapsed detail.
  testWidgets('all remarks and the original finding values remain reachable in the detail', (tester) async {
    await open(
      tester,
      const FirstStart(
        outcome: FirstStart.askNew,
        notes: ['one note', 'another note', 'one note'],
        found: [
          Finding(what: 'package.maven', value: 'maven', source: 'pom.xml', note: "the distribution's package"),
          Finding(what: 'maven.version', source: 'pom.xml'),
          Finding(what: 'setting', value: 'unknown: a wrapper would have to run', source: 'mvnw'),
          Finding(what: '', value: 'a value'),
          Finding(what: '', note: 'a note without a value'),
        ],
      ),
    );
    await pick(tester);
    final detail = find.byKey(const Key('first-start-found'));
    await tester.ensureVisible(detail);
    await tester.tap(detail);
    await World.settle(tester);
    for (final words in [
      "package: maven  (pom.xml): the distribution's package",
      'maven.version  (pom.xml)',
      'setting: could not be read: a wrapper would have to run  (mvnw)',
      'a value',
      ': a note without a value',
    ]) {
      expect(find.descendant(of: detail, matching: find.text(words)), findsOneWidget);
    }
    for (final (at, note) in ['one note', 'another note', 'one note'].indexed) {
      expect(tester.widget<SelectableText>(find.byKey(ValueKey<String>('first-start-note $at'))).data, note);
    }
    await tester.tap(find.byKey(const Key('first-start-no')));
    await World.settle(tester);
    await open(tester, const FirstStart(outcome: FirstStart.askNew, notes: ['only a remark']));
    await pick(tester);
    await tester.tap(find.byKey(const Key('first-start-found')));
    await World.settle(tester);
    expect(find.text('only a remark'), findsOneWidget);
  });

  // Harm: a checkout disguises the address its work would send data to, or a login in the machine's words is shown.
  testWidgets('nothing of the checkout is drawn as something else, and no login is shown', (tester) async {
    final turn = String.fromCharCode(0x202e);
    await open(
      tester,
      FirstStart(
        outcome: FirstStart.askNew,
        hosts: ['${turn}evil.example'],
        marked: ['${turn}evil.example', '${turn}evil.example'],
        failures: ['https://me:s3cret@nexus.example/repo did not answer'],
        file: 'a: 1\n# $turn hidden\n',
      ),
    );
    await pick(tester);
    expect(tester.takeException(), isNull, reason: 'an address named twice must not break the question');
    await tester.ensureVisible(find.byKey(const Key('first-start-file-detail')));
    await tester.tap(find.byKey(const Key('first-start-file-detail')));
    await World.settle(tester);
    final shown = [for (final each in tester.widgetList<SelectableText>(find.byType(SelectableText))) each.data ?? '']
        .join('|');
    expect(shown, contains('evil.example'));
    expect(shown, contains('nexus.example/repo'));
    expect(shown, isNot(contains(turn)));
    expect(shown, isNot(contains('s3cret')));
  });

  // Harm: a warning that does not say which tool is not set up.
  test('a tool that failed is named, whatever its failure begins with', () {
    const first = FirstStart(
      outcome: FirstStart.askNew,
      tools: [
        FirstStartTool(key: 'r', name: 'R', failure: 'Requested version is unavailable', asks: []),
        FirstStartTool(key: 'npm', name: 'npm', failure: 'npm could not read package.json', asks: []),
        FirstStartTool(key: 'go', name: 'Go', failure: '', asks: []),
      ],
    );
    expect(first.problems, [
      'R: Requested version is unavailable',
      'npm could not read package.json',
      startsWith('Go could not be set up'),
    ]);
  });

  // Harm: `NOTHING_RECOGNIZED` hides that the plugin that would have recognized it failed.
  testWidgets('an answer that asks nothing shows its notes too', (tester) async {
    await open(
      tester,
      const FirstStart(outcome: 'NOTHING_RECOGNIZED', notes: <String>['The Maven plugin ended with 1.']),
    );
    await pick(tester);
    expect(find.byKey(const Key('first-start')), findsNothing);
    final note = find.byKey(const ValueKey<String>('default-note 0'));
    expect(tester.widget<SelectableText>(note).data, 'The Maven plugin ended with 1.');
  });

  testWidgets('an answer that asks nothing shows what failed too', (tester) async {
    await open(
      tester,
      const FirstStart(
        outcome: 'NOTHING_RECOGNIZED',
        tools: [FirstStartTool(key: 'npm', name: 'npm', failure: 'package.json could not be read', asks: [])],
        failures: ['a lookup did not answer'],
      ),
    );
    await pick(tester);
    expect(find.text('npm: package.json could not be read'), findsOneWidget);
    expect(find.text('a lookup did not answer'), findsOneWidget);
  });

  testWidgets('a checkout of a project says its notes too', (tester) async {
    await open(tester, const FirstStart(outcome: FirstStart.known, project: 'x', notes: <String>['a note']));
    await pick(tester);
    expect(tester.widget<SelectableText>(find.byKey(const ValueKey<String>('default-note 0'))).data, 'a note');
  });

  test('an answer from a Porelo without notes reads as having none', () {
    final said = FirstStart.from(
      answers.said(contract.FirstStartAnswer.fromJson, const <String, dynamic>{
        'outcome': 'ASK_NEW',
        'kinds': <Map<String, dynamic>>[],
        'tools': <Map<String, dynamic>>[],
        'failures': <String>[],
        'found': <Map<String, dynamic>>[
          <String, dynamic>{'what': 'w', 'value': 'v', 'source': 's'},
        ],
      }),
    );
    expect(said.notes, isEmpty);
    expect(said.found.single.note, isEmpty);
    final withThem = FirstStart.from(
      answers.said(contract.FirstStartAnswer.fromJson, const <String, dynamic>{
        'outcome': 'ASK_NEW',
        'kinds': <Map<String, dynamic>>[],
        'tools': <Map<String, dynamic>>[],
        'failures': <String>[],
        'notes': <String>['n'],
        'found': <Map<String, dynamic>>[
          <String, dynamic>{'what': 'w', 'value': 'v', 'source': 's', 'note': 'm'},
        ],
      }),
    );
    expect(withThem.notes, <String>['n']);
    expect(withThem.found.single.note, 'm');
  });

  // Harm: losing structured machine fields hides failures or invents a successful setup from findings.
  test('FirstStart.from retains kinds, tools, nullable results, asks and failures', () {
    final first = FirstStart.from(
      answers.said(contract.FirstStartAnswer.fromJson, {
        'outcome': 'ASK_NEW',
        'kinds': [
          {'key': 'future-kind', 'name': 'Future language'},
          {'key': 'java', 'name': 'Java'},
        ],
        'tools': [
          {
            'key': 'future-tool',
            'name': 'Future tool',
            'version': '2',
            'failure': 'could not meet the request',
            'asks': [
              {'value': '>=3', 'source': 'manifest'},
              {'value': '', 'source': 'wrapper'},
            ],
          },
          {'key': 'maven', 'name': 'Maven', 'asks': <Object>[]},
        ],
        'failures': ['a source could not be read'],
      }),
    );
    expect(
      [for (final kind in first.kinds) (kind.key, kind.name)],
      [('future-kind', 'Future language'), ('java', 'Java')],
    );
    expect(
      [for (final tool in first.tools) (tool.key, tool.name, tool.version, tool.failure)],
      [('future-tool', 'Future tool', '2', 'could not meet the request'), ('maven', 'Maven', null, null)],
    );
    expect([for (final ask in first.tools.first.asks) (ask.value, ask.source)], [('>=3', 'manifest'), ('', 'wrapper')]);
    expect(first.tools.last.asks, isEmpty);
    expect(first.failures, ['a source could not be read']);
  });

  // Harm: a repository's file opens the network with nobody having said yes to its text.
  testWidgets('a yes names the hash of what was shown', (tester) async {
    final backend = await open(tester, asks);
    await pick(tester);
    expect(backend.firstStartsAsked, <String>['/home/me/x']);
    expect(backend.firstStartsConfirmed, isEmpty);
    await tester.tap(find.byKey(const Key('first-start-yes')));
    await World.settle(tester);
    expect(backend.firstStartsConfirmed, <(String, String)>[('/home/me/x', 'h1')]);
  });

  // Harm: a No that kept something, or started something else, would not be a no.
  testWidgets('a no calls nothing, leaves the start as it is, and the next start asks again', (tester) async {
    final backend = await open(tester, asks);
    await pick(tester);
    await tester.tap(find.byKey(const Key('first-start-no')));
    await World.settle(tester);
    expect(backend.firstStartsConfirmed, isEmpty);
    expect(named.folder, '/home/me/x');
    expect(find.textContaining('asks again'), findsOneWidget);
    await pick(tester);
    expect(find.byKey(const Key('first-start')), findsOneWidget);
    expect(backend.firstStartsAsked, hasLength(2));
  });

  // Harm: a checkout's own address is hidden below details, or Enter approves sending data there.
  testWidgets('a checkout-only host is visible before details and Enter answers no', (tester) async {
    final backend = await open(tester, asks);
    await pick(tester);
    final warning = find.byKey(const Key('first-start-addresses'));
    final host = find.descendant(of: warning, matching: find.text('nexus.example'));
    expect(host.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(warning).dy, lessThan(tester.getTopLeft(find.byKey(const Key('first-start-setup'))).dy));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(backend.firstStartsConfirmed, isEmpty);
    expect(find.byKey(const Key('first-start')), findsNothing);
    expect(named.folder, '/home/me/x');
  });

  // Harm: the focused answer stops reaching the machine or confirms a different file.
  testWidgets('Enter without a marked host confirms the shown hash', (tester) async {
    final backend = await open(
      tester,
      const FirstStart(outcome: FirstStart.askNew, project: defaultProject, hash: 'h2'),
    );
    await pick(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(backend.firstStartsConfirmed, [('/home/me/x', 'h2')]);
  });

  // Harm: a long checkout-only address is cut off on a narrow window before the person answers.
  testWidgets('a long host stays whole and wraps at 390 wide', (tester) async {
    final host = '${'unbroken' * 24}.example.org';
    await open(
      tester,
      FirstStart(outcome: FirstStart.askNew, hosts: [host], marked: [host]),
      size: const Size(390, 800),
    );
    await pick(tester);
    final address = find.byKey(ValueKey<String>('first-start-address $host'));
    expect(tester.widget<SelectableText>(address).data, host);
    expect(address.hitTestable(), findsOneWidget);
    final bounds = tester.getRect(address);
    expect(bounds.left, greaterThanOrEqualTo(0));
    expect(bounds.right, lessThanOrEqualTo(390));
    expect(bounds.height, greaterThan(40), reason: 'the address must wrap instead of losing its tail');
    expect(tester.takeException(), isNull);
  });

  bool hasFocus(Key key) {
    var found = false;
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
      if (element.widget.key == key) found = true;
      return !found;
    });
    return found;
  }

  Future<void> tabTo(WidgetTester tester, Key key, {Key? except}) async {
    bool reached() => hasFocus(key) && (except == null || !hasFocus(except));
    for (var count = 0; count < 40 && !reached(); count++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await World.settle(tester);
    }
    expect(reached(), isTrue, reason: '$key must be reachable by keyboard');
  }

  // Harm: the person approves or copies a truncated file, or copying silently changes which details are open.
  testWidgets('scrolling and copying keep the whole file and leave the answer open', (tester) async {
    final file = '${List.generate(90, (at) => "line $at: ${'x' * 200}").join('\n')}\n  \n';
    final backend = await open(
      tester,
      FirstStart(
        outcome: FirstStart.askNew,
        file: file,
        hash: 'full-hash',
        notes: ['a remark'],
        fileName: 'porelo.yml',
      ),
      size: const Size(390, 800),
    );
    World.watchTheClipboard(tester);
    await pick(tester);
    const copyKey = Key('first-start-copy');
    const detailKey = Key('first-start-file-detail');
    final content = find.byKey(const Key('first-start-file'));
    await tabTo(tester, copyKey);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(World.copied, [file]);
    expect(content, findsNothing, reason: 'copy must leave the collapsed file collapsed');
    expect(backend.firstStartsConfirmed, isEmpty);
    await tabTo(tester, detailKey, except: copyKey);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(tester.widget<SelectableText>(content).data, file);
    await tester.ensureVisible(content);
    await World.settle(tester);
    final horizontal = find.ancestor(of: content, matching: find.byType(SingleChildScrollView)).first;
    final vertical = find.ancestor(of: content, matching: find.byType(SingleChildScrollView)).last;
    final visible = tester.getRect(horizontal).intersect(tester.getRect(vertical));
    await tester.dragFrom(visible.center, const Offset(-400, 0));
    await World.settle(tester);
    final horizontalView = tester.widget<SingleChildScrollView>(horizontal);
    expect(horizontalView.controller!.offset, greaterThan(0), reason: 'the end of long lines must be reachable');
    final verticalView = tester.widget<SingleChildScrollView>(vertical);
    verticalView.controller!.jumpTo(verticalView.controller!.position.maxScrollExtent);
    await World.settle(tester);
    expect(tester.getRect(content).bottom, lessThanOrEqualTo(tester.getRect(vertical).bottom));
    await tabTo(tester, copyKey);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(World.copied, [file, file]);
    expect(content, findsOneWidget, reason: 'copy must leave the expanded file expanded');
    expect(tester.widget<SelectableText>(content).data, file);
    await tester.tap(find.byKey(const Key('first-start-yes')));
    await World.settle(tester);
    expect(backend.firstStartsConfirmed, [('/home/me/x', 'full-hash')]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a detached checkout names no branch, and the machine decides', (tester) async {
    await open(tester, const FirstStart(outcome: FirstStart.known, project: 'x-project'), branch: null);
    await pick(tester);
    await goOn(tester);
    expect(starting.repository, 'x');
    expect(starting.checkout?.branch, isNull);
  });

  testWidgets('a checkout started in default goes with the entry made of it', (tester) async {
    await open(tester, const FirstStart(outcome: 'NOTHING_RECOGNIZED'));
    await pick(tester);
    await goOn(tester);
    expect(starting.checkout?.branch, 'feature/x');
    expect(starting.checkout?.repository, starting.repository);
    expect(starting.repository, 'x');
  });

  // Harm: a yes that wrote the repository's porelo.yml would start work as a project of its own, outside default.
  testWidgets('a yes answered in default starts on the checkout\'s repository there, as no project', (tester) async {
    final backend = await open(
      tester,
      const FirstStart(outcome: FirstStart.askNew, file: 'image: {}\n', project: defaultProject, hash: 'h1'),
    );
    await pick(tester);
    await tester.tap(find.byKey(const Key('first-start-yes')));
    await World.settle(tester);
    expect(backend.firstStartsConfirmed, <(String, String)>[('/home/me/x', 'h1')]);
    await goOn(tester);
    expect(backend.checkoutsEntered, <String>['/home/me/x']);
    expect(backend.addedToDefault, isEmpty);
    expect(starting.repository, 'x');
    expect(starting.checkout?.branch, 'feature/x');
  });

  // Harm: work starts on an address typed before, as if it were the checkout's repository.
  testWidgets('a yes in default for a checkout with no origin starts on the checkout itself', (tester) async {
    final backend = await open(
      tester,
      const FirstStart(outcome: FirstStart.askNew, file: 'image: {}\n', project: defaultProject, hash: 'h1'),
      origin: '',
    );
    named
      ..typeAddress('git@forge.example:me/other.git')
      ..choosePlace(DefaultPlace.checkout);
    await pick(tester);
    await tester.tap(find.byKey(const Key('first-start-yes')));
    await World.settle(tester);
    await goOn(tester);
    expect(starting.repository, 'x');
    expect(backend.checkoutsEntered, <String>['/home/me/x']);
    expect(backend.addedToDefault, isEmpty);
  });

  for (final outcome in const <String>['NO_PLUGIN', 'NOTHING_RECOGNIZED']) {
    testWidgets('$outcome starts in default on the checkout', (tester) async {
      await open(tester, FirstStart(outcome: outcome));
      await pick(tester);
      expect(find.byKey(const Key('first-start')), findsNothing);
      expect(named.folder, '/home/me/x');
    });
  }

  // Harm: a checkout that moved on is blamed on a file, and the person goes looking for a fault it does not have.
  testWidgets('a refusal that is no fault of a file does not say a file was not used', (tester) async {
    final backend = await open(
      tester,
      const FirstStart(outcome: FirstStart.askNew, file: 'project: {}', project: 'x-project', hash: 'abc'),
    );
    backend.confirmFails = const DaemonRefusal('FirstStartRefused', <String, dynamic>{
      'reason': 'MOVED_ON',
      'detail': 'the file is not what that hash named',
    });
    await pick(tester);
    await tester.tap(find.byKey(const Key('first-start-yes')));
    await World.settle(tester);
    final said = tester.widget<Text>(find.byKey(const Key('default-problem')));
    expect(said.data, 'the file is not what that hash named');
  });

  // Harm: the person pressed yes, nothing happened, and nothing said why.
  testWidgets('a refused yes says the machine\'s words and leaves the start as it is', (tester) async {
    final backend = await open(tester, asks);
    backend.confirmFails = const DaemonRefusal('FirstStartRefused', <String, dynamic>{
      'reason': 'NAME_TAKEN',
      'detail': 'x-project is another project of this machine.',
    });
    await pick(tester);
    await tester.tap(find.byKey(const Key('first-start-yes')));
    await World.settle(tester);
    final said = tester.widget<Text>(find.byKey(const Key('default-problem')));
    expect(said.data, contains('x-project is another project of this machine.'));
    expect(named.folder, '/home/me/x');
  });

  testWidgets('putting the folder dialog away asks nothing', (tester) async {
    final backend = await open(tester, asks, picked: null);
    await pick(tester);
    expect(backend.firstStartsAsked, isEmpty);
  });

  // Harm: the plugins of another machine find nothing to ask, and work starts there on Porelo's own settings unseen.
  testWidgets('a checkout on another machine is asked about as one here is', (tester) async {
    final backend = await open(tester, asks, thisComputer: false);
    await pick(tester);
    expect(find.byKey(const Key('first-start')), findsOneWidget);
    expect(backend.firstStartsAsked, hasLength(1));
  });
}
