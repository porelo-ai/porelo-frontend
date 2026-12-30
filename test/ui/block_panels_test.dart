import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/notifications.dart';
import 'package:porelo_frontend/src/app/settings.dart' show Appearance;
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/window_blocks.dart';

import '../features/support/world.dart';

/// A list of panels that can refuse to be read, and says whether anybody listens.
class _Panels extends ValueNotifier<List<BlockPanel>> {
  _Panels() : super(const []);

  bool broken = false;

  bool get listenedTo => hasListeners;

  @override
  List<BlockPanel> get value => broken ? throw StateError('no panels') : super.value;

  void say({required bool unreadable}) {
    broken = unreadable;
    notifyListeners();
  }
}

class _Block extends FakeBlock {
  _Block(String id, {this.told}) : super(id: id, name: 'Block $id');

  final _Panels? told;

  @override
  // ignore: overridden_fields
  late final _Panels panels = told ?? _Panels();
}

class _Matching extends FakePanel {
  _Matching({required super.id, required this.answer, required super.title})
    : super(machine: World.machines.current.name, since: DateTime.utc(2026), builder: (_) => Text('drawn $id'));

  final bool Function(String query) answer;

  @override
  bool matches(String query) => answer(query);
}

class _NoTitle extends FakePanel {
  _NoTitle()
    : super(id: 'no title', machine: 'x', since: DateTime.utc(2026), title: '', builder: (_) => const Text(''));

  @override
  String get title => throw StateError('no title');
}

void main() {
  late _Block block;
  late _Block other;
  late BlockHost host;

  Future<void> start(WidgetTester tester, {double width = 1280, _Panels? told}) async {
    await World.startBackend(World.work);
    World.makeBlocks = (hostOf) {
      host = hostOf('one');
      block = _Block('one', told: told);
      other = _Block('two');
      return [block, other];
    };
    await World.startApp(tester);
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    World.shell.goTo(Section.attention);
    await World.settle(tester);
  }

  FakePanel panel(
    String id, {
    DateTime? since,
    BlockUrgency urgency = BlockUrgency.waiting,
    String? machine,
    WidgetBuilder? builder,
    WidgetBuilder? resolved,
  }) => FakePanel(
    id: id,
    machine: machine ?? World.machines.current.name,
    since: since ?? DateTime.utc(2026),
    title: 'Title $id',
    urgency: urgency,
    builder: builder ?? (_) => Text('drawn $id'),
    resolvedBuilder: resolved,
  );

  Finder open(String words) => find.descendant(of: find.byKey(const Key('open-attention')), matching: find.text(words));

  String subtitle(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('needs-you-subtitle'))).data!;

  int count(WidgetTester tester) => int.parse(subtitle(tester).split(' ').first);

  Badge badge(WidgetTester tester) => tester.widget<Badge>(find.byKey(const Key('needing-count-badge')));

  // Harm: what waits on a person stands in no count and raises no word, so nobody comes.
  testWidgets('a panel is counted, placed by urgency and time, and notified by its title and urgency', (tester) async {
    await start(tester);
    final before = count(tester);
    block.panels.value = [
      panel('well', urgency: BlockUrgency.finishedWell),
      panel('late', since: DateTime.utc(2026, 3)),
      panel('badly', urgency: BlockUrgency.finishedBadly),
    ];
    other.panels.value = [panel('early', since: DateTime.utc(2026, 2))];
    await World.settle(tester);
    expect(count(tester), before + 4);
    double top(String id) => tester.getTopLeft(open('drawn $id')).dy;
    expect(top('early'), lessThan(top('late')));
    expect(top('late'), lessThan(top('badly')));
    expect(top('badly'), lessThan(top('well')));
    final decide = find.byKey(const ValueKey('needs-group decide'));
    expect(find.descendant(of: decide, matching: find.text('drawn late')), findsOneWidget);
    expect(find.descendant(of: decide, matching: find.text('drawn badly')), findsNothing);
    final raised = {for (final each in World.notifier.raised) each.title: each};
    expect(raised['Title late']!.urgency, Urgency.waiting);
    expect(raised['Title badly']!.urgency, Urgency.finishedBadly);
    expect(raised['Title well']!.urgency, Urgency.finishedWell);
    expect(raised['Title late']!.body, isEmpty);
    block.panels.value = List.of(block.panels.value);
    await World.settle(tester);
    expect(World.notifier.raised.where((each) => each.title == 'Title late'), hasLength(1));
    final standing = block.panels.value;
    block.panels.value = const [];
    await World.settle(tester);
    block.panels.value = standing;
    await World.settle(tester);
    expect(World.notifier.raised.where((each) => each.title == 'Title late'), hasLength(2), reason: 'it came back');
  });

  // Harm: what a deputy answered is counted and notified as a decision, so the person comes for nothing; or a card
  // that waits is left out with it, and nobody comes at all.
  testWidgets('an answered panel stands last in a group of its own, uncounted and without a notice', (tester) async {
    await start(tester);
    final before = count(tester);
    block.panels.value = [
      panel('answered late', urgency: BlockUrgency.answered, since: DateTime.utc(2026, 2)),
      panel('answered', urgency: BlockUrgency.answered),
      panel('turns'),
      panel('waits'),
      panel('badly', urgency: BlockUrgency.finishedBadly),
    ];
    await World.settle(tester);
    expect(count(tester), before + 3);
    expect((badge(tester).label! as Text).data, '${before + 3}');
    expect(tester.widget<Text>(find.byKey(const ValueKey('needs-group-count answered'))).data, '2');
    final group = find.byKey(const ValueKey('needs-group answered'));
    expect(find.descendant(of: group, matching: find.text('Answered by the deputy')), findsOneWidget);
    double top(String id) => tester.getTopLeft(open('drawn $id')).dy;
    expect(top('badly'), lessThan(top('answered')));
    expect(top('answered'), lessThan(top('answered late')));
    final titles = [for (final each in World.notifier.raised) each.title];
    expect(titles, containsAll(['Title turns', 'Title waits']));
    expect(titles.where((each) => each.contains('answered')), isEmpty);

    block.panels.value = [panel('turns', urgency: BlockUrgency.answered), panel('waits')];
    await World.settle(tester);
    expect(count(tester), before + 1);
    expect(find.descendant(of: group, matching: find.text('drawn turns')), findsOneWidget);
    final resolved = find.byKey(const Key('recently-resolved'));
    expect(find.descendant(of: resolved, matching: find.textContaining('turns')), findsNothing);
  });

  // Harm: the page says that something waits where the deputy has answered everything.
  testWidgets('with answered panels alone nothing waits, and they are still shown', (tester) async {
    await World.startBackend(const []);
    late _Block only;
    World.makeBlocks = (hostOf) => [only = _Block('one')];
    await World.startApp(tester);
    World.shell.goTo(Section.attention);
    await World.settle(tester);
    only.panels.value = [panel('a', urgency: BlockUrgency.answered)];
    await World.settle(tester);
    expect(subtitle(tester), 'Nothing waits on you');
    expect(badge(tester).isLabelVisible, isFalse);
    expect(open('drawn a'), findsOneWidget);
    expect(find.byKey(const Key('nothing-needs-you')), findsNothing);
  });

  // Harm: a question with a deadline is pushed down by a panel without one, and an older wait by a newer one.
  testWidgets('a panel stands among the window\'s own rows by time', (tester) async {
    await start(tester);
    World.backend.asking.add(World.blocked('api.example.test:443'));
    block.panels.value = [panel('old', since: DateTime.utc(2000)), panel('new', since: DateTime.utc(2100))];
    await World.settle(tester);
    final question = find.byWidgetPredicate((each) => '${each.key}'.contains('attention-row question '));
    final own = tester.getTopLeft(question.first).dy;
    expect(tester.getTopLeft(open('drawn old')).dy, lessThan(own));
    expect(tester.getTopLeft(open('drawn new')).dy, greaterThan(own));
  });

  // Harm: a person decides on a panel and the press does nothing, or its row asks for ever.
  testWidgets('its button works, and once gone it resolves and keeps its title', (tester) async {
    await start(tester);
    final before = count(tester);
    var pressed = 0;
    block.panels.value = [
      panel(
        'a',
        builder: (_) => TextButton(
          onPressed: () {
            pressed++;
            block.panels.value = [panel('b', resolved: (_) => const Text('b as it ended'))];
          },
          child: const Text('Decide'),
        ),
      ),
    ];
    await World.settle(tester);
    await tester.ensureVisible(find.text('Decide'));
    await tester.tap(find.text('Decide'));
    await World.settle(tester);
    expect(pressed, 1);
    expect(find.text('Decide'), findsNothing);
    block.panels.value = const [];
    await World.settle(tester);
    expect(count(tester), before);
    final resolved = find.byKey(const Key('recently-resolved'));
    expect(find.descendant(of: resolved, matching: find.textContaining('Title a')), findsOneWidget);
    expect(find.descendant(of: resolved, matching: find.text('b as it ended')), findsOneWidget);
  });

  // Harm: one block's fault hides what another block or the window itself asks of the person.
  testWidgets('a throwing panel leaves its neighbors and is logged under its block', (tester) async {
    await start(tester);
    block.panels.value = [panel('bad', builder: (_) => throw StateError('broken panel')), _NoTitle(), panel('good')];
    other.panels.value = [panel('beside')];
    await World.settle(tester);
    expect(open('drawn good'), findsOneWidget);
    expect(open('drawn beside'), findsOneWidget);
    expect(find.byKey(const Key('block-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey('needs-group reviews')), findsOneWidget);
    expect(World.blockLog.where((each) => each.contains('broken panel')), everyElement(contains('block one')));
    expect(World.blockLog.join(), contains('broken panel'));
    expect(World.blockLog.join(), contains('no title'));
  });

  group('a list that cannot be read', () {
    // Harm: a decision the person still owes is shown as resolved because its block could not be asked.
    testWidgets('keeps the last good rows until a good read', (tester) async {
      await start(tester);
      block.panels.value = [panel('a')];
      await World.settle(tester);
      final before = count(tester);
      block.panels.say(unreadable: true);
      await World.settle(tester);
      expect(open('drawn a'), findsOneWidget);
      expect(find.byKey(const Key('recently-resolved')), findsNothing);
      expect(count(tester), before);
      expect(subtitle(tester), contains('Block one'));
      block.panels
        ..broken = false
        ..value = [panel('b')];
      await World.settle(tester);
      expect(open('drawn a'), findsNothing);
      expect(open('drawn b'), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('recently-resolved')), matching: find.textContaining('Title a')),
        findsOneWidget,
      );
      expect(subtitle(tester), isNot(contains('Block one')));
    });

    // Harm: the window says that nothing waits while nobody could be asked.
    testWidgets('is never an empty one, also where it never was read', (tester) async {
      await World.startBackend(const []);
      World.makeBlocks = (hostOf) => [_Block('one', told: _Panels()..broken = true)];
      await World.startApp(tester);
      World.shell.goTo(Section.attention);
      await World.settle(tester);
      expect(find.byKey(const Key('nothing-needs-you')), findsNothing);
      expect(subtitle(tester), 'Not read: Block one');
    });

    // Harm: one panel that cannot say its id takes the others' rows for resolved.
    testWidgets('in part resolves nothing it does not name', (tester) async {
      await start(tester);
      block.panels.value = [panel('a'), panel('b')];
      await World.settle(tester);
      block.panels.value = [panel('a'), _NoId()];
      await World.settle(tester);
      expect(open('drawn a'), findsOneWidget);
      expect(open('drawn b'), findsOneWidget);
      expect(find.byKey(const Key('recently-resolved')), findsNothing);
    });
  });

  // Harm: one block's panel takes the place, or the resolution, of another's.
  testWidgets('two blocks of one panel id keep two rows', (tester) async {
    await start(tester);
    block.panels.value = [panel('x', builder: (_) => const Text('first x'))];
    other.panels.value = [panel('x', builder: (_) => const Text('second x'))];
    await World.settle(tester);
    expect(open('first x'), findsOneWidget);
    expect(open('second x'), findsOneWidget);
    block.panels.value = const [];
    await World.settle(tester);
    expect(open('second x'), findsOneWidget);
  });

  // Harm: a block that gives rows without end fills the window, and the rest of Needs you is out of reach.
  testWidgets('more panels than the window takes are cut, said, and never said to be all', (tester) async {
    await start(tester);
    final before = count(tester);
    block.panels.value = [
      for (var n = 0; n < blockMost + 30; n++) panel('$n', builder: (_) => const SizedBox.shrink()),
    ];
    await World.settle(tester);
    expect(count(tester), before + blockMost);
    expect(subtitle(tester), contains('Block one'));
    expect(World.blockLog.join(), contains('${blockMost + 30}'));
  });

  // Harm: a search hides what it should find, or one block's fault empties the page.
  testWidgets('it answers the filter itself, and one that cannot is found by its title', (tester) async {
    await start(tester);
    block.panels.value = [
      _Matching(id: 'yes', title: 'Yes', answer: (query) => query == 'needle'),
      _Matching(id: 'no', title: 'needle in the title', answer: (query) => false),
      _Matching(id: 'bad', title: 'Needle', answer: (query) => throw StateError('no search')),
    ];
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('needs-you-filter')), 'needle');
    await World.settle(tester);
    expect(open('drawn yes'), findsOneWidget);
    expect(open('drawn no'), findsNothing);
    expect(open('drawn bad'), findsOneWidget);
    expect(World.blockLog.join(), contains('no search'));
  });

  // Harm: a press that leads to one decision shows another, or a list the decision is filtered out of.
  testWidgets('a block leads to its own panel, past a filter and a long list', (tester) async {
    await start(tester);
    block.panels.value = [for (var n = 0; n < 40; n++) panel('$n', since: DateTime.utc(2026, 1, 1, 0, n))];
    other.panels.value = [panel('39', since: DateTime.utc(2025), builder: (_) => const Text('not this one'))];
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('needs-you-filter')), 'Title 1');
    await World.settle(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    host.openNeedsYou('39');
    await World.settle(tester);
    expect(World.shell.section, Section.attention);
    final at = tester.getRect(open('drawn 39'));
    expect(at.top, greaterThanOrEqualTo(0));
    expect(at.bottom, lessThanOrEqualTo(800));
    await tester.enterText(find.byKey(const Key('needs-you-filter')), 'nothing like it');
    await World.settle(tester);
    host.openNeedsYou('39');
    await World.settle(tester);
    expect(tester.getRect(open('drawn 39')).bottom, lessThanOrEqualTo(800));
  });

  // Harm: a notice names one decision and opens the page without it.
  testWidgets('a notice leads to its panel', (tester) async {
    await start(tester);
    block.panels.value = [for (var n = 0; n < 40; n++) panel('$n', since: DateTime.utc(2026, 1, 1, 0, n))];
    await World.settle(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    World.notifier.opening[World.notifier.raised.firstWhere((each) => each.title == 'Title 39').id]!();
    await World.settle(tester);
    expect(tester.getRect(open('drawn 39')).bottom, lessThanOrEqualTo(800));
  });

  WidgetBuilder pressable(String id) =>
      (_) => Column(
        children: [
          Text('drawn $id'),
          TextButton(onPressed: () {}, child: Text('press $id')),
        ],
      );

  WidgetBuilder twoPressable(String id) =>
      (_) => Column(
        children: [
          Text('drawn $id'),
          TextButton(onPressed: () {}, child: Text('press $id')),
          TextButton(onPressed: () {}, child: Text('then $id')),
        ],
      );

  // Harm: the row has nothing to press, so the keys stay behind the page instead of on the row.
  testWidgets('opening Needs you on a row with no control puts the focus on the row', (tester) async {
    await start(tester);
    block.panels.value = [for (var n = 0; n < 40; n++) panel('$n')];
    await World.settle(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    host.openNeedsYou('39');
    await World.settle(tester);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'needs-you row');
    expect(tester.widget<TextField>(find.byKey(const Key('needs-you-filter'))).focusNode!.hasFocus, isFalse);
    expect(FocusManager.instance.primaryFocus!.rect.contains(tester.getCenter(open('drawn 39'))), isTrue);
  });

  // Harm: the page opens on a row but the keys still act on what stood before, so a person has to find it again.
  testWidgets('opening Needs you from a block puts the focus in the row, and Tab goes on from there', (tester) async {
    await start(tester);
    block.panels.value = [for (var n = 0; n < 40; n++) panel('$n', builder: twoPressable('$n'))];
    await World.settle(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    host.openNeedsYou('39');
    await World.settle(tester);
    expect(Focus.of(tester.element(find.text('press 39'))).hasPrimaryFocus, isTrue);
    expect(tester.widget<TextField>(find.byKey(const Key('needs-you-filter'))).focusNode!.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await World.settle(tester);
    expect(Focus.of(tester.element(find.text('then 39'))).hasPrimaryFocus, isTrue);
  });

  // Harm: a notice opens the page and the keys stay on the window it came from.
  testWidgets('opening Needs you from a notice puts the focus in the row', (tester) async {
    await start(tester);
    block.panels.value = [for (var n = 0; n < 40; n++) panel('$n', builder: pressable('$n'))];
    await World.settle(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    World.notifier.opening[World.notifier.raised.firstWhere((each) => each.title == 'Title 39').id]!();
    await World.settle(tester);
    expect(Focus.of(tester.element(find.text('press 39'))).hasPrimaryFocus, isTrue);
  });

  // Harm: the row is gone and the keys stay behind the page.
  testWidgets('a row no longer there leaves the focus on the page filter', (tester) async {
    await start(tester);
    block.panels.value = [panel('1', builder: pressable('1'))];
    await World.settle(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    host.openNeedsYou('gone');
    await World.settle(tester);
    expect(tester.widget<TextField>(find.byKey(const Key('needs-you-filter'))).focusNode!.hasFocus, isTrue);
  });

  // Harm: an open part of a panel is cut off inside it and the page offers no way to it.
  testWidgets('a panel taller than a fixed height stands whole and the page scrolls to its end', (tester) async {
    await start(tester);
    block.panels.value = [
      panel(
        'long',
        builder: (_) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (var n = 0; n < 30; n++) SizedBox(height: 20, child: Text('row $n'))],
        ),
      ),
    ];
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    final panelBox = tester.getRect(
      find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('block-panel-box '),
      ),
    );
    await tester.ensureVisible(find.text('row 29'));
    await World.settle(tester);
    final last = tester.getRect(find.text('row 29'));
    final box = tester.getRect(
      find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('block-panel-box '),
      ),
    );
    expect(panelBox.height, greaterThanOrEqualTo(600), reason: 'the panel is as tall as its content');
    expect(last.bottom, lessThanOrEqualTo(box.bottom), reason: 'its last row is drawn, not cut off');
    expect(last.bottom, lessThanOrEqualTo(800), reason: 'and the page scrolls to it');
  });

  for (final dark in [false, true]) {
    // Harm: a panel pushes the window's rows off the page, or a person without a pointer cannot decide.
    testWidgets('at 390 wide nothing is clipped, and Tab walks every button, ${dark ? 'dark' : 'light'}', (
      tester,
    ) async {
      await start(tester, width: 390);
      await World.settings.setAppearance(dark ? Appearance.dark : Appearance.light);
      block.panels.value = [
        panel('tall', builder: (_) => ListView(children: [for (var n = 0; n < 200; n++) Text('line $n')])),
        panel(
          'buttons',
          builder: (_) => Wrap(
            children: [
              for (final each in ['One', 'Two', 'Three']) TextButton(onPressed: () {}, child: Text(each)),
            ],
          ),
        ),
      ];
      await World.settle(tester);
      expect(tester.takeException(), isNull);
      final tall = tester.getRect(find.ancestor(of: find.text('line 0'), matching: find.byType(ListView)));
      expect(tall.height, lessThan(800));
      expect(tester.getRect(find.widgetWithText(TextButton, 'Three')).right, lessThanOrEqualTo(390));
      final reached = <String>{};
      for (var n = 0; n < 80; n++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus?.context;
        for (final each in ['One', 'Two', 'Three']) {
          if (focused == null) continue;
          if (focused.findAncestorWidgetOfExactType<TextButton>()?.child case Text(:final data) when data == each) {
            reached.add(each);
          }
        }
      }
      expect(reached, {'One', 'Two', 'Three'});
    });
  }

  // Harm: a closed window is told of rows for ever, and a block keeps it alive.
  testWidgets('nothing is left listening once the window is gone', (tester) async {
    final told = _Panels();
    await start(tester, told: told);
    expect(told.listenedTo, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(told.listenedTo, isFalse);
  });
}

class _NoId extends FakePanel {
  _NoId() : super(id: '', machine: 'x', since: DateTime.utc(2026), title: '', builder: (_) => const Text(''));

  @override
  String get id => throw StateError('no id');
}
