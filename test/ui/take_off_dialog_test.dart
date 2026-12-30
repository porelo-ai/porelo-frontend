import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/root_way.dart';
import 'package:porelo_frontend/src/app/take_off.dart';
import 'package:porelo_frontend/src/ui/take_off_dialog.dart';

import '../features/support/world.dart' show World;
import '../support/entry_process.dart';
import '../support/take_off_answers.dart';

const _machine = Machine(
  name: 'build',
  socketPath: '/unused/build.sock',
  host: 'anna@203.0.113.10',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);

void main() {
  late List<EntryProcess> ran;

  Future<void> open(
    WidgetTester tester, {
    TakeOffSubject subject = const TakeOffSubject(name: 'build', line: 'build, 203.0.113.10'),
    Future<({bool done, String? problem})> Function()? forgetOnly,
    Future<bool?> Function()? keepsIdentity,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ran = [];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openTakeOffDialog(
              context,
              subject: subject,
              run: TakeOff(
                way: RootWay.to(_machine).way!,
                start: (command) async {
                  final process = EntryProcess(command);
                  ran.add(process);
                  return process;
                },
                rowsOf: (_) async => const [],
                forget: (_) async => null,
                forgetOnly: forgetOnly,
                keepsIdentity: keepsIdentity,
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await World.settle(tester);
  }

  Future<void> answer(WidgetTester tester, String line, {int code = 0, String says = ''}) async {
    if (line.isNotEmpty) ran.last.rawLine(line);
    if (says.isNotEmpty) ran.last.say(says);
    ran.last.end(code);
    await World.settle(tester);
  }

  Finder go() => find.byKey(const Key('take-off-go'));
  bool offered(WidgetTester tester) => tester.widget<FilledButton>(go()).onPressed != null;
  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await World.settle(tester);
  }

  // Harm: a person reads that nothing blocks, or loses commits that wait for a release.
  testWidgets('what blocks names the project and the task, says what to do, and the button is off', (tester) async {
    await open(tester);
    expect(offered(tester), isFalse, reason: 'not before the machine answered');
    await answer(tester, contractsAnswer);
    expect(find.text('This is only on this machine'), findsOneWidget);
    expect(find.textContaining('shop: 3 commits of the task fix-7'), findsOneWidget);
    expect(find.text('Release, reject or fetch the commits that wait and end the task first.'), findsOneWidget);
    expect(offered(tester), isFalse);
    await press(tester, find.byKey(const Key('take-off-again')));
    await answer(tester, settledAnswer);
    expect(find.text('This is only on this machine'), findsNothing);
    expect(offered(tester), isTrue);
  });

  testWidgets('what is lost, goes and stays is said, and the firewall is undone only by its box', (tester) async {
    await open(tester);
    await answer(tester, settledAnswer);
    for (final title in ['This is lost for good', 'This goes', 'This stays']) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('•  The account agents, which Porelo made, with all its files'), findsOneWidget);
    expect(find.text('Undo the firewall and the SSH settings too'), findsOneWidget);
    await press(tester, find.byKey(const Key('take-off-undo')));
    await press(tester, go());
    expect(ran.last.command.last, endsWith('--undo firewall --undo ssh'));
    expect(tester.widget<TextButton>(find.byKey(const Key('take-off-close'))).onPressed, isNull);
    ran.last.say('Removing the packages\n');
    await World.settle(tester);
    expect(find.text('Removing the packages'), findsOneWidget);
    await answer(tester, '');
    expect(find.textContaining('Porelo was taken off'), findsOneWidget);
  });

  testWidgets('no box stands where there is nothing to undo', (tester) async {
    await open(tester);
    await answer(tester, takeOffAnswer(lost: '{"kind":"vault","account":"anna"}'));
    expect(find.byKey(const Key('take-off-undo')), findsNothing);
    expect(find.textContaining('unless you choose otherwise'), findsNothing);
  });

  // Harm: an unknown loss is not named, or an answer nobody can read lets the button be pressed.
  testWidgets('an unknown kind stands by its name, and an unreadable answer stops with a reason', (tester) async {
    await open(tester);
    await answer(tester, takeOffAnswer(lost: '{"kind":"hologram","name":"deck"}'));
    expect(find.text('•  hologram: name deck'), findsOneWidget);
    expect(offered(tester), isTrue);
    await press(tester, go());
    await answer(tester, '{"v":2}', code: 8);
    expect(find.textContaining('a form this window does not know'), findsOneWidget);
    expect(offered(tester), isFalse);
  });

  testWidgets('a changed answer is said to be new and is decided on again', (tester) async {
    await open(tester);
    await answer(tester, settledAnswer);
    await press(tester, go());
    await answer(tester, takeOffAnswer(lost: '{"kind":"tasks","account":"anna"}'), code: 8);
    expect(find.byKey(const Key('take-off-new')), findsOneWidget);
    expect(find.text('•  The tasks with what they said and printed'), findsOneWidget);
    expect(ran, hasLength(2));
    expect(offered(tester), isTrue);
  });

  testWidgets('another run on the machine is said, and the dialog stays usable', (tester) async {
    await open(tester);
    await answer(tester, settledAnswer);
    await press(tester, go());
    await answer(tester, '', code: 75, says: 'Waiting for another run\n');
    expect(find.textContaining('nothing was changed. Try again later'), findsOneWidget);
    expect(offered(tester), isTrue);
    expect(tester.widget<TextButton>(find.byKey(const Key('take-off-close'))).onPressed, isNotNull);
  });

  // Harm: the whole machine is offered while other people's accounts still use Porelo.
  testWidgets('other accounts are taken off one by one, and only then the machine', (tester) async {
    await open(tester);
    await answer(
      tester,
      takeOffAnswer(blocks: '{"kind":"used","account":"ben"},{"kind":"used","account":"cleo"}', undo: '"firewall"'),
    );
    expect(offered(tester), isFalse);
    expect(find.text('Others still use Porelo here'), findsOneWidget);
    expect(find.text('This is only on this machine'), findsNothing, reason: 'nothing of theirs is only there');
    expect(find.text('•  The account ben still uses Porelo'), findsOneWidget);
    expect(find.text('Take Porelo off each of the other accounts first.'), findsOneWidget);
    expect(find.byKey(const ValueKey('take-off-account-only cleo')), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('take-off-account-only ben')));
    expect(ran.last.command.last, endsWith('--show --only-account ben'));
    await answer(tester, takeOffAnswer(lost: '{"kind":"vault","account":"ben"}', undo: '"firewall"'));
    expect(find.byKey(const Key('take-off-undo')), findsNothing, reason: 'undoing holds for every account');
    expect(find.text('Only the account ben: the other accounts there keep Porelo.'), findsOneWidget);
    expect(find.text('This is lost for good'), findsOneWidget);
    expect(find.text('•  The vault with the tokens in it'), findsOneWidget);
    expect(
      ran.map((each) => each.command.last),
      everyElement(contains('--take-off --show')),
      reason: 'nothing is removed yet',
    );
    await press(tester, go());
    await answer(tester, '');
    expect(find.text('Porelo was taken off the account ben. The other accounts keep it.'), findsOneWidget);
    await press(tester, find.byKey(const Key('take-off-next')));
    expect(ran.last.command.last, endsWith('--take-off --show'));
    await answer(tester, settledAnswer);
    expect(offered(tester), isTrue);
  });

  // Harm: the one thing a lost server could be brought back by goes, and the person was not told.
  for (final (kept, line) in <(bool?, String?)>[
    (false, 'The server’s identity, which your vault does not keep: this server cannot be brought back'),
    (
      null,
      'The server’s identity, unless your vault keeps it, which is not known now: without it this server cannot be '
          'brought back',
    ),
    (true, null),
  ]) {
    testWidgets('a server whose identity is kept: $kept', (tester) async {
      await open(tester, keepsIdentity: () async => kept);
      await answer(tester, settledAnswer);
      expect(find.textContaining('identity'), line == null ? findsNothing : findsOneWidget);
      if (line != null) expect(find.text('•  $line'), findsOneWidget);
      expect(offered(tester), isTrue, reason: 'it is said, and stands in nobody’s way');
    });
  }

  testWidgets('one account alone takes no identity of the server away', (tester) async {
    await open(tester, keepsIdentity: () async => false);
    await answer(tester, takeOffAnswer(blocks: '{"kind":"used","account":"ben"}'));
    expect(find.textContaining('identity'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('take-off-account-only ben')));
    await answer(tester, takeOffAnswer(lost: '{"kind":"vault","account":"ben"}'));
    expect(find.textContaining('identity'), findsNothing);
  });

  testWidgets('a password is asked for where sudo wants one, and leaves the field', (tester) async {
    await open(tester);
    await answer(tester, '', code: RootWay.wantsPassword);
    final field = find.byKey(const Key('administrator-password'));
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.enterText(field, 'open sesame');
    await press(tester, find.byKey(const Key('administrator-password-give')));
    expect(utf8.decode(ran.last.given), 'open sesame\n');
    expect(ran.last.command.join(' '), isNot(contains('sesame')));
    await answer(tester, settledAnswer);
    expect(offered(tester), isTrue);
  });

  // Harm: a server that is gone for good stays in the window for ever.
  testWidgets('a machine that does not answer can leave the lists alone', (tester) async {
    var asked = 0;
    await open(
      tester,
      forgetOnly: () async {
        asked++;
        return (done: true, problem: null);
      },
    );
    await answer(tester, '', code: 255, says: 'ssh: connect to host 203.0.113.10: No route to host\n');
    expect(find.textContaining('No route to host'), findsOneWidget);
    await press(tester, find.byKey(const Key('take-off-lists-only')));
    expect(asked, 1);
    expect(find.textContaining('It was removed from the lists only'), findsOneWidget);
  });

  testWidgets('a program that cannot start is said', (tester) async {
    final run = TakeOff(
      way: RootWay.to(_machine).way!,
      start: (command) async => throw ProcessException('ssh', const [], 'not found'),
      rowsOf: (_) async => const [],
      forget: (_) async => null,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TakeOffDialog(
          run: run,
          subject: const TakeOffSubject(name: 'build', line: 'build'),
        ),
      ),
    );
    await World.settle(tester);
    expect(find.textContaining('did not start on this computer'), findsOneWidget);
    expect(offered(tester), isFalse);
  });
}
