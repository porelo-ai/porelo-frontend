import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/window_log.dart' show LogLevel;
import 'package:porelo_frontend/src/telemetry/telemetry.dart' show TraceChoice;

import '../features/support/world.dart';

/// The link in Options that open the window's log, with the desktop's opener faked: nothing here
/// runs `xdg-open`.
void main() {
  late Directory scratch;
  late Desk before;
  late String windowsLog;
  final opened = <List<String>>[];

  setUp(() {
    scratch = Directory.systemTemp.createTempSync('log-links-');
    before = desk;
    opened.clear();
    desk = LinuxDesk(
      {'HOME': scratch.path, 'XDG_STATE_HOME': '${scratch.path}/state'},
      openAndWait: (executable, arguments) async {
        opened.add([executable, ...arguments]);
        return ProcessResult(0, 0, '', '');
      },
    );
    windowsLog = '${scratch.path}/state/porelo/logs/frontend.log';
  });

  tearDown(() {
    desk = before;
    scratch.deleteSync(recursive: true);
  });

  Future<void> start(WidgetTester tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
  }

  /// Opens the submenu [name] of the settings menu, which is open.
  Future<void> openSubmenu(WidgetTester tester, String name) async {
    await tester.tap(find.widgetWithText(SubmenuButton, name));
    await World.settle(tester);
  }

  Future<void> openOptions(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 800);
    await World.settle(tester);
    if (width < 1280) {
      await World.tapInView(tester, 'bar-overflow');
      await tester.tap(find.text('Options').last);
      await World.settle(tester);
    } else {
      await World.tapInView(tester, 'options-menu');
    }
  }

  String said(WidgetTester tester) =>
      tester
          .widget<Text>(find.descendant(of: find.byKey(const Key('log-said')), matching: find.byType(Text)).first)
          .data ??
      '';

  // Harm: a person cannot tell which file the link opens, on a desktop or on a phone's width.
  testWidgets('the link names its file in Options at 390', (tester) async {
    await start(tester);
    await openOptions(tester, 390);
    expect(find.text('frontend.log'), findsOneWidget);
    expect(find.textContaining('/state/porelo/logs/'), findsNothing, reason: 'a log is named by its file alone');
    expect(tester.takeException(), isNull);
  });

  // Harm: the menu is as long as the logs' folders, so the person scrolls through paths to find a file.
  testWidgets('Logs is one entry opening a submenu of the files by name, never their folder', (tester) async {
    await start(tester);
    await openOptions(tester, 1280);
    expect(find.widgetWithText(SubmenuButton, 'Logs'), findsOneWidget);
    expect(find.text('frontend.log'), findsNothing);

    await openSubmenu(tester, 'Logs');
    expect(find.widgetWithText(MenuItemButton, 'frontend.log'), findsOneWidget);
    expect(find.textContaining('/state/'), findsNothing);
    expect(find.textContaining(windowsLog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Harm: the opener is called on nothing and fails silently, so the person is told nothing.
  testWidgets('a log not there yet is said with its path, and nothing is opened', (tester) async {
    await start(tester);
    await openOptions(tester, 1280);
    await openSubmenu(tester, 'Logs');
    await World.tapInView(tester, 'log.window');
    expect(said(tester), allOf(contains(windowsLog), contains('not there yet')));
    expect(opened, isEmpty);
  });

  // Harm: on a page with no status line, what came of the link is told nowhere, so a failure reads as nothing at all.
  testWidgets('what came of a link is said on Needs you too, which has no status line', (tester) async {
    await start(tester);
    World.shell.goTo(Section.attention);
    await World.settle(tester);
    await openOptions(tester, 1280);
    await openSubmenu(tester, 'Logs');
    await World.tapInView(tester, 'log.window');
    expect(said(tester), allOf(contains(windowsLog), contains('not there yet')));
  });

  // Harm: the link opens another file than the window's log, or opens nothing.
  testWidgets('a log that is there is opened with the desktop\'s opener and its path', (tester) async {
    File(windowsLog)
      ..createSync(recursive: true)
      ..writeAsStringSync('a line\n');
    await start(tester);
    await openOptions(tester, 1280);
    await openSubmenu(tester, 'Logs');
    await World.tapInView(tester, 'log.window');
    expect(opened, [
      ['xdg-open', windowsLog],
    ]);
  });

  // Harm: a person who wants to see more finds no way to say so, or the window's log does not follow the choice.
  testWidgets('a level chosen in Options is the window\'s', (tester) async {
    await start(tester);
    await openOptions(tester, 1280);
    await openSubmenu(tester, 'Log level');
    expect(find.widgetWithText(MenuItemButton, 'INFO (the usual)'), findsOneWidget);
    expect(
      find.descendant(of: find.widgetWithText(MenuItemButton, 'INFO (the usual)'), matching: find.byIcon(Icons.check)),
      findsOneWidget,
    );

    await World.tapInView(tester, 'log.level.debug');
    expect(World.settings.logLevel.value, LogLevel.debug);

    await World.tapInView(tester, 'options-menu');
    await openSubmenu(tester, 'Log level');
    expect(
      find.descendant(of: find.widgetWithText(MenuItemButton, 'DEBUG'), matching: find.byIcon(Icons.check)),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  // Harm: a person turns traces off in Options, on a desktop or a phone's width, and they are sent all the same.
  for (final width in [1280.0, 390.0]) {
    testWidgets('traces turned off in Options at ${width.toInt()} are off', (tester) async {
      await start(tester);
      expect(World.settings.traces.value, TraceChoice.automatic);
      await openOptions(tester, width);
      if (width == 1280) await openSubmenu(tester, 'Traces');
      await World.tapInView(tester, 'traces.off');
      expect(World.settings.traces.value, TraceChoice.off);
    });
  }
}
