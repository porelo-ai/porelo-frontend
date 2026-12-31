import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart' show Machine;
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/panes.dart' show WorkDetail;
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/step/i_choose_from_the_menu_of_the_tile.dart';
import '../features/step/i_give_the_task_the_folder_of_the_machine.dart';
import '../features/step/i_select_the_work.dart';
import '../features/step/i_watch_another_machine_called.dart';
import '../features/step/the_project_has_the_repositories.dart';
import '../features/support/world.dart';
import '../support/capabilities.dart';
import '../support/said.dart';

const _folder = '/home/me/exchange';
const _with = 'porelo-checkout-shell';
const _without = 'porelo-checkout-migrate';
const _sizes = [Size(1400, 900), Size(1280, 800), Size(390, 844)];
const _recreate = 'Recreate it, so it picks up a newly built environment';

Finder _key(String key) => find.byKey(Key(key));

/// The world's work on a machine that gives folders: [_with] was given [folder], every other task none.
List<Task> _work(String folder) => <Task>[
  for (final each in World.work)
    Task.from(
      said(contract.Task.fromJson, <String, dynamic>{
        ...wire(each),
        'hostDirectory': {'path': each.name == _with ? folder : ''},
      }),
    ),
];

/// The app at [size] on a machine that offers [functions]; without them one that gives folders, and with [silent] one
/// that never said what it offers.
Future<void> _app(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  Set<String>? functions,
  bool silent = false,
  String folder = _folder,
}) async {
  await World.startBackend(_work(folder));
  World.backend
    ..offersOnly(functions ?? {...offersEverything.functions, StartWork.hostFolderFunction})
    ..neverSaidWhatItOffers = silent;
  await World.startApp(tester);
  await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
  World.backend.sources.putAFolder(folder);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  World.shell.goTo(Section.work);
  await World.settle(tester);
}

Future<void> _startWork(WidgetTester tester) async {
  await tester.tap(_key('new-work'));
  await World.settle(tester);
  await World.chooseAtTheStart(tester, 'start-project', 'checkout');
}

/// Goes to [target] with the tab key, as often as it takes, and presses it with the enter key.
Future<void> _byKeyboard(WidgetTester tester, Finder target) async {
  final wanted = Focus.of(tester.element(target));
  for (var tabs = 0; tabs < 100 && !wanted.hasPrimaryFocus; tabs++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(wanted.hasPrimaryFocus, isTrue, reason: 'the tab key does not lead to $target');
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await World.settle(tester);
}

/// Every button that leads on, back or out can be pressed as the step stands.
void _buttonsInReach() {
  for (final key in ['wizard-next', 'wizard-back', 'wizard-leave']) {
    expect(_key(key).hitTestable(), findsOneWidget, reason: key);
  }
}

String _wordsIn(WidgetTester tester, Finder within) => [
  for (final text in tester.widgetList<Text>(find.descendant(of: within, matching: find.byType(Text))))
    text.data ?? text.textSpan?.toPlainText() ?? '',
].join(' ');

void main() {
  for (final size in _sizes) {
    final wide = size.width.toInt();

    // Harm: a folder is chosen before the warning is read, or a folder given is hidden.
    testWidgets('the card is folded with its sign, warns before the choice and stays open with it, $wide wide', (
      tester,
    ) async {
      await _app(tester, size: size);
      await _startWork(tester);
      await World.openMoreOptions(tester);
      expect(_key('start-host-folder-warning'), findsOneWidget);
      expect(
        find.byWidgetPredicate((each) => each is Tooltip && each.message == 'Potentially insecure'),
        findsOneWidget,
      );
      expect(_key('start-host-folder-why'), findsOneWidget);
      expect(_key('start-host-folder-reminder'), findsNothing);
      expect(_key('start-host-folder'), findsNothing);

      await World.tapInView(tester, 'start-host-folder-fold');
      expect(_wordsIn(tester, _key('start-host-folder-reminder')), contains('the folder you choose on'));
      expect(_wordsIn(tester, _key('start-host-folder-reminder')), contains('changes the access list'));
      expect(
        tester.getTopLeft(_key('start-host-folder-reminder')).dy,
        lessThan(tester.getTopLeft(_key('start-host-folder')).dy),
      );
      _buttonsInReach();

      await iGiveTheTaskTheFolderOfTheMachine(tester, _folder);
      expect(_wordsIn(tester, _key('start-host-folder-reminder')), contains(_folder));
      expect(tester.widget<Text>(_key('start-host-folder-chosen')).data, _folder);
      expect(_key('start-host-folder-fold'), findsNothing, reason: 'what is given cannot be folded away');
      expect(_key('start-host-folder'), findsNothing);
      _buttonsInReach();

      await World.tapInView(tester, 'start-host-folder-remove');
      expect(_key('start-host-folder-chosen'), findsNothing);
      expect(_key('start-host-folder'), findsOneWidget, reason: 'taken back it stays open');
      expect(tester.takeException(), isNull);
    });

    // Harm: a task gets the folder without the reminder, or the choice is lost with a refused start.
    testWidgets('the last step reminds, names the folder and starts all the same; try again reminds anew, $wide wide', (
      tester,
    ) async {
      await _app(tester, size: size);
      await _startWork(tester);
      await iGiveTheTaskTheFolderOfTheMachine(tester, _folder);
      await World.toStartStep(tester, StartPage.review);
      expect(_wordsIn(tester, _key('start-host-folder-reminder')), contains(_folder));
      expect(find.textContaining('$_folder on '), findsWidgets);
      expect(find.text('None'), findsNWidgets(2), reason: 'the chat and the credentials, not the folder');
      expect(find.descendant(of: _key('start-go'), matching: find.text('Start it all the same')), findsOneWidget);
      expect(_key('start-go').hitTestable(), findsOneWidget);
      expect(World.backend.startedHostFolders, isEmpty);

      await tester.tap(_key('start-go'));
      await World.settle(tester);
      expect(World.backend.startedHostFolders, [(folder: _folder, accepted: true)]);
      World.backend.launch.addError(
        const DaemonRefusal('HostDirectoryRefused', {'path': _folder, 'reason': 'NO_ACCESS_LISTS'}),
      );
      await World.backend.launch.close();
      await World.settle(tester);
      expect(find.textContaining('keeps no access lists'), findsWidgets);
      expect(find.textContaining('NO_ACCESS_LISTS'), findsNothing);

      await tester.tap(find.text('Try again').first);
      await World.settle(tester);
      await World.openMoreOptions(tester);
      expect(tester.widget<Text>(_key('start-host-folder-chosen')).data, _folder);
      expect(_key('start-host-folder-reminder'), findsOneWidget);
      await World.toStartStep(tester, StartPage.review);
      expect(_key('start-host-folder-reminder'), findsOneWidget);
      expect(World.backend.startedHostFolders, hasLength(1), reason: 'nothing goes out before the press');
      expect(tester.takeException(), isNull);
    });

    testWidgets('without a folder the last step says None and starts as ever, $wide wide', (tester) async {
      await _app(tester, size: size);
      await _startWork(tester);
      await World.toStartStep(tester, StartPage.review);
      expect(find.textContaining('Folder of the machine'), findsOneWidget);
      expect(find.text('None'), findsNWidgets(3));
      expect(_key('start-host-folder-reminder'), findsNothing);
      expect(find.descendant(of: _key('start-go'), matching: find.text('Start it')), findsOneWidget);
      await tester.tap(_key('start-go'));
      await World.settle(tester);
      expect(World.backend.startedHostFolders, [(folder: null, accepted: false)]);
      expect(tester.takeException(), isNull);
    });

    // Harm: the question of a small window hides what it warns of, or the way out of it.
    testWidgets('recreating shows the reminder with a long path, and removes nothing before its yes, $wide wide', (
      tester,
    ) async {
      final long = '/home/me/${List.filled(12, 'a-long-folder-name').join('/')}';
      await _app(tester, size: size, folder: long);
      await iChooseFromTheMenuOfTheTile(tester, _recreate, _with);
      expect(_wordsIn(tester, _key('start-host-folder-reminder')), contains(long));
      expect(find.text('Cancel').hitTestable(), findsOneWidget);
      expect(_key('recreate-it').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await World.settle(tester);
      expect(World.backend.removals, isEmpty);
      expect(World.backend.starts, isEmpty);

      await iChooseFromTheMenuOfTheTile(tester, _recreate, _with);
      await tester.tap(_key('recreate-it'));
      await World.settle(tester);
      expect(World.backend.removals, hasLength(1));
      expect(World.backend.startedHostFolders, [(folder: long, accepted: true)]);
      expect(tester.takeException(), isNull);
    });

    testWidgets("the task's page names its folder, and says nothing for a task without one, $wide wide", (
      tester,
    ) async {
      await _app(tester, size: size);
      Future<void> open(String task) async {
        await iSelectTheWork(tester, task);
        World.shell.openDetail();
        await World.settle(tester);
        expect(find.byType(WorkDetail), findsOneWidget);
      }

      await open(_with);
      await tester.ensureVisible(_key('task-host-folder'));
      for (final words in ['Machine folder', _folder]) {
        expect(
          find.descendant(of: _key('task-host-folder'), matching: find.textContaining(words, findRichText: true)),
          findsWidgets,
          reason: words,
        );
      }
      World.shell.close();
      await World.settle(tester);
      await open(_without);
      expect(_key('task-host-folder'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  // Harm: the choice leads only to a refusal, on a machine that has no such folder to give.
  testWidgets('a machine that does not offer it, or never said, has no card and no line', (tester) async {
    await _app(tester, functions: offersEverything.functions);
    await _startWork(tester);
    await World.openMoreOptions(tester);
    expect(_key('start-host-folder-warning'), findsNothing);
    await World.toStartStep(tester, StartPage.review);
    expect(find.textContaining('Folder of the machine'), findsNothing);
  });

  testWidgets('a machine that never said what it offers has no card', (tester) async {
    await _app(tester, silent: true);
    await _startWork(tester);
    await World.openMoreOptions(tester);
    expect(_key('start-host-folder-warning'), findsNothing);
  });

  testWidgets('the step is there where neither chats nor credentials are offered', (tester) async {
    await _app(tester, functions: {'Gate', 'Projects', 'Machine', StartWork.hostFolderFunction});
    await _startWork(tester);
    await World.toStartStep(tester, StartPage.task);
    expect(find.descendant(of: _key('wizard-next'), matching: find.text('More options')), findsOneWidget);
    await World.openMoreOptions(tester);
    expect(_key('start-host-folder-fold'), findsOneWidget);
  });

  // Harm: the form is lost with the explanation, or cannot be used without a mouse.
  testWidgets('the card, its explanation, the folder dialog and the start work by keyboard alone', (tester) async {
    await _app(tester);
    await _startWork(tester);
    await World.openMoreOptions(tester);
    final why = find.descendant(of: _key('start-host-folder-why'), matching: find.byType(Icon));
    await _byKeyboard(tester, why);
    expect(_key('start-host-folder-explanation'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await World.settle(tester);
    expect(_key('start-host-folder-explanation'), findsNothing);
    expect(find.byType(StartWorkDialog), findsOneWidget);
    expect(_key('start-host-folder'), findsNothing, reason: 'the explanation folds and unfolds nothing');

    await _byKeyboard(tester, find.descendant(of: _key('start-host-folder-fold'), matching: find.byType(Icon)).first);
    expect(_key('start-host-folder'), findsOneWidget);
    await _byKeyboard(tester, why);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await World.settle(tester);
    expect(_key('start-host-folder'), findsOneWidget);

    await _byKeyboard(tester, find.text('Choose a folder'));
    expect(find.text('This folder and everything in it is given to the task.'), findsOneWidget);
    await _byKeyboard(tester, find.descendant(of: _key('folder $_folder'), matching: find.byType(Text)).first);
    await _byKeyboard(tester, find.descendant(of: _key('folder-use'), matching: find.byType(Text)).first);
    expect(tester.widget<Text>(_key('start-host-folder-chosen')).data, _folder);
    await World.toStartStep(tester, StartPage.review);
    await _byKeyboard(tester, find.text('Start it all the same'));
    expect(World.backend.startedHostFolders, [(folder: _folder, accepted: true)]);
  });

  // Harm: a folder given is hidden, or one closed form opens the next.
  testWidgets('a new form has the card folded again', (tester) async {
    await _app(tester);
    await _startWork(tester);
    await iGiveTheTaskTheFolderOfTheMachine(tester, _folder);
    await World.leaveTheStart(tester);
    await _startWork(tester);
    await World.openMoreOptions(tester);
    expect(_key('start-host-folder-fold'), findsOneWidget);
    expect(_key('start-host-folder'), findsNothing);
  });

  // Harm: a path of the machine before is given to a task on the one that took its place.
  testWidgets('a folder chosen while its machine was exchanged counts for nothing', (tester) async {
    await _app(tester);
    await _startWork(tester);
    await World.openMoreOptions(tester);
    await World.tapInView(tester, 'start-host-folder-fold');
    await World.tapInView(tester, 'start-host-folder');
    await World.tapInView(tester, 'folder $_folder');
    World.backend.offersOnly({...offersEverything.functions, StartWork.hostFolderFunction}..remove('Vault'));
    await World.tapInView(tester, 'folder-use');
    expect(World.starting.hostFolder, isNull);
    expect(_key('start-host-folder-chosen'), findsNothing);
  });

  testWidgets('nor does one chosen while its machine was connected anew under its name', (tester) async {
    await _app(tester);
    World.elsewhere
      ..offersOnly({...offersEverything.functions, StartWork.hostFolderFunction})
      ..sources.putAFolder(_folder);
    await iWatchAnotherMachineCalled(tester, 'elsewhere');
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await tester.tap(_key('new-work'));
    await World.settle(tester);
    await World.chooseWhereItRuns(tester, machine: 'elsewhere', project: 'checkout');
    await World.openMoreOptions(tester);
    await World.tapInView(tester, 'start-host-folder-fold');
    await World.tapInView(tester, 'start-host-folder');
    await World.tapInView(tester, 'folder $_folder');
    Machine named() => World.machines.all.firstWhere((each) => each.name == 'elsewhere');
    final before = World.machines.watching(named());
    await World.machines.disconnect(named());
    await World.machines.reconnect(named());
    await World.settle(tester);
    expect(World.machines.watching(named()), isNot(same(before)));
    await World.tapInView(tester, 'folder-use');
    expect(World.starting.hostFolder, isNull);
  });
}
