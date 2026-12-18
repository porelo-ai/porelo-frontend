import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/wizard.dart' show Wizard;

import 'e2e.dart';
import 'idea_walk.dart' show noteStep;
import 'rehearsal.dart' show keepAPicture, pictured;

/// The walk's three machines, by the names the window shows, and what the driver hands the steps, as
/// `tool/walk_each_machine.sh` gives them.
abstract final class EachMachine {
  /// The laptop the window runs on, as the window names this computer.
  static String get laptop => _given('PORELO_WALK_LAPTOP');

  /// The host set up by porelo-host, which carries the host's and the shared project.
  static String get host => _given('PORELO_WALK_HOST');

  /// The machine the window watches that runs no planner.
  static String get third => _given('PORELO_WALK_THIRD');

  /// The project only the laptop plans.
  static String get laptopProject => _given('PORELO_WALK_LAPTOP_PROJECT');

  /// The project only the host plans.
  static String get hostProject => _given('PORELO_WALK_HOST_PROJECT');

  /// The project the organization places on the host, which the laptop's planner leaves out.
  static String get sharedProject => _given('PORELO_WALK_SHARED_PROJECT');

  /// Where a step and the driver hand each other what one asks of the other: a file `ask-<verb>` from a step, and
  /// `done-<verb>` from the driver, with `OK` or the driver's words why not; and the driver's read-only probes, each a
  /// file of its own.
  static Directory get exchange => Directory(_given('PORELO_WALK_EXCHANGE'));

  /// What the walk found that a later run of it reads again: the first task's name, the interrupted task's.
  static final found = <String, String>{};

  /// Whether this window released the plan itself (line 6 played in this process). A window started again after a
  /// hold has not: what the release certified is then read, and where the plan waits it is certified as a person does.
  static bool releasedHere = false;

  static String _given(String name) {
    final value = Platform.environment[name] ?? '';
    if (value.isEmpty) throw StateError('$name is not set: run this walk through tool/walk_each_machine.sh');
    return value;
  }
}

/// Runs line [number] of the scenario, [line] its words: a picture of the window where it fails, and where [picture]
/// is set also where it holds, and one line `OK` or `FAIL` in the steps file the driver reads.
///
/// A run taken up again from line `PORELO_WALK_FROM` skips the lines before it, line 0 excepted, which shows the window;
/// what they found is read back from `found.json` in the exchange, which every line that held writes. A run that ends
/// at line `PORELO_WALK_UNTIL` skips the lines after it: the laptop stops there, and the window with it. The lines
/// `PORELO_WALK_SKIP` names, comma-separated, are left out: a run that must fail after them.
Future<void> eachStep(
  WidgetTester tester,
  int number,
  String line,
  Future<void> Function() body, {
  bool picture = false,
}) async {
  final from = int.tryParse(Platform.environment['PORELO_WALK_FROM'] ?? '') ?? 0;
  final step = '$number $line';
  if (!_foundRead) {
    _foundRead = true;
    if (_foundFile.existsSync()) {
      EachMachine.found.addAll((jsonDecode(_foundFile.readAsStringSync()) as Map<String, dynamic>).cast());
    }
  }
  final until = int.tryParse(Platform.environment['PORELO_WALK_UNTIL'] ?? '');
  if (number > 0 && number < from) {
    noteStep('SKIPPED $step: taken up again from line $from');
    return;
  }
  if ('${Platform.environment['PORELO_WALK_SKIP']}'.split(',').contains('$number')) {
    noteStep('SKIPPED $step: left out of this run, which must fail after it');
    return;
  }
  if (until != null && number > until) {
    noteStep('SKIPPED $step: this run ends at line $until');
    return;
  }
  try {
    await pictured(tester, body, name: 'line-$number-failed');
  } catch (failure) {
    noteStep('FAIL $step: ${'$failure'.replaceAll('\n', ' | ')}');
    rethrow;
  }
  if (picture) await keepAPicture(tester, 'line-$number');
  noteStep('OK $step');
  _foundFile.writeAsStringSync(jsonEncode(EachMachine.found), flush: true);
}

bool _foundRead = false;

File get _foundFile => File('${EachMachine.exchange.path}/found.json');

/// Asks the driver for [verb] (`stop-laptop`, `reboot-host`) and waits until it says it is done; fails with the
/// driver's words where it could not. A verb the laptop's own stop ends is never waited for: [waits] false.
Future<void> askTheDriver(String verb, {Duration patience = const Duration(minutes: 10), bool waits = true}) async {
  final done = File('${EachMachine.exchange.path}/done-$verb');
  if (done.existsSync()) done.deleteSync();
  File('${EachMachine.exchange.path}/ask-$verb').writeAsStringSync('${DateTime.now().toUtc().toIso8601String()}\n');
  if (!waits) return;
  final elapsed = Stopwatch()..start();
  while (!done.existsSync()) {
    if (elapsed.elapsed > patience) fail('the driver did not answer $verb within ${patience.inMinutes} min');
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  final said = done.readAsStringSync().trim();
  if (said != 'OK') fail('the driver could not $verb: $said');
}

/// What the driver's read-only probe [name] found, as it wrote it into the exchange; fails where it wrote none.
Map<String, dynamic> theDriversProbe(String name) {
  final file = File('${EachMachine.exchange.path}/probe-$name.json');
  if (!file.existsSync()) fail('the driver wrote no probe $name');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

/// The rows of the planning block under [machine] in the side bar, as the rail keys them; under no machine for null.
Finder planningRowsOf(String? machine) => find.byWidgetPredicate(
  (widget) => switch (widget.key) {
    ValueKey<String>(:final value) => value.startsWith('rail ${ShellPlace.blockKey('planning', machine, '')}'),
    _ => false,
  },
);

/// The planning row under [machine] whose view is [view] (`board`, `openWork`), or Planning itself for null.
///
/// Told apart by the row's place, as the planner gives it: Planning `1?view=board` (on this computer the place of a
/// story waiting for review), Board `1` (with its project and source on this computer), Open work `view=openWork`.
Finder planningRowOf(String machine, {String? view, bool skipOffstage = true}) {
  final prefix = 'rail ${ShellPlace.blockKey('planning', machine, '')}';
  return find.byWidgetPredicate(
    (widget) => switch (widget.key) {
      ValueKey<String>(:final value) when value.startsWith(prefix) =>
        _viewOf(Uri.decodeComponent(value.substring(prefix.length))) == (view ?? 'planning'),
      _ => false,
    },
    skipOffstage: skipOffstage,
  );
}

String _viewOf(String place) {
  final query = Uri.parse(place).queryParameters;
  if (query['view'] == 'openWork') return 'openWork';
  // Planning stands at the board, or on this computer while stories wait for review at the review filter's place.
  if (query['view'] == 'board' || query['filter'] == 'review') return 'planning';
  return 'board';
}

/// Unfolds [machine] under My machines, so its rows show, where it is folded; a machine already unfolded stays so.
///
/// The fold's own icon says which it is: a tap on an open section would close it, which the rail's kept place makes
/// likely when the section stands open with its rows scrolled out of the built part.
Future<void> unfoldTheMachine(WidgetTester tester, String machine) async {
  await toTheMachines(tester);
  await pumpUntil(tester, () => machineEntry(machine).evaluate().isNotEmpty, what: 'the machine $machine in the rail');
  // The rail builds the rows it shows: the machine's row is scrolled to first, so its fold is there to read and tap.
  await tester.ensureVisible(machineEntry(machine).first);
  await pumpFor(tester);
  final fold = find.byKey(ValueKey<String>('fold ${ShellPlace.machineKey(machine)}'), skipOffstage: false);
  await pumpUntil(tester, () => fold.evaluate().isNotEmpty, what: 'the fold of $machine in the rail');
  bool isOpen() => (tester.widget<IconButton>(fold.first).icon as Icon).icon == Icons.expand_more;
  if (isOpen()) return;
  await tester.ensureVisible(fold.first);
  await pumpFor(tester);
  await tester.tap(fold.first);
  await pumpUntil(tester, isOpen, what: 'the section of $machine unfolded');
}

/// Opens Planning of [machine] from the side bar, as a person clicks it.
Future<void> openPlanningOf(WidgetTester tester, String machine) async {
  await unfoldTheMachine(tester, machine);
  final row = planningRowOf(machine, skipOffstage: false);
  await pumpUntil(
    tester,
    () => row.evaluate().isNotEmpty,
    what: 'Planning under $machine',
    timeout: const Duration(minutes: 2),
  );
  await tapVisible(tester, row);
}

/// Waits until the planning page's head names [machine], pressing *Look again* where the page says its planner cannot
/// be reached yet, as a person does once the machine is connected: the page looks again by itself only at growing
/// intervals.
Future<void> untilThePlanningHeadNames(WidgetTester tester, String machine) async {
  final again = find.text('Look again');
  final until = DateTime.now().add(const Duration(minutes: 3));
  var pressed = DateTime.now();
  while (thePlanningHeadsMachine(tester) != machine) {
    if (DateTime.now().isAfter(until)) fail('waited 3 minutes for the planning head naming $machine');
    if (again.evaluate().isNotEmpty && DateTime.now().difference(pressed) > const Duration(seconds: 15)) {
      pressed = DateTime.now();
      await tester.tap(again.first, warnIfMissed: false);
    }
    await pumpFor(tester);
  }
}

/// Taps what [finder] finds, after scrolling it into view: the board scrolls sideways and a page may keep a control
/// built past the window's edge, where a press misses it. [finder] looks with `skipOffstage: false`, so such a
/// control is found too; the helper waits for it to be built.
Future<void> tapVisible(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) async {
  await pumpUntil(tester, () => finder.evaluate().isNotEmpty, what: 'the control to press', timeout: timeout);
  await tester.ensureVisible(finder.first);
  await pumpFor(tester);
  await tester.tap(finder.first);
  await pumpFor(tester);
}

/// Opens Planning of [machine] and waits until its planner is reached, the page's head naming it: the state every
/// line after the walk's first look at a machine relies on, made here so a line can start in a window with any place.
Future<void> reachThePlanningOf(WidgetTester tester, String machine) async {
  await openPlanningOf(tester, machine);
  await untilThePlanningHeadNames(tester, machine);
}

/// The Board crumb of a planning page, found even where it is scrolled out of the built part.
Finder _boardCrumb() => find.byKey(const ValueKey<String>('planning-crumb 0'), skipOffstage: false);

/// Goes back to the board from the page of a story or issue, where the Board crumb shows; on the board itself, or
/// where no crumb shows, it leaves the page as it is.
Future<void> reachTheBoard(WidgetTester tester) async {
  if (_boardCrumb().evaluate().isEmpty) return;
  await tapVisible(tester, _boardCrumb());
}

/// Waits until the planner's projects are read and the switcher shows [project], choosing it only where another one is
/// shown (the kept place's or the first), so a project already open is not chosen again. Where the page stands at a
/// story's work, the Board crumb is taken first, since the switcher belongs to the board.
Future<void> reachTheProject(WidgetTester tester, String project) async {
  await reachTheBoard(tester);
  await untilTheProjectsAreRead(tester);
  final shown = find.descendant(
    of: find.byKey(const ValueKey<String>('planning-project')),
    matching: find.text(project),
  );
  if (shown.evaluate().isEmpty) await chooseTheProject(tester, project);
  await pumpUntil(tester, () => shown.evaluate().isNotEmpty, what: 'the project $project shown in the switcher');
}

/// Opens the story's page from wherever the planning page stands: back to the board by its crumb, then the story's card.
Future<void> reachTheStory(WidgetTester tester, String story) async {
  await reachTheBoard(tester);
  final card = find.byKey(ValueKey<String>('planning-story $story'), skipOffstage: false);
  await pumpUntil(
    tester,
    () => card.evaluate().isNotEmpty,
    what: 'the story $story on the board',
    timeout: const Duration(minutes: 2),
  );
  await tapVisible(tester, card);
}

/// Certifies more keys as a person does, by pressing [more] (`plan-keys-more` or `plan-certify-more`): where the plan
/// was released with an end still ahead, the press certifies at once; else the dialog asks for the end, which is
/// [EachMachine.found]'s `until`, the end the release was ordered with.
Future<void> certifyMoreKeys(WidgetTester tester, Finder more) async {
  await tapVisible(tester, more);
  final end = find.byKey(const ValueKey<String>('plan-keys-end'));
  final by = DateTime.now().add(const Duration(seconds: 5));
  while (end.evaluate().isEmpty && DateTime.now().isBefore(by)) {
    await pumpFor(tester);
  }
  if (end.evaluate().isEmpty) return;
  final until = EachMachine.found['until'];
  if (until == null || until.isEmpty) {
    fail('Certify more asks for an end, and no release of this walk left one to give');
  }
  await tester.enterText(end.first, until);
  await pumpFor(tester);
  await tapVisible(tester, find.byKey(const ValueKey<String>('plan-keys-certify')));
  await pumpUntil(tester, () => end.evaluate().isEmpty, what: "Certify more's dialog closing");
}

/// The name the planning page's head gives its machine.
String? thePlanningHeadsMachine(WidgetTester tester) {
  final shown = find.byKey(const ValueKey<String>('planning-machine'));
  return shown.evaluate().isEmpty ? null : tester.widget<Text>(shown.first).data;
}

/// Waits until the planning page offers its project switcher: a machine's planner reads its projects, each from its
/// forge, after the window reached it, which on a host takes longer than the head's naming of the machine.
Future<void> untilTheProjectsAreRead(WidgetTester tester) => pumpUntil(
  tester,
  () => find.byKey(const ValueKey<String>('planning-project')).evaluate().isNotEmpty,
  timeout: const Duration(minutes: 3),
  what: "the planner's projects read",
);

/// The projects the switcher offers, by the keys of its entries, read with the switcher open and closed again after.
Future<Set<String>> theProjectsOffered(WidgetTester tester) async {
  await untilTheProjectsAreRead(tester);
  await tester.tap(find.byKey(const ValueKey<String>('planning-project')));
  await pumpFor(tester);
  const prefix = 'planning-project-item ';
  final offered = {
    for (final each
        in find
            .byWidgetPredicate(
              (widget) => switch (widget.key) {
                ValueKey<String>(:final value) => value.startsWith(prefix),
                _ => false,
              },
            )
            .evaluate())
      (each.widget.key! as ValueKey<String>).value.substring(prefix.length),
  };
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await pumpFor(tester);
  return offered;
}

/// Chooses [project] in the planning page's switcher.
Future<void> chooseTheProject(WidgetTester tester, String project) async {
  await tester.tap(find.byKey(const ValueKey<String>('planning-project')));
  await pumpFor(tester);
  final entry = find.byKey(ValueKey<String>('planning-project-item $project'));
  await pumpUntil(tester, () => entry.evaluate().isNotEmpty, what: 'the project $project in the switcher');
  await tester.tap(entry.first);
  await pumpFor(tester);
}

/// The first story of [project] the walk's seed made, as the board keys its card.
String theStoryOf(String project) => '$project#1';

/// Whether the story's card shows its issues working.
bool theStoryWorks(String story) =>
    find.byKey(ValueKey<String>('planning-card-badge $story implementing')).evaluate().isNotEmpty;

/// Closes the switcher, where it is open.
Future<void> keepTheSwitcherClosed(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await pumpFor(tester);
}

/// Start work, in the window's own wizard or, in a narrow window, in the planning screen's dialog.
Finder _startWork() =>
    find.byWidgetPredicate((widget) => widget is Wizard || widget.key == const ValueKey<String>('story-work-dialog'));

/// The control keyed [wizard] in the window's wizard where one shows, else [dialog] in the screen's dialog: the
/// window's wizard may keep the screen's own controls built and hidden, which a press never reaches.
Finder _either(String wizard, String dialog) {
  final inWizard = find.byKey(ValueKey<String>(wizard));
  return find.byType(Wizard).evaluate().isNotEmpty ? inWizard : find.byKey(ValueKey<String>(dialog));
}

/// Orders the work of [project]'s story through Start work's wizard, unattended, as a person presses it; answers the
/// plan's end the wizard showed, or the one typed where the story proposed none.
Future<String> orderTheWork(WidgetTester tester, String project) async {
  final story = theStoryOf(project);
  final card = find.byKey(ValueKey<String>('planning-story $story'));
  await pumpUntil(
    tester,
    () => card.evaluate().isNotEmpty,
    what: 'the story $story on the board',
    timeout: const Duration(minutes: 2),
  );
  // Start work is in the story card's menu. The board scrolls sideways and a later state's card may stand past the
  // window's edge, where a press misses it.
  final menu = find.byKey(ValueKey<String>('planning-menu $story'));
  await tester.ensureVisible(menu.first);
  await pumpFor(tester);
  await tester.tap(menu.first);
  await pumpFor(tester);
  final startWork = find.byKey(ValueKey<String>('planning-start $story'));
  await pumpUntil(tester, () => startWork.evaluate().isNotEmpty, what: "the story's Start work");
  await tester.tap(startWork.last);
  await pumpUntil(tester, () => _startWork().evaluate().isNotEmpty, what: 'Start work');
  String? until;
  Finder start() => _either('wizard-start', 'story-work-start');
  String stepNow() => tester.widgetList<Text>(find.textContaining('Step ')).map((each) => each.data).nonNulls.join();
  var chose = false;
  for (var step = 0; start().evaluate().isEmpty; step++) {
    final next = _either('wizard-next', 'story-work-next');
    if (step > 10) {
      final enabled = next.evaluate().isNotEmpty && tester.widget<ButtonStyleButton>(next.last).onPressed != null;
      final said = tester
          .widgetList<Text>(find.descendant(of: _startWork().first, matching: find.byType(Text)))
          .map((each) => each.data)
          .nonNulls
          .join(' | ');
      fail("Start work's wizard never reached its start; at ${stepNow()}, Next enabled: $enabled; it says: $said");
    }
    final unattended = find.byKey(const ValueKey<String>('story-work-mode UNATTENDED'));
    if (!chose && unattended.evaluate().isNotEmpty) {
      await tester.tap(unattended.first);
      await pumpFor(tester);
      chose = true;
    }
    final end = find.byKey(const ValueKey<String>('story-work-until'));
    if (end.evaluate().isNotEmpty) {
      final field = find.descendant(of: end.first, matching: find.byType(EditableText));
      until = tester.widget<EditableText>(field).controller.text;
      // A story with no minutes left proposes no end: the person types one, three hours ahead.
      if (until.trim().isEmpty) {
        final at = DateTime.now().add(const Duration(hours: 3));
        String two(int value) => value.toString().padLeft(2, '0');
        until = '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
        await tester.enterText(field, until);
        await pumpFor(tester);
      }
    }
    await pumpFor(tester);
    if (start().evaluate().isEmpty && next.evaluate().isNotEmpty) {
      final was = stepNow();
      await tester.tap(next.last);
      // A step may ask the planner before it moves on.
      for (var wait = 0; wait < 60 && stepNow() == was && start().evaluate().isEmpty; wait++) {
        await pumpFor(tester);
      }
    }
  }
  if (until == null || until.trim().isEmpty) fail("Start work's wizard showed no end of the plan");
  await tester.tap(start().last);
  await pumpUntil(
    tester,
    () => _startWork().evaluate().isEmpty,
    what: "Start work's wizard closing on the planner's answer",
    timeout: const Duration(minutes: 2),
  );
  return until.trim();
}

/// Whether the rail's row of [machine] says that its restart holds its work.
bool isMarkedRestarted(String machine) =>
    find.descendant(of: machineEntry(machine), matching: find.byTooltip('Held: restarted')).evaluate().isNotEmpty;
