import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/main.dart' as app;
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart' show limaVmName;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:xterm/xterm.dart';

import 'e2e.dart';
import 'rehearsal.dart' show noPictures;
import 'remote.dart';

/// What the scenarios against a Lima VM share: the VM the window makes, its passphrase and how long each part may take.
abstract final class LimaRun {
  /// How long the VM may take, from the yes to the setup's offer.
  static const making = Duration(minutes: 12);

  /// How long Porelo may take in it, from the yes to the last check.
  static const settingUp = Duration(minutes: 8);

  /// How long the scenarios after the setup may take together.
  static const working = Duration(minutes: 20);

  /// The passphrase of the vault in the VM, made for this run: typed into the setup, and never in a line of any log.
  static final String passphrase = _made();

  /// When the scenarios after the setup have to be done, or null while Porelo is not set up.
  static DateTime? worksUntil;

  /// Whether the window watched the VM once it was set up, so there is one to look at.
  static bool watched = false;

  static String _made() {
    const from = 'abcdefghjkmnpqrstuvwxyz23456789';
    final random = Random.secure();
    return List.generate(28, (_) => from[random.nextInt(from.length)]).join();
  }

  /// The setup ended: what comes after it has its time from now on, and the scripts in the VM with it.
  static void setupEnded() => scriptsEndBy = worksUntil = DateTime.now().add(working);

  /// Marks for tool/lima_verdict.sh that [what] holds now, in the folder `LIMA_TEST_MARKS` names, or that it does no
  /// longer: `vm-stopped`, `daemon-stopped`, `setup-asked`, and `typing` while nothing may picture the screen.
  static void mark(String what, {bool holds = true}) {
    final into = Platform.environment['LIMA_TEST_MARKS'] ?? '';
    if (into.isEmpty) return;
    final file = File('$into/$what');
    if (holds) {
      file.createSync(recursive: true);
    } else if (file.existsSync()) {
      file.deleteSync();
    }
  }
}

/// Pumps until [done] holds, at the latest at [by]; fails with what [asked] says then, and where [by] has passed already
/// whatever [done] says, so that nothing passes after its time.
///
/// A line a minute goes to the log meanwhile: the job ends a test that says nothing for long.
Future<void> untilBy(WidgetTester tester, DateTime by, bool Function() done, {required String Function() asked}) async {
  final since = Stopwatch()..start();
  var told = 0;
  while (true) {
    if (DateTime.now().isAfter(by)) fail('after ${since.elapsed.inSeconds} s the time is over for: ${asked()}');
    if (done()) return;
    if (since.elapsed.inMinutes > told) {
      told = since.elapsed.inMinutes;
      debugPrint('$told min: waiting for ${asked()}');
    }
    await pumpFor(tester, const Duration(milliseconds: 400));
  }
}

/// [within] from now, but no later than the scenarios after the setup have to be done.
DateTime soon(Duration within) {
  final by = DateTime.now().add(within);
  final last = LimaRun.worksUntil;
  return last != null && last.isBefore(by) ? last : by;
}

/// Runs [body] while nothing is pictured, by the steps or by the job, and empties the terminal [clear] before the next
/// picture may be, whether [body] held or not.
Future<void> withoutPictures(WidgetTester tester, Future<void> Function() body, {required Terminal clear}) async {
  noPictures = true;
  LimaRun.mark('typing');
  // A picture of the screen that had begun is done by then.
  await pumpFor(tester, const Duration(seconds: 2));
  try {
    await body();
  } finally {
    // The program may still write: where the passphrase stands there again, pictures stay off for good.
    clear.write('\x1b[?1049l\x1b[2J\x1b[3J\x1b[H');
    await pumpFor(tester, const Duration(seconds: 1));
    if (!clear.buffer.getText().contains(LimaRun.passphrase)) {
      noPictures = false;
      LimaRun.mark('typing', holds: false);
    }
  }
}

/// Whether something with the key [key] is on screen.
bool isThere(String key) => find.byKey(Key(key)).evaluate().isNotEmpty;

/// Presses [what] once it shows, scrolled into view first.
Future<void> press(WidgetTester tester, Finder what) async {
  await pumpUntil(tester, () => what.evaluate().isNotEmpty, timeout: const Duration(minutes: 1), what: '$what');
  await tester.ensureVisible(what.last);
  await pumpFor(tester);
  await tester.tap(what.last);
  await pumpFor(tester);
}

/// The words of the text keyed [key], or of the texts in it; empty where there is none.
String wordsOf(String key) => find
    .descendant(of: find.byKey(Key(key)), matching: find.byType(SelectableText), matchRoot: true)
    .evaluate()
    .map((each) => (each.widget as SelectableText).data)
    .nonNulls
    .join('\n');

/// What the checks found, what the setup does now, why it stopped, and the last lines of what it ran where they show.
String saidByTheSetup() => [
  for (final finding in find.byWidgetPredicate(_isAFinding).evaluate()) (finding.widget as SelectableText).data ?? '',
  for (final doing in find.byKey(const Key('setup-doing')).evaluate()) (doing.widget as Text).data ?? '',
  wordsOf('setup-stopped'),
  wordsOf('setup-said').split('\n').reversed.take(12).toList().reversed.join(' / '),
].where((each) => each.isNotEmpty).join(' -- ');

bool _isAFinding(Widget widget) => switch (widget) {
  SelectableText(key: ValueKey<String>(:final value)) => value.startsWith('lima-finding '),
  _ => false,
};

/// The machines the window watches.
Future<Machines> theMachines() async => (await app.porelo()).machines;

/// The VM made here as the window lists it. It is waited for: a window just opened looks for it after its first picture.
Future<Machine> theVm(WidgetTester tester) async {
  final machines = await theMachines();
  Machine? vm() => machines.all.where((each) => each.isLima && each.vm == limaVmName).firstOrNull;
  await untilBy(
    tester,
    soon(const Duration(minutes: 1)),
    () => vm() != null,
    asked: () => 'the VM $limaVmName listed; only these are: ${machines.all.map((each) => each.name).join(', ')}',
  );
  return vm()!;
}

/// Waits, at most [within], until the window is connected to the VM.
Future<void> untilTheVmAnswers(WidgetTester tester, Duration within) async {
  final machines = await theMachines();
  final vm = await theVm(tester);
  FleetModel? fleet() => machines.watching(vm);
  await untilBy(
    tester,
    soon(within),
    () => fleet()?.reachability == Reachability.connected,
    asked: () => 'connected to $limaVmName; it is ${fleet()?.reachability.name}, ${fleet()?.notNow?.message}',
  );
}

/// Opens the page of the VM from the side bar.
Future<void> toThePageOfTheVm(WidgetTester tester) async {
  final name = (await theVm(tester)).name;
  await switchTo(tester, name);
  await pumpUntil(tester, () => isThere('machine-page $name'), what: 'the page of $name');
}

/// Runs `limactl` with [arguments], at most [most] and no longer than the scenarios have; fails with what it said.
Future<void> limactl(List<String> arguments, {required Duration most}) async {
  final within = soon(most).difference(DateTime.now());
  if (within <= Duration.zero) fail('the time of the scenarios is over before limactl ${arguments.join(' ')}');
  final process = await Process.start('limactl', arguments);
  await process.stdin.close();
  final said = Future.wait([
    process.stdout.transform(systemEncoding.decoder).join(),
    process.stderr.transform(systemEncoding.decoder).join(),
  ]);
  final code = await process.exitCode.timeout(
    within,
    onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      return -1;
    },
  );
  if (code == -1) fail('limactl ${arguments.join(' ')} did not end within ${within.inSeconds} s');
  if (code != 0) fail('limactl ${arguments.join(' ')} ended with $code: ${(await said).join(' ').trim()}');
}
