import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/wire/backend.dart' show NotNow;

import '../features/support/world.dart';
import '../support/lima.dart';

Future<void> _choose(WidgetTester tester, String field, String words) async {
  await tester.tap(find.byKey(Key(field)));
  await World.settle(tester);
  await tester.tap(find.text(words).last);
  await World.settle(tester);
}

void main() {
  late FakeLima mac;
  setUp(() {
    final before = desk;
    desk = MacDesk({...Platform.environment, 'HOME': '/Users/alice', 'XDG_CACHE_HOME': '/Users/alice/.cache'});
    addTearDown(() => desk = before);
    mac = FakeLima()
      ..vms = {'default': 'Running', 'work': 'Running', 'lab': 'Stopped'}
      ..withPorelo = {'default', 'work'};
    World.lima = mac.lima;
    addTearDown(() => World.lima = null);
  });

  // Harm: a stopped VM, or one chosen after the checks of another, is listed as a machine nobody checked, or under
  // the host key of the other one.
  testWidgets('only a VM that passed every check can be watched, and it is kept with its key', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    World.shell.goTo(Section.machines);
    await World.settle(tester);
    await tester.tap(find.byTooltip('Watch another machine…').first);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('machine-name')), 'my VM');
    await World.settle(tester);
    await _choose(tester, 'machine-admin', 'Yes: I may run commands as root there');
    await _choose(tester, 'machine-kind-choice', 'A Lima VM on this Mac');
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);
    final watch = find.widgetWithText(FilledButton, 'Watch it');
    bool offered() => tester.widget<FilledButton>(watch).onPressed != null;

    await _choose(tester, 'lima-vm', 'work — running');
    expect(offered(), isFalse, reason: 'chosen, not checked');
    await World.tapInView(tester, 'lima-check');
    expect(offered(), isTrue);
    await _choose(tester, 'lima-vm', 'lab — stopped');
    expect(offered(), isFalse, reason: 'the checks were those of another VM');
    await World.tapInView(tester, 'lima-check');
    expect(offered(), isFalse, reason: 'a stopped VM');

    await _choose(tester, 'lima-vm', 'work — running');
    await World.tapInView(tester, 'lima-check');
    await tester.tap(watch);
    await World.settle(tester);
    expect(World.machines.all.last, Machine.lima(name: 'my VM', vm: 'work', hostKey: FakeLima.key));
  });

  // Harm: another program on the Mac that answers in the VM's place is trusted without the person's yes.
  testWidgets('another key is taken only by the button that says so', (tester) async {
    await World.startBackend([]);
    World.backend.absent = const NotNow('default answers with another host key.', anotherKey: true);
    await World.startApp(tester);
    World.shell.openMachine(World.machines.all.first);
    await World.settle(tester);
    mac.answersWith = FakeLima.otherKey;

    Future<void> answer(String button) async {
      await tester.tap(find.text('Look at the new key…'));
      await World.settle(tester);
      await tester.tap(find.byKey(Key(button)));
      await World.settle(tester);
    }

    await answer('host-key-refuse');
    expect(World.machines.all.first.hostKey, FakeLima.key);
    await answer('host-key-accept');
    expect(World.machines.all.first.hostKey, FakeLima.otherKey);
  });
}
