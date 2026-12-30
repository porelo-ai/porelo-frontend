import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
      // This Mac is chosen already.
      await press(tester, find.byKey(const Key('wizard-next')));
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
      await press(tester, find.byKey(const Key('wizard-next')));
      // The work of these scenarios is the stub's, which no package brings; the wizard asks for one agent.
      await press(tester, find.byKey(const Key('setup-agent porelo-agent-claude')));
      await press(tester, find.byKey(const Key('wizard-next')));
      await press(tester, find.byKey(const Key('wizard-install')));
      await untilBy(
        tester,
        DateTime.now().add(LimaRun.making),
        () => isThere('install-problem') || wordsOf('install-line 0') == 'The VM is made',
        asked: () => 'the VM made; ${saidByTheSetup()}',
      );
      if (isThere('install-problem')) fail(saidByTheSetup());
    });
