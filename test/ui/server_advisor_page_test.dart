import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/server_advisor_page.dart';
import 'package:porelo_frontend/src/ui/theme.dart';

import '../features/support/world.dart';
import '../support/real_letters.dart';

Future<void> _open(WidgetTester tester, {double width = 1000, VoidCallback? onBack}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: PoreloTheme.light,
      home: Scaffold(body: ServerAdvisorPage(onBack: onBack ?? () {})),
    ),
  );
}

Future<void> _press(WidgetTester tester, String key, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.tap(find.byKey(Key(key)));
    await tester.pump();
  }
}

String _count(WidgetTester tester, String id) => tester.widget<Text>(find.byKey(Key('server-advisor-count $id'))).data!;

bool _canPress(WidgetTester tester, String key) => tester.widget<IconButton>(find.byKey(Key(key))).onPressed != null;

Finder _said(String words) =>
    find.descendant(of: find.byKey(const Key('server-advisor-answer')), matching: find.textContaining(words));

void main() {
  setUpAll(loadRealLetters);

  // Harm: the page asks for one work and answers for another, and a person rents the wrong server.
  testWidgets('the answer follows every field', (tester) async {
    await _open(tester);
    expect(_said('A virtual server with shared CPUs'), findsOneWidget);
    expect(_said('4 CPUs'), findsOneWidget);
    await _press(tester, 'server-advisor-more agents', 14);
    await _press(tester, 'server-advisor-more vms', 2);
    expect(_said('A physical server of your own'), findsOneWidget);
    expect(_said('16 CPUs'), findsOneWidget);
    expect(_said('64 GB memory'), findsOneWidget);
    expect(_said('300 GB NVMe SSD'), findsOneWidget);
    expect(_said('the system 4.5 GB, 15 agents 7.5 GB, 5 builds 15 GB, 2 VMs 16.5 GB.'), findsOneWidget);
    await _press(tester, 'server-advisor-less vms', 2);
    expect(_said('A virtual server with CPUs of its own'), findsOneWidget);
    await _press(tester, 'server-advisor-forgejo');
    expect(_said('Forgejo with its builds 11.25 GB'), findsOneWidget);
    await _press(tester, 'server-advisor-more people');
    expect(_said('the system 5 GB'), findsOneWidget);
  });

  // Harm: a person who set the builds gets an answer for a number they did not choose.
  testWidgets('the builds follow the agents until the person sets them', (tester) async {
    await _open(tester);
    await _press(tester, 'server-advisor-more agents', 6);
    expect(_count(tester, 'builds'), '3');
    await _press(tester, 'server-advisor-more builds');
    expect(_count(tester, 'builds'), '4');
    await _press(tester, 'server-advisor-more agents', 6);
    expect(_count(tester, 'builds'), '4');
  });

  testWidgets('a number ends at its bounds', (tester) async {
    await _open(tester);
    for (final (id, least, most) in const [('people', 1, 50), ('agents', 1, 100), ('builds', 1, 50), ('vms', 0, 20)]) {
      expect(_count(tester, id), '$least');
      expect(_canPress(tester, 'server-advisor-less $id'), isFalse);
      await _press(tester, 'server-advisor-more $id', most - int.parse(_count(tester, id)));
      expect(_count(tester, id), '$most');
      expect(_canPress(tester, 'server-advisor-more $id'), isFalse);
      await _press(tester, 'server-advisor-less $id', most - least);
    }
  });

  // Harm: a person rents the largest size for work it does not carry.
  testWidgets('beyond the largest size it says what is needed and names no size', (tester) async {
    await _open(tester);
    await _press(tester, 'server-advisor-more agents', 94);
    expect(_said('More than one size can carry'), findsOneWidget);
    expect(_said('about 157 GB of memory, 64 CPUs and 1,010 GB of disk'), findsOneWidget);
    expect(_said('XXL'), findsNothing);
    await _press(tester, 'server-advisor-less agents');
    expect(_said('XXL'), findsOneWidget);
    expect(_said('1,000 GB NVMe SSD'), findsOneWidget);
    // The sums fit the largest size, the share does not.
    await _press(tester, 'server-advisor-less agents', 15);
    await _press(tester, 'server-advisor-more vms', 2);
    expect(_said("each person's share of the memory would be too small even on the largest size"), findsOneWidget);
  });

  testWidgets('it says where the share of the memory decides the size', (tester) async {
    const words = "Each person's share of the memory would be too small on a smaller server.";
    await _open(tester);
    await _press(tester, 'server-advisor-forgejo');
    await _press(tester, 'server-advisor-more people');
    await _press(tester, 'server-advisor-more agents', 3);
    expect(_said(words), findsNothing);
    await _press(tester, 'server-advisor-more agents');
    expect(_said(words), findsOneWidget);
  });

  // Harm: the page blames what is not the reason, and a person changes the wrong number to come down a size.
  testWidgets('it names the VMs’ share where that one decides, on a size and beyond the largest', (tester) async {
    await _open(tester);
    await _press(tester, 'server-advisor-more people', 19);
    await _press(tester, 'server-advisor-more vms');
    expect(_said('XXL'), findsOneWidget);
    expect(_said("The VMs' share of the memory would be too small on a smaller server."), findsOneWidget);
    expect(_said("Each person's share"), findsNothing);
    await _press(tester, 'server-advisor-more people', 10);
    expect(_said("and the VMs' share of the memory would be too small even on the largest size here."), findsOneWidget);
    expect(_said("each person's share"), findsNothing);
  });

  // Harm: 28 GB are counted and 64 GB are named, and nothing says why.
  testWidgets('it says where the CPUs or the disk decide the size', (tester) async {
    const cpus = 'A smaller server would have too few CPUs.';
    const disk = 'A smaller server would have too small a disk.';
    await _open(tester);
    expect(_said('A smaller server'), findsNothing);
    await _press(tester, 'server-advisor-more agents', 12);
    expect(_said(cpus), findsOneWidget);
    expect(_said(disk), findsNothing);
    // One build for 13 agents: the CPUs of S are enough, its disk is not.
    await _press(tester, 'server-advisor-more builds');
    await _press(tester, 'server-advisor-less builds', 5);
    expect(_said(disk), findsOneWidget);
    expect(_said(cpus), findsNothing);
  });

  testWidgets('a native image counts more memory than Java', (tester) async {
    await _open(tester);
    await _press(tester, 'server-advisor-kind nativeImage');
    expect(_said('1 build 5 GB'), findsOneWidget);
  });

  // Harm: a guess is taken for a measurement.
  testWidgets('it says that a kind of build that was not measured counts as Java', (tester) async {
    final unmeasured = find.byKey(const Key('server-advisor-unmeasured'));
    await _open(tester);
    expect(unmeasured, findsNothing);
    await _press(tester, 'server-advisor-kind other');
    expect(
      find.descendant(of: unmeasured, matching: find.text('This kind was not measured, so it counts as Java.')),
      findsOneWidget,
    );
    for (final kind in const ['nativeImage', 'script', 'java']) {
      await _press(tester, 'server-advisor-kind $kind');
      expect(unmeasured, findsNothing, reason: kind);
    }
  });

  // Harm: a person who does not see the page changes a number and never learns that the answer changed.
  testWidgets('a screen reader is told the whole answer when it changes', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    final answer = find.byKey(const Key('server-advisor-answer'));
    final before = tester.getSemantics(answer);
    expect(before, isSemantics(isLiveRegion: true));
    expect(before.label, allOf(contains('4 CPUs'), contains('shared CPUs'), contains('1 agent')));
    await _press(tester, 'server-advisor-more agents', 14);
    expect(tester.getSemantics(answer).label, allOf(contains('16 CPUs'), contains('15 agents')));
    expect(find.byTooltip('More: People'), findsOneWidget);
    semantics.dispose();
  });

  // The figures stand beside each other from here on, each in a third of the least room.
  testWidgets('the largest figures fit where they first stand beside each other', (tester) async {
    await _open(tester, width: 608);
    await _press(tester, 'server-advisor-more agents', 93);
    expect(_said('1,000 GB NVMe SSD'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('it leads back, and fits a narrow window', (tester) async {
    var back = 0;
    await _open(tester, width: 390, onBack: () => back++);
    await _press(tester, 'server-advisor-more agents', 14);
    await _press(tester, 'server-advisor-more vms', 2);
    await tester.ensureVisible(find.byKey(const Key('server-advisor-back')));
    await _press(tester, 'server-advisor-back');
    expect(back, 1);
    expect(tester.takeException(), isNull);
  });

  // Harm: the page is built and nothing in the window leads to it, or back from it.
  testWidgets('My machines opens it beside adding a machine, and it leads back there', (tester) async {
    await World.startBackend([]);
    await World.startApp(tester);
    World.shell.goTo(Section.machines);
    await World.settle(tester);
    await World.tapInView(tester, 'server-advisor-open');
    expect(find.byKey(const Key('server-advisor-page')), findsOneWidget);
    expect(find.byKey(const Key('machines.add')), findsNothing);
    await World.tapInView(tester, 'server-advisor-back');
    expect(find.byKey(const Key('server-advisor-page')), findsNothing);
    expect(find.byKey(const Key('machines.add')), findsOneWidget);
  });
}
