import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/hidden_values.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/notifications.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/ui/hides_addresses.dart';

import '../features/step/i_choose.dart';
import '../features/step/i_go_on.dart';
import '../features/step/i_open_the_machine_dialog.dart';
import '../features/step/i_say_it_is_called.dart';
import '../features/support/world.dart';
import '../support/real_letters.dart';

/// The whole window, played with one address and with another of the same form: while addresses are hidden, each frame
/// is the same picture.
void main() {
  const one = '203.0.113.10';
  const other = '198.7.100.55';

  setUpAll(loadRealLetters);

  late List<Uint8List> shots;

  Future<void> shot(WidgetTester tester) async {
    // ignore: invalid_use_of_protected_member
    final layer = tester.binding.renderViews.first.layer! as OffsetLayer;
    await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & const Size(1280, 800));
      shots.add((await image.toByteData())!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> frames(WidgetTester tester, [int count = 6]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      await shot(tester);
    }
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await frames(tester);
    await World.settle(tester);
    await shot(tester);
  }

  /// The wizard of a new machine at [address], from its first step to what the setup script would do.
  Future<void> wizard(WidgetTester tester, String address, {required bool hide}) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.settings.setHideAddresses(hide: hide);
    World.hostKeys.unknown.add('root@$address');
    World.setup.rootLoginFails = 'root@$address: Permission denied (publickey).';
    await iOpenTheMachineDialog(tester);
    await iChoose(tester, 'Yes: I may run commands as root there');
    await iSayItIsCalled(tester, 'the build machine');
    await iChoose(tester, 'A new machine');
    await iGoOn(tester);
    await World.tapInView(tester, 'use-person-identity');
    await World.tapInView(tester, 'setup-next');
    await shot(tester);
    for (var i = 1; i <= address.length; i++) {
      await tester.enterText(find.byKey(const Key('new-host')), address.substring(0, i));
      await tester.pump();
      await shot(tester);
    }
    await tap(tester, 'try-root-login');
    expect(find.text('Trust $address?'), findsOneWidget);
    await tap(tester, 'host-key-accept');
  }

  // Two windows in one test share what the test lets go of at its end, so each address has a test of its own.
  final played = <(String, bool), List<Uint8List>>{};
  for (final hide in [true, false]) {
    for (final address in [one, other]) {
      testWidgets('the wizard is played with $address, ${hide ? 'hidden' : 'shown'}', (tester) async {
        shots = played[(address, hide)] = [];
        await wizard(tester, address, hide: hide);
        expect(World.setup.rootLogins.single.host, address, reason: 'ssh is given what was typed');
      });
    }
  }

  /// The first frame in which the two addresses give another picture, and where in it; null where none does.
  String? difference({required bool hide}) {
    final first = played[(one, hide)]!;
    final second = played[(other, hide)]!;
    expect(second, hasLength(first.length));
    expect(first, isNotEmpty);
    for (var i = 0; i < first.length; i++) {
      for (var at = 0; at < first[i].length; at++) {
        if (first[i][at] != second[i][at]) return 'frame $i at ${at ~/ 4 % 1280}, ${at ~/ 4 ~/ 1280}';
      }
    }
    return null;
  }

  // Harm: a recording of the setup of a server shows its address, if only for one frame.
  test('the wizard shows nothing of the address in any frame', () {
    expect(difference(hide: false), isNotNull, reason: 'the two look different while nothing is hidden');
    expect(difference(hide: true), isNull);
  });

  // Harm: the person cannot tell whether a recording is safe, or has to choose it again at every start.
  testWidgets('Options holds one entry for it, marked while it is on', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.tapInView(tester, 'options-menu');
    final entry = find.widgetWithText(MenuItemButton, 'Hide addresses');
    Finder mark() => find.descendant(of: entry, matching: find.byIcon(Icons.check));
    expect(entry, findsOneWidget);
    expect(mark(), findsNothing);
    await tester.tap(entry);
    await World.settle(tester);
    expect(World.settings.hideAddresses, isTrue);
    await World.tapInView(tester, 'options-menu');
    expect(mark(), findsOneWidget);
  });

  test('the choice is off at first and kept for the next start', () async {
    final store = MemorySettingsStore({'form': settingsForm});
    final first = Settings(store);
    await first.load();
    expect(first.hideAddresses, isFalse);
    await first.setHideAddresses(hide: true);
    final next = Settings(store);
    await next.load();
    expect(next.hideAddresses, isTrue);
  });

  // Harm: the desktop draws the address over the recorded window.
  testWidgets('a notification leaves the address out while it is on', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    hiddenValues.keep([one]);
    for (final hide in [false, true]) {
      await World.settings.setHideAddresses(hide: hide);
      World.operations.run(
        title: 'Reaching $one ($hide)',
        output: Stream<Object>.error(Exception('ssh: connect to host $one port 22')),
      );
      await World.settle(tester);
      expect(World.notifier.raised.last.urgency, Urgency.finishedBadly);
      expect('${World.notifier.raised.last.title} ${World.notifier.raised.last.body}'.contains(one), !hide);
    }
  });

  // Harm: hiding covers a machine only while it is in the list, or only one added after it was switched on.
  testWidgets('a saved machine counts, also one forgotten before hiding was switched on', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final machines = tester.widget<HidesAddresses>(find.byType(HidesAddresses)).machines;
    await machines.add(
      const Machine(
        name: 'saved',
        socketPath: '/tmp/none.sock',
        remoteSocket: '/run/none.sock',
        host: 'agent@192.0.2.77',
      ),
    );
    await World.settle(tester);
    await machines.forget(machines.all.firstWhere((machine) => machine.name == 'saved'));
    await World.settle(tester);
    await World.settings.setHideAddresses(hide: true);
    await World.settle(tester);
    expect(hiddenValues.without('it was at 192.0.2.77'), 'it was at (hidden)');
  });
}
