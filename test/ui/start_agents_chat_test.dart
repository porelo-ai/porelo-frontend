import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart' show StartRefused;

import '../features/step/i_choose_from_the_menu_of_the_project.dart';
import '../features/support/world.dart';
import '../support/said.dart';

const _agents = ['ledger', 'docs', 'search', 'web', 'shop'];

Project _project(String securityClass) => Project(
  name: 'checkout',
  securityClass: securityClass,
  file: '/srv/checkout/project.yml',
  mirror: '/srv/checkout/.porelo/mirror',
  pending: 0,
  tasks: 0,
  running: 0,
  prepared: true,
  preparedState: 'READY',
  repositories: _agents,
  repositoryStates: [
    for (final each in _agents)
      Repository(name: each, behindReason: 'NEVER_CHECKED', agent: 'an-agent', goesBy: 'Agent $each'),
  ],
);

Task _stopped(String repository, {String? chat}) => Task.from(
  said(contract.Task.fromJson, <String, dynamic>{
    ...wire(World.anAgentsTask('an-agent', repository, 'checkout', repository, running: false)),
    'conversation': ?chat,
  }),
);

final _field = find.byKey(const Key('start-chat'));

void main() {
  Future<void> open(WidgetTester tester, {String securityClass = 'guarded', List<Task> tasks = const []}) async {
    await World.startBackend(tasks);
    World.backend.theProjectsItHas = [_project(securityClass)];
    await World.startApp(tester);
    await World.settle(tester);
    await iChooseFromTheMenuOfTheProject(tester, 'Start an agent for each repository…', 'checkout');
  }

  Future<void> press(WidgetTester tester, String key) async {
    final at = find.byKey(Key(key));
    await tester.ensureVisible(at);
    await tester.pump();
    await tester.tap(at);
    await World.settle(tester);
  }

  Future<void> name(WidgetTester tester, String chat) async {
    await tester.ensureVisible(_field);
    await tester.enterText(_field, chat);
    await World.settle(tester);
  }

  Future<void> toTheReview(WidgetTester tester) async {
    await press(tester, 'wizard-next');
    await press(tester, 'wizard-next');
  }

  /// Ends the start that is out, refused or not; the next one goes out.
  Future<void> ends(WidgetTester tester, {bool refused = false}) async {
    final out = World.backend.launch;
    if (refused) out.addError(StartRefused(StartAction('NOT_READY')));
    final closed = out.close();
    await World.settle(tester);
    await closed;
    await World.settle(tester);
  }

  List<(String?, String?)> starts() => [
    for (final (index, each) in World.backend.starts.indexed) (each.task, World.backend.startedInChat[index]),
  ];

  bool canType(WidgetTester tester) => tester.widget<TextField>(_field).enabled!;

  // Harm: the agents of one project start in several chats or in none, or a stopped one is refused for a chat named.
  testWidgets('new tasks start in the chosen chat, a stopped one names none, and a second try joins the others', (
    tester,
  ) async {
    await open(
      tester,
      tasks: [
        _stopped('ledger', chat: 'release-checks'),
        _stopped('docs'),
      ],
    );
    await name(tester, 'price-display');
    await toTheReview(tester);
    expect(find.textContaining('keeps its chat "release-checks"'), findsOneWidget);
    expect(find.textContaining('stays in no chat'), findsOneWidget);
    expect(find.text('Chat: price-display'), findsOneWidget);
    await press(tester, 'start-it');
    for (final refused in [false, false, true, false, true]) {
      await ends(tester, refused: refused);
    }
    expect(starts(), [
      ('ledger', null),
      ('docs', null),
      ('search', 'price-display'),
      ('web', 'price-display'),
      ('shop', 'price-display'),
    ]);

    await press(tester, 'wizard-back');
    await press(tester, 'wizard-back');
    await press(tester, 'wizard-back');
    expect(canType(tester), isFalse);
    expect(find.byKey(const Key('start-chats')), findsNothing);
    expect(tester.widget<TextField>(_field).controller!.text, 'price-display');
    await toTheReview(tester);
    await press(tester, 'start-it');
    await ends(tester);
    await ends(tester);
    expect(starts().skip(5), [('search', 'price-display'), ('shop', 'price-display')]);
  });

  // Harm: the chat of the tasks still to start can no longer be chosen, though none of them has one yet.
  testWidgets('a stopped task that continued leaves the chat open to choose', (tester) async {
    await open(tester, tasks: [_stopped('ledger', chat: 'release-checks')]);
    await toTheReview(tester);
    await press(tester, 'start-it');
    await ends(tester);
    for (var out = 0; out < 4; out++) {
      await ends(tester, refused: true);
    }
    await press(tester, 'wizard-back');
    await press(tester, 'wizard-back');
    await press(tester, 'wizard-back');
    expect(canType(tester), isTrue);
    await name(tester, 'price-display');
    await toTheReview(tester);
    await press(tester, 'start-it');
    expect(starts().last, ('docs', 'price-display'));
  });

  // Harm: the person cannot go on and reads only half of why.
  testWidgets('a refused name holds the step, and its whole reason is in sight', (tester) async {
    await open(tester);
    for (final size in const [Size(1280, 800), Size(390, 844)]) {
      tester.view.physicalSize = size;
      await World.settle(tester);
      await name(tester, '');
      await name(tester, 'Price Display');
      expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
      final reason = find.descendant(of: _field, matching: find.textContaining('starts with a lowercase letter'));
      final seen = tester.getRect(find.ancestor(of: _field, matching: find.byType(Scrollable)).first);
      expect(tester.getRect(reason).bottom, lessThanOrEqualTo(seen.bottom), reason: '$size');
      final written = tester.renderObject<RenderParagraph>(
        find.descendant(of: reason, matching: find.byType(RichText)),
      );
      expect(written.didExceedMaxLines, isFalse, reason: '$size');
    }
  });

  for (final securityClass in ['guarded', 'offline']) {
    testWidgets('left empty, every start of a project that is $securityClass names no chat', (tester) async {
      await open(tester, securityClass: securityClass);
      expect(canType(tester), securityClass == 'guarded');
      await toTheReview(tester);
      expect(find.text('Chat: None'), findsOneWidget);
      await press(tester, 'start-it');
      for (var out = 0; out < 5; out++) {
        await ends(tester);
      }
      expect(World.backend.startedInChat, List<String?>.filled(5, null));
    });
  }
}
