import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/the_machine_has_the_project_default.dart';
import '../features/support/world.dart';

const _removed = SettingToAllow(key: 'image.run', was: 'RUN one\nRUN two\n', removed: true);

Readiness _asks(List<SettingToAllow> settings, {String hash = 'h1'}) => Readiness(
  ready: false,
  outcome: StartOutcome.settingsNotAllowed,
  agent: 'an-agent',
  agentSource: 'ONLY_ONE',
  provider: 'a-provider',
  credential: '',
  detail: 'shop asks for settings',
  settingsToAllow: settings,
  settingsHash: hash,
);

const _reach = SettingToAllow(key: 'egress.domains[build.example.org]', value: 'build.example.org');

/// Opens a start of the checkout `shop` in Default on the task's step, the machine answering [readiness].
Future<void> _toTheTask(WidgetTester tester, Readiness? readiness) async {
  await World.startBackend(World.work);
  World.backend.signsIn = true;
  await theMachineHasTheProjectDefault(tester);
  World.backend.sources.putACheckout('/home/me/shop', branch: 'main', origin: 'https://example.org/acme/shop.git');
  await World.backend.addToDefault(checkout: '/home/me/shop');
  await World.startApp(tester);
  World.shell.goTo(Section.work);
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('new-work')));
  await World.settle(tester);
  await World.chooseAtTheStart(tester, 'start-project', defaultProject);
  await World.toStartStep(tester, StartPage.repository);
  await World.tapInView(tester, 'start-way before');
  await World.tapInView(tester, 'default-repository shop');
  World.backend.nextReadiness = readiness;
  await World.toStartStep(tester, StartPage.task);
  await tester.pump(const Duration(seconds: 1));
  await World.settle(tester);
}

Future<void> _press(WidgetTester tester, String key) async {
  await World.tapInView(tester, key);
  await World.settle(tester);
}

bool _on(WidgetTester tester, String key) => tester.widget<ButtonStyleButton>(find.byKey(Key(key))).onPressed != null;

void main() {
  // Harm: an allowance of something other than what was shown, or a removed step read as a new one.
  testWidgets('the settings are asked about in a step of their own and allowed by the hash shown', (tester) async {
    await _toTheTask(tester, _asks(const [_reach, _removed]));
    expect(find.byKey(const Key('start-allow-settings')), findsNothing);
    await _press(tester, 'wizard-next');
    expect(World.startStepShown(tester), 'Settings');
    expect(find.text('build.example.org'), findsOneWidget);
    expect(find.text('no longer asked for'), findsOneWidget);
    expect(_on(tester, 'wizard-next'), isFalse);

    World.backend.nextReadiness = null;
    await _press(tester, 'start-allow-settings');
    expect(World.backend.settingsAllowedAsked, [('shop', 'h1')]);
    expect(World.startStepShown(tester), 'More options');
  });

  // Harm: a value that hides a part of itself is allowed by a person who never saw it.
  testWidgets('a hidden character in a setting is written out before it is allowed', (tester) async {
    final hidden = String.fromCharCode(0x202e);
    await _toTheTask(
      tester,
      _asks([
        SettingToAllow(key: 'egress.domains[a${hidden}b]', value: 'a${hidden}b', was: 'c${hidden}d'),
        SettingToAllow(key: 'image.run', value: 'RUN a${hidden}b\nRUN c\n'),
      ]),
    );
    await _press(tester, 'wizard-next');
    await _press(tester, 'start-settings-names');
    final shown = <String>[
      for (final each in tester.widgetList<RichText>(find.byType(RichText))) each.text.toPlainText(),
      for (final each in tester.widgetList<EditableText>(find.byType(EditableText))) each.controller.text,
    ];
    expect(shown.where((each) => each.contains(hidden)), isEmpty);
    expect(shown, contains(r'a\u{202e}b  before: c\u{202e}d'));
    expect(shown.where((each) => each.contains(r'RUN a\u{202e}b')), isNotEmpty);
    expect(shown.where((each) => each.contains(r'egress.domains[a\u{202e}b]')), isNotEmpty);
  });

  // Harm: a person who allows a list that is cut without a word.
  testWidgets('a subject with many settings says how many more there are, and shows them', (tester) async {
    await _toTheTask(
      tester,
      _asks([
        for (var at = 0; at < 5; at++)
          SettingToAllow(key: 'egress.domains[m$at.example.org]', value: 'm$at.example.org'),
      ]),
    );
    await _press(tester, 'wizard-next');
    expect(find.text('m4.example.org'), findsNothing);
    await tester.tap(find.text('and 2 more'));
    await World.settle(tester);
    expect(find.text('m4.example.org'), findsOneWidget);
  });

  // Harm: the task's own missing answers passed over because the machine asks about settings.
  testWidgets('a run without a name does not go on to the settings', (tester) async {
    await _toTheTask(tester, _asks(const [_reach]));
    expect(_on(tester, 'wizard-next'), isTrue);
    await tester.enterText(find.byKey(const Key('start-name')), '');
    await World.settle(tester);
    expect(_on(tester, 'wizard-next'), isFalse);
  });

  // Harm: the new content allowed unread, or its question lost.
  testWidgets('a file changed since is said and asked about anew in the same step', (tester) async {
    await _toTheTask(tester, _asks(const [_reach]));
    await _press(tester, 'wizard-next');
    World.backend
      ..allowSettingsAnswers = 'CHANGED'
      ..nextReadiness = _asks(const [
        SettingToAllow(key: 'egress.domains[other.example.org]', value: 'other.example.org'),
      ], hash: 'h2');
    await _press(tester, 'start-allow-settings');
    expect(World.startStepShown(tester), 'Settings');
    expect(find.byKey(const Key('start-problem')), findsOneWidget);
    expect(find.text('other.example.org'), findsOneWidget);
    expect(find.text('build.example.org'), findsNothing);
  });

  // Harm: a start held with nothing on the page that says why.
  testWidgets('what the machine names next after the settings is said where the task says it', (tester) async {
    await _toTheTask(tester, _asks(const [_reach]));
    await _press(tester, 'wizard-next');
    // Another agent, whose sign-in is read before the answer counts: the step is gone by then.
    final held = World.backend.signInsHeld = Completer<void>();
    World.backend.nextReadiness = Readiness(
      ready: false,
      outcome: StartOutcome.memoryShort,
      agent: World.backend.theAgentsItHas.last.name,
      agentSource: 'SIGNED_IN',
      provider: 'a-provider',
      credential: '',
      detail: 'too little memory is free',
    );
    await _press(tester, 'start-allow-settings');
    expect(find.byKey(const Key('start-allow-settings')), findsNothing);
    expect(World.startStepShown(tester), 'More options');
    held.complete();
    await World.settle(tester);
    expect(World.startStepShown(tester), 'The task');
    expect(find.byKey(const Key('not-ready')), findsOneWidget);
  });

  // Harm: the person moved to another step by an answer that arrives, and a button pressed there meant for this one.
  testWidgets('settings asked about only at the last step leave the person there and hold the start', (tester) async {
    await _toTheTask(tester, null);
    await World.toStartStep(tester, StartPage.review);
    World.backend.nextReadiness = _asks(const [_reach]);
    await _press(tester, 'start-go');
    expect(World.startStepShown(tester), 'Check and start');
    expect(_on(tester, 'start-go'), isFalse);
    expect(find.byKey(const Key('start-allow-settings')), findsNothing);
  });
}
