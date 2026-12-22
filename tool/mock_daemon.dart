// Runs the mock backend on its own, so the interface can be worked on with no daemon.
// ignore_for_file: avoid_print - this is a command-line tool; printing is its output.
//
// Usage: dart tool/mock_daemon.dart [situation] [socket] [project bundle verified-commit]
//
//   dart tool/mock_daemon.dart
//   flutter run -d linux
//
// The interface shows a running mock as the machine "mock", beside any it has stored, and never
// stores it. PORELO_SOCKET moves where it looks.
//
// A second one, to try reaching several machines at once — the interface watches all of them,
// lists each on the rail, and acts on the one whose place is open:
//
//   dart tool/mock_daemon.dart work /tmp/porelo-elsewhere.sock
//
// What it answers is MockMachine, which the tests hold to the same behavior. This file is only
// the socket, the situation and the keyboard.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_contracts_daemon/egress.dart' show PromptsAnswer;
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// A name that does not move between runs, so the command to open the interface does not either.
const _defaultSocket = '/tmp/porelo-mock.sock';

Future<void> main(List<String> args) async {
  final situation = args.isEmpty ? 'work' : args.first;
  final stableSocket = args.length > 1 ? args[1] : _defaultSocket;
  if (!MockMachine.situations.containsKey(situation)) {
    stderr.writeln('Unknown situation "$situation". One of:');
    MockMachine.situations.forEach((name, what) => stderr.writeln('  ${name.padRight(16)} $what'));
    // EX_USAGE: the command was wrong, not the mock.
    exitCode = 64;
    return;
  }

  final seededProjects = <({String name, String url, String commit})>[];
  if (args.length > 2) {
    if (args.length != 5 ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$').hasMatch(args[2]) ||
        !File(args[3]).existsSync() ||
        !RegExp(r'^(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})$').hasMatch(args[4])) {
      stderr.writeln('Supply a project name, an existing local bundle and its verified commit.');
      exitCode = 64;
      return;
    }
    seededProjects.add((name: args[2], url: File(args[3]).absolute.path, commit: args[4]));
  }

  final daemon = MockDaemon();
  await daemon.start();
  final machine = MockMachine(daemon, situation: situation, seededProjects: seededProjects);

  // The daemon picks a fresh temporary path every run, which makes the one instruction anybody
  // needs impossible to copy. A link at a stable name fixes that; a unix socket connects through
  // one unchanged.
  _forget(stableSocket);
  Link(stableSocket).createSync(daemon.socketPath);

  // Ctrl-C and a kill by pid end it like ctrl-d; otherwise the socket and its directory outlive it.
  // Watched before the instructions say ctrl-c stops it: a signal sent the moment that is read would
  // otherwise arrive before anything handles it, and end the process with nothing cleaned up.
  final stopped = Completer<void>();
  final signals = <StreamSubscription<ProcessSignal>>[
    for (final signal in <ProcessSignal>[ProcessSignal.sigint, ProcessSignal.sigterm])
      signal.watch().listen((_) {
        if (!stopped.isCompleted) stopped.complete();
      }),
  ];

  print('mock porelod — ${MockMachine.situations[situation]}');
  print('');
  print('  PORELO_SOCKET=$stableSocket flutter run -d linux');
  print('');
  print('  RETURN adds a task and pushes the change');
  print('  b blocks a connection, a allows it, d denies it, x lets it run out');
  if (situation == 'start-waits') print('  f fails the homeserver a start waits on');
  if (situation == 'pull-request') print("  m merges the pull request on the host's forge");
  if (situation == 'central-ahead') print('  t has central refuse the token of the next push, or take it again');
  print('  ctrl-d or ctrl-c stops');

  // Asynchronously, and that is not a style choice: stdin.readLineSync() blocks the isolate, so a
  // daemon that waited on it would accept a connection and then never answer a call. It looks
  // exactly like a hung backend, because it is one.
  var added = 0;
  var blocked = 0;
  PromptsAnswer? asked;
  final typing = stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    switch (line.trim()) {
      case 'f' when situation == 'start-waits':
        machine.failWaitingStart();
      case 't' when situation == 'central-ahead':
        machine.centralRefusesToken = !machine.centralRefusesToken;
        print(machine.centralRefusesToken ? 'central refuses the token now' : 'central takes the token again');
      case 'm' when situation == 'pull-request':
        machine.mergePullRequest();
        print('merged pull request 1 — its row under Needs you closes');
      case 'b':
        asked = machine.blocks('api${++blocked}.example.test:443');
        print('blocked api$blocked.example.test:443 — answer it in the interface');
      case 'x':
        if (asked == null) {
          print('nothing is blocked; press b first');
        } else {
          machine.expires(asked!);
          print('that question ran out — it stays blocked and is never asked again');
        }
      default:
        machine.addTask('porelo-checkout-fix-${++added}', 'checkout');
        print('published ${machine.tasks.length} tasks');
    }
  });
  await Future.any(<Future<void>>[typing.asFuture<void>(), stopped.future]);
  for (final watching in signals) {
    await watching.cancel();
  }
  await typing.cancel();

  await machine.close();
  await daemon.stop();
  _forget(stableSocket);
}

void _forget(String socket) {
  final link = Link(socket);
  if (link.existsSync()) link.deleteSync();
}
