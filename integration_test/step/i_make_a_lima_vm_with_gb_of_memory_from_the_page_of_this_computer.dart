import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';
import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: I make a Lima VM with {'5'} GB of memory from the page of this computer
Future<void> iMakeALimaVmWithGbOfMemoryFromThePageOfThisComputer(WidgetTester tester, String memory) =>
    played(tester, 'lima-vm The window makes the VM', () async {
      final machines = await theMachines();
      await pumpUntil(tester, () => machines.all.isNotEmpty, what: 'this computer listed');
      await switchTo(tester, machines.all.first.name);
      await press(tester, find.byKey(const Key('signal.lima')));
      await pumpUntilShown(tester, const Key('machine-name'));
      await tester.enterText(find.byKey(const Key('machine-name')), 'porelo');
      await pumpFor(tester);
      await pumpUntil(
        tester,
        () => isThere('lima-memory'),
        timeout: const Duration(minutes: 1),
        what: 'the offer to make a VM; ${saidByTheSetup()}',
      );
      await tester.enterText(find.byKey(const Key('lima-memory')), memory);
      await pumpFor(tester);
      await press(tester, find.byKey(const Key('lima-show-definition')));
      expect(wordsOf('lima-definition'), contains('memory: ${memory}GiB'));
      await press(tester, find.byKey(const Key('setup-make')));
      await untilBy(
        tester,
        DateTime.now().add(LimaRun.making),
        () => isThere('setup-stopped') || isThere('setup-agent porelo-agent-claude'),
        asked: () => 'the VM made and the setup of Porelo offered; ${saidByTheSetup()}',
      );
      if (isThere('setup-stopped')) fail(saidByTheSetup());
    });
