import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_frontend/src/app/loopback_hold.dart';

/// A window's launch in a process of its own, told by lines what to do with the port file it is given: `take` the
/// charge, wait until it was `asked` to come forward, or `leave`. It ends with its input.
Future<void> main(List<String> arguments) async {
  LoopbackHold? held;
  var asked = Completer<void>();
  stdout.writeln('ready');
  await for (final line in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    switch (line) {
      case 'take':
        asked = Completer<void>();
        final took = await LoopbackHold.take(
          () => asked.isCompleted ? null : asked.complete(),
          arguments.single,
          answersIn: const Duration(seconds: 5),
          patience: const Duration(seconds: 30),
          run: Platform.isMacOS ? Process.run : null,
        );
        held = took.held;
        stdout.writeln(took.unsure ?? (held == null ? 'joined' : 'in charge'));
      case 'asked':
        await asked.future;
        stdout.writeln('asked');
      case 'leave':
        await held?.release();
        held = null;
        stdout.writeln('left');
    }
  }
  exit(0);
}
