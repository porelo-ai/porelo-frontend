import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart';

import '../support/e2e.dart';
import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: I set Porelo up in that VM with a passphrase made for this run
///
/// An agent is chosen since the setup asks for one; the work of these scenarios is the stub's, which no package brings.
Future<void> iSetPoreloUpInThatVmWithAPassphraseMadeForThisRun(WidgetTester tester) =>
    played(tester, 'lima-porelo The window sets Porelo up in it', () async {
      final by = DateTime.now().add(LimaRun.settingUp);
      await press(tester, find.byKey(const Key('setup-agent porelo-agent-claude')));
      await press(tester, find.byKey(const Key('setup-install')));
      final view = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TerminalView));
      await untilBy(
        tester,
        by,
        () => view.evaluate().isNotEmpty || isThere('setup-stopped'),
        asked: () => 'the terminal of porelo setup; ${saidByTheSetup()}',
      );
      if (view.evaluate().isEmpty) fail(saidByTheSetup());
      final terminal = tester.widget<TerminalView>(view.last).terminal;
      // Nothing typed there shows; were it echoed after all, it still reaches no line of the log.
      String shown() {
        final lines = terminal.buffer.getText().replaceAll(LimaRun.passphrase, '<the passphrase>').split('\n');
        return lines.where((each) => each.trim().isNotEmpty).toList().reversed.take(8).toList().reversed.join(' / ');
      }

      // Were the passphrase echoed, a picture would show it: none is taken from here on, and the terminal is emptied
      // before the next, that of a failure in here too.
      await withoutPictures(tester, clear: terminal, () async {
        for (final asks in const ['New vault passphrase:', 'New vault passphrase again:']) {
          await untilBy(
            tester,
            by,
            () => terminal.buffer.getText().contains(asks) || isThere('unlock-ended'),
            asked: () => '"$asks" in the terminal; it shows: ${shown()}',
          );
          if (isThere('unlock-ended')) fail('porelo setup ended before it asked "$asks"; it shows: ${shown()}');
          // It has started the daemon by then: what tells whose fault a daemon is that does not answer.
          LimaRun.mark('setup-asked');
          terminal.textInput(LimaRun.passphrase);
          terminal.keyInput(TerminalKey.enter);
          await pumpFor(tester, const Duration(seconds: 1));
        }
        await untilBy(
          tester,
          by,
          () => isThere('unlock-ended'),
          asked: () => 'the end of porelo setup; it shows: ${shown()}',
        );
        // Never as `contains`, whose failure prints both.
        if (terminal.buffer.getText().contains(LimaRun.passphrase)) fail('the terminal showed the passphrase typed');
      });
      await press(tester, find.byKey(const Key('unlock-done')));
      await untilBy(
        tester,
        by,
        () => isThere('setup-open'),
        asked: () => 'the VM ready to be watched; ${saidByTheSetup()}',
      );
      LimaRun.setupEnded();
    });
