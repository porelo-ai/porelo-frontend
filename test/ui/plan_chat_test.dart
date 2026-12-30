@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/element_desktop.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_planning/porelo_planning.dart' show PlansPlace, PlansView;

import '../features/step/i_choose_from_the_menu_of_the_tile.dart';
import '../features/support/world.dart';
import '../support/expand_list_rows.dart';
import '../support/recorded_element.dart';

const _work = 'porelo-checkout-planned';
const _label = "Open its plan's chat";
const _room = RoomMembers(room: '#plan-1:localhost', members: []);

/// A running plan whose chat is the one [_room] is of, as getPlan answers it.
const _plan = <String, Object>{
  'id': 'one',
  'name': 'The first round',
  'state': 'RUNNING',
  'revision': 1,
  'bounds': {'end': '2026-01-01T18:00:00Z', 'tokens': 1000000},
  'held': <Object>[],
  'calibration': {'factor': 1, 'source': 'NONE', 'stories': 0, 'plans': 0},
  'conversation': 'plan-1',
  'stories': [
    {
      'story': 'first',
      'shortName': 'first',
      'title': 'The first story',
      'baseline': {'at': '2026-01-01T14:00:00Z', 'end': '2026-01-01T14:45:00Z'},
      'endByEstimates': '2026-01-01T14:45:00Z',
      'milestones': <String>[],
    },
  ],
  'placements': [
    {
      'group': 'first:one',
      'issue': 'one',
      'shortName': 'one',
      'lane': 'Core',
      'repository': 'checkout',
      'kind': 'GROUP',
      'critical': true,
      'title': 'The first piece',
      'size': 'S',
      'priority': 'Highest',
      'parent': 'first',
      'step': 'one',
      'order': 1,
      'reason': {'code': 'LANE_FREE', 'text': 'No other group could start.'},
      'start': '2026-01-01T14:00:00Z',
      'end': '2026-01-01T14:45:00Z',
    },
  ],
  'lanes': [
    {'lane': 'Core', 'subAgentsMost': 0},
  ],
};

// Linux only: this computer runs its own Porelo there.
void main() {
  late RecordedElement element;

  Future<void> prepare(WidgetTester tester) async {
    final before = elementDesktop;
    elementDesktop = element = RecordedElement();
    addTearDown(() => elementDesktop = before);
    await World.startBackend([World.aConversingTask(_work, 'checkout', 'plan-1')]);
    World.backend.roomsOf['checkout/plan-1'] = _room;
    await World.startApp(tester);
  }

  // Harm: the chat opens as nobody, or the name is asked for at every chat.
  testWidgets('the first chat asks for the name once, the next opens at once', (tester) async {
    await prepare(tester);
    await iChooseFromTheMenuOfTheTile(tester, _label, _work);
    final join = find.byKey(const ValueKey('join-it'));
    expect(join, findsOneWidget);
    expect(find.descendant(of: join, matching: find.text('Open chat')), findsOneWidget);
    for (final none in ['', 'a/b', 'a b']) {
      await tester.enterText(find.byKey(const Key('join-person')), none);
      await tester.pump();
      expect(tester.widget<FilledButton>(join).onPressed, isNull, reason: none);
    }
    await tester.enterText(find.byKey(const Key('join-person')), 'Anna');
    await tester.pump();
    await tester.tap(join);
    await World.settle(tester);
    expect(World.backend.joins.single.person, 'anna');
    expect(element.opened.single, (
      homeserver: 'http://127.0.0.1:18080',
      machine: World.machines.current.name,
      room: '#plan-1:localhost',
    ));
    await iChooseFromTheMenuOfTheTile(tester, _label, _work);
    expect(join, findsNothing);
    expect(element.opened, hasLength(2));
  });

  // Harm: work in a chat the person named leads into another room, or nowhere.
  testWidgets('a chat of another name opens its own room', (tester) async {
    await prepare(tester);
    World.backend
      ..publish([World.aConversingTask('porelo-checkout-talk', 'checkout', 'price-display')])
      ..roomsOf['checkout/price-display'] = const RoomMembers(room: '#price-display:localhost', members: []);
    await World.settle(tester);
    await iChooseFromTheMenuOfTheTile(tester, 'Open chat', 'porelo-checkout-talk');
    await tester.enterText(find.byKey(const Key('join-person')), 'anna');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('join-it')));
    await World.settle(tester);
    expect(element.opened.single.room, '#price-display:localhost');
  });

  // Harm: a chat that did not open says nothing or only half, and the person presses again and again.
  testWidgets('a chat that cannot be opened says why, whole, in a dialog that only closes', (tester) async {
    await prepare(tester);
    final before = World.fleet.status;
    World.backend.roomRefusal = DaemonRefusal('HomeserverUnreachable', const {'message': 'it is asleep'});
    await iChooseFromTheMenuOfTheTile(tester, _label, _work);
    final said = find.byKey(const Key('chat-refused'));
    final words = "${World.machines.current.name}'s homeserver is not reachable: it is asleep";
    expect(find.descendant(of: said, matching: find.text(words)), findsOneWidget);
    expect(World.fleet.status, before);
    expect(element.opened, isEmpty);
    expect(find.descendant(of: said, matching: find.bySubtype<ButtonStyleButton>()), findsOneWidget);
    await tester.tap(find.descendant(of: said, matching: find.text('Close')));
    await World.settle(tester);
    expect(said, findsNothing);
  });

  // Harm: a person who left the question for their name is told so in a second dialog.
  testWidgets('leaving the question for the name opens nothing and asks nothing more', (tester) async {
    await prepare(tester);
    await iChooseFromTheMenuOfTheTile(tester, _label, _work);
    await tester.tap(find.byKey(const Key('messages-close')));
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(element.opened, isEmpty);
    expect(World.backend.joins, isEmpty);
  });

  // Harm: a chat the planning screen asked for fails unsaid, is said twice, or leaves that screen waiting for ever.
  testWidgets('a chat asked for by the planning screen says why not in the same dialog, and the asking ends', (
    tester,
  ) async {
    await prepare(tester);
    final machine = World.machines.current.name;
    var ended = 0;
    Future<void> ask() async {
      unawaited(World.boardHost.openConversation(machine, 'checkout', 'plan-1').then((_) => ended++));
      await World.settle(tester);
    }

    await ask();
    await tester.tap(find.byKey(const Key('messages-close')));
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(ended, 1);
    World.backend.roomRefusal = DaemonRefusal('NoRoom', const {});
    await ask();
    final said = find.byKey(const Key('chat-refused'));
    expect(find.descendant(of: said, matching: find.text('$machine does not find this chat.')), findsOneWidget);
    expect(ended, 1);
    await tester.tap(find.descendant(of: said, matching: find.text('Close')));
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(ended, 2);
    expect(element.opened, isEmpty);
  });

  // Harm: the link on a plan's page leads nowhere, or into another plan's chat.
  testWidgets("Open chat on a plan's page opens that plan's chat", (tester) async {
    await prepare(tester);
    await World.settings.rememberChatName(World.machines.current.name, 'anna');
    World.planning.plans['checkout'] = _plan;
    World.openPlans(const PlansPlace(project: 'checkout', view: PlansView.plan, plan: 'one'));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('plan-chat')));
    await World.settle(tester);
    expect(find.byKey(const Key('plan-chat-refused')), findsNothing);
    expect(element.opened.single.machine, World.machines.current.name);
    expect(element.opened.single.room, '#plan-1:localhost');
  });

  // Harm: a person who pressed twice closes the same dialog twice.
  testWidgets('a chat asked for twice at once says once why not, and both askings end', (tester) async {
    await prepare(tester);
    final machine = World.machines.current.name;
    final held = World.backend.roomsHeld = Completer<void>();
    World.backend.roomRefusal = DaemonRefusal('NoRoom', const {});
    var ended = 0;
    for (var i = 0; i < 2; i++) {
      unawaited(World.boardHost.openConversation(machine, 'checkout', 'plan-1').then((_) => ended++));
    }
    held.complete();
    await World.settle(tester);
    final said = find.byKey(const Key('chat-refused'));
    expect(said, findsOneWidget);
    await tester.tap(find.descendant(of: said, matching: find.text('Close')));
    await World.settle(tester);
    expect(said, findsNothing);
    expect(ended, 2);
  });

  // Harm: a window that went asks for a name on a screen that is not there, and throws.
  for (final known in [false, true]) {
    testWidgets('a window closed while the machine answers opens nothing, the name ${known ? '' : 'not '}known', (
      tester,
    ) async {
      await prepare(tester);
      if (known) await World.settings.rememberChatName(World.machines.current.name, 'anna');
      final held = World.backend.roomsHeld = Completer<void>();
      await iChooseFromTheMenuOfTheTile(tester, _label, _work);
      await tester.pumpWidget(const SizedBox.shrink());
      held.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(World.backend.joins, isEmpty);
      expect(element.opened, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  // Harm: a homeserver no longer forwarded leaves Element without its server, and nothing says so.
  testWidgets('a homeserver that cannot be forwarded is under Needs you until it is', (tester) async {
    await prepare(tester);
    const vm = Machine(name: 'elsewhere', socketPath: '/tmp/e.sock', host: 'alice@vm', remoteSocket: '/run/p.sock');
    World.forwardRefused = 'Port 18080 is in use.';
    await World.machines.add(vm);
    await World.machines.of(vm).untilAsked();
    World.elsewhere
      ..publish([World.aConversingTask('porelo-checkout-there', 'checkout', 'plan-2')])
      ..roomsOf['checkout/plan-2'] = _room;
    await World.settings.rememberChatName('elsewhere', 'anna');
    await World.settle(tester);
    await iChooseFromTheMenuOfTheTile(tester, _label, 'porelo-checkout-there');
    expect(element.opened, isEmpty);
    final said = find.byKey(const Key('chat-refused'));
    expect(find.descendant(of: said, matching: find.textContaining('Port 18080 is in use.')), findsOneWidget);
    await tester.tap(find.descendant(of: said, matching: find.text('Close')));
    await World.settle(tester);
    World.shell.goTo(Section.attention);
    await World.settle(tester);
    await expandListRows(tester);
    final row = find.byKey(const ValueKey('homeserver-unforwarded elsewhere'));
    expect(find.descendant(of: row, matching: find.textContaining('Port 18080 is in use.')), findsOneWidget);
    World.forwardRefused = null;
    final again = find.byKey(const ValueKey('homeserver-retry elsewhere'));
    await tester.ensureVisible(again);
    await tester.tap(again);
    await World.settle(tester);
    expect(row, findsNothing);
    expect(World.forwards, [18080]);
  });
}
