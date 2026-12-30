import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/drive_setup.dart';
import 'package:porelo_frontend/src/app/installation_run.dart' show StartEntry;
import 'package:porelo_frontend/src/app/machine_setup.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/root_way.dart';
import 'package:porelo_frontend/src/ui/further_user_dialog.dart';
import 'package:porelo_frontend/src/ui/setup_parts.dart' show ShellLines;

import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/entry_process.dart';
import '../support/kept_host.dart';

const _machine = Machine(
  name: 'bench',
  socketPath: '/unused/bench.sock',
  host: 'anna@203.0.113.10',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);

/// A machine that answers whether Tresorit's client is there, or does not answer.
class _Drive extends MachineSetup {
  _Drive() : super(home: '/unused');

  String there = 'there';
  int code = 0;
  final asked = <String>[];

  /// Holds every answer back until it is completed.
  Completer<void>? held;

  @override
  Future<ProcessResult> asUser(String alias, String command) async {
    asked.add(command);
    await held?.future;
    if (command.contains('-p status')) return ProcessResult(0, 0, 'Logged in as:\t-\n', '');
    return ProcessResult(0, code, '$there\n', code == 0 ? '' : 'No route to host');
  }
}

/// A program on a machine that says nothing until it is ended.
class _Silent extends EntryProcess {
  _Silent(super.command);

  bool killed = false;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (!killed) end(255);
    return killed = true;
  }
}

Finder _key(String key) => find.byKey(Key(key));

/// A machine that makes the account asked for; [ran] gets each command.
StartEntry _makes(List<List<String>> ran) => (command) async {
  ran.add(command);
  final process = EntryProcess(command);
  if (command.last.endsWith('--inspect')) {
    process.rawLine(
      '{"v":1,"system":{"id":"debian","version":"13","name":"Debian","processor":"x86_64"},"supported":true,'
      '"systemd":true,"accounts":[{"name":"anna"}]}',
    );
  } else if (command.last.endsWith('--show')) {
    process.rawLine('useradd --create-home rowan');
  }
  return process..end(0);
};

Future<void> _asks(WidgetTester tester, Machine machine, {String user = 'rowan'}) async {
  await toTheMachinesPage(tester, machine.name);
  await World.tapInView(tester, 'machine.addUser');
  await tester.enterText(_key('further-user-machine'), 'bench as $user');
  await tester.enterText(_key('further-user-name'), user);
  await World.settle(tester);
}

Future<void> _start(WidgetTester tester, Machine machine) async {
  await World.startBackend(World.work);
  await World.startApp(tester);
  await World.machines.add(machine);
  await World.settle(tester);
}

void main() {
  // Harm: the login found is asked for again each time, though the person proved it already.
  testWidgets('a login that became root is kept with the machine also where no user is added', (tester) async {
    await _start(tester, _machine);
    final ran = <List<String>>[];
    final makes = _makes(ran);
    World.startAsRoot = (command) async =>
        command.contains(_machine.host) ? (EntryProcess(command)..end(RootWay.wantsALogin)) : makes(command);
    await _asks(tester, _machine);
    await World.tapInView(tester, 'further-user-line');
    await tester.enterText(_key('root-login'), 'root');
    await World.tapInView(tester, 'root-login-give');
    expect(_key('further-user-preview'), findsOneWidget);
    await World.tapInView(tester, 'further-user-cancel');
    expect(find.byType(FurtherUserDialog), findsNothing);
    expect(ran.where((each) => each.last.endsWith('--user rowan')), isEmpty);
    expect(World.machines.all.singleWhere((each) => each.name == 'bench').rootLogin, 'root@203.0.113.10');
  });

  // Harm: the account is made on the server whose key is pinned, and its vault on another one the person's own ssh
  // configuration leads to.
  testWidgets('a user added to a server is reached under the host key the server is pinned to', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.settings.rememberHostUp('orchard', signedSetup);
    const server = Machine(
      name: 'orchard',
      kind: 'host',
      hostProject: 'orchard',
      host: 'anna@203.0.113.7',
      remoteSocket: '/run/user/1000/porelo/porelod.sock',
      socketPath: '/unused/o.sock',
    );
    await World.machines.add(server);
    await World.settle(tester);
    final config = File('${World.setup.sshDirectory}/config');
    config.parent.createSync(recursive: true);
    config.writeAsStringSync(
      'Host *\n    HostName 198.51.100.9\n    StrictHostKeyChecking no\n    UserKnownHostsFile /dev/null\n',
    );
    World.startAsRoot = _makes([]);

    Future<void> reachedPinned(String alias) async {
      expect(World.hostKeys.asked, isEmpty, reason: 'no key is taken from the ordinary configuration');
      final read = Process.runSync('ssh', ['-G', '-F', config.path, alias]);
      expect(read.exitCode, 0, reason: '${read.stderr}');
      final settings = {
        for (final line in '${read.stdout}'.split('\n'))
          if (line.contains(' ')) line.substring(0, line.indexOf(' ')): line.substring(line.indexOf(' ') + 1),
      };
      expect(settings['hostname'], signedSetup.givenAddress);
      expect(settings['stricthostkeychecking'], anyOf('true', 'yes'));
      final known = File(settings['userknownhostsfile']!).readAsStringSync();
      expect(known, '${settings['hostkeyalias']} ${signedSetup.givenHostKey}\n');
    }

    // The way to root there writes its pinned key into real files, which the test's clock does not wait for.
    Future<void> isAdded() async {
      await World.tapInView(tester, 'further-user-go');
      for (var i = 0; i < 100 && _key('further-user-ready').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await World.settle(tester);
      }
      expect(_key('further-user-ready'), findsOneWidget);
    }

    World.hostKeys.asked.clear();
    await _asks(tester, server);
    await isAdded();
    await reachedPinned('porelo-bench-as-rowan');
    await World.tapInView(tester, 'further-user-done');
    // The machine added is pinned as the server is, and so is a user added from it.
    final added = World.machines.all.singleWhere((each) => each.name == 'bench as rowan');
    expect(added.host, 'porelo-bench-as-rowan');
    World.hostKeys.asked.clear();
    await _asks(tester, added, user: 'robin');
    await isAdded();
    await reachedPinned('porelo-bench-as-robin');
  });

  // Harm: making the vault is cut off in the middle by the press that looks like the next step.
  testWidgets('the dialog stays while its terminal makes the vault', (tester) async {
    await _start(tester, _machine);
    World.startAsRoot = _makes([]);
    await _asks(tester, _machine);
    await World.tapInView(tester, 'further-user-go');
    await World.tapInView(tester, 'open-terminal vault');
    final terminal = World.terminals.last;
    await tester.tap(_key('further-user-done'), warnIfMissed: false);
    await World.settle(tester);
    expect(terminal.closed, isFalse);
    await tester.binding.handlePopRoute();
    await World.settle(tester);
    expect(terminal.closed, isFalse);
    expect(find.byType(FurtherUserDialog), findsOneWidget);
    expect(find.textContaining('stays open while the terminal runs'), findsOneWidget);
    terminal.endsWith(0);
    await World.settle(tester);
    expect(find.textContaining('stays open while the terminal runs'), findsNothing);
    await World.tapInView(tester, 'further-user-done');
    expect(find.byType(FurtherUserDialog), findsNothing);
  });

  // Harm: a machine that stopped answering holds the window's dialog for good, or is asked on after it closed.
  testWidgets('a question that only reads can be left, which ends it', (tester) async {
    await _start(tester, _machine);
    for (final opens in ['further-user-line', 'further-user-go']) {
      final asked = <_Silent>[];
      World.startAsRoot = (command) async {
        asked.add(_Silent(command));
        return asked.last;
      };
      await _asks(tester, _machine);
      await World.tapInView(tester, opens);
      expect(asked.single.command.last, endsWith('--inspect'));
      await tester.tap(_key('further-user-cancel'), warnIfMissed: false);
      await World.settle(tester);
      expect(find.byType(FurtherUserDialog), findsNothing, reason: opens);
      expect(asked.single.killed, isTrue);
      await tester.pump(const Duration(minutes: 3));
      expect(asked, hasLength(1), reason: 'nothing goes on once it was left');
    }
  });

  // Harm: the person waits for good on a machine that will not answer.
  testWidgets('a question that only reads ends by itself where no answer comes', (tester) async {
    await _start(tester, _machine);
    final asked = <_Silent>[];
    World.startAsRoot = (command) async {
      asked.add(_Silent(command));
      return asked.last;
    };
    await _asks(tester, _machine);
    await World.tapInView(tester, 'further-user-line');
    expect(asked.single.killed, isFalse);
    await tester.pump(const Duration(minutes: 3));
    await World.settle(tester);
    expect(asked.single.killed, isTrue);
    expect(find.textContaining('no answer in time'), findsOneWidget);
    expect(_key('setup-doing'), findsNothing);
  });

  // Harm: a user is added to another machine than the one whose page asked for it, or its address is asked again.
  testWidgets("a further user is added from a machine's page and is watched as a machine of its own", (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.machines.add(_machine);
    await World.settle(tester);
    final ran = <String>[];
    World.startAsRoot = (command) async {
      ran.add(command.last);
      expect(command, contains('anna@203.0.113.10'));
      final process = EntryProcess(command);
      if (command.last.endsWith('--inspect')) {
        process.rawLine(
          '{"v":1,"system":{"id":"debian","version":"13","name":"Debian","processor":"x86_64"},"supported":true,'
          '"systemd":true,"accounts":[{"name":"anna"}]}',
        );
      } else if (command.last.endsWith('--show')) {
        process.rawLine('useradd --create-home rowan');
      }
      return process..end(0);
    };
    await toTheMachinesPage(tester, 'bench');
    await World.tapInView(tester, 'machine.addUser');
    await tester.enterText(find.byKey(const Key('further-user-machine')), 'bench as rowan');
    await tester.enterText(find.byKey(const Key('further-user-name')), 'rowan');
    await World.settle(tester);
    expect(find.text('Add the user'), findsOneWidget);
    expect(find.text('Show what it would do'), findsNothing);
    expect(ran, isEmpty);
    // What runs is folded, and says the very command with what the script would do.
    await World.tapInView(tester, 'further-user-line');
    final line = tester.widget<ShellLines>(find.byKey(const Key('further-user-line-words'))).words;
    expect(line, '/bin/sh /usr/share/porelo/setup/porelo-setup.sh --user rowan');
    expect(find.text('useradd --create-home rowan'), findsOneWidget);
    expect(ran.where((each) => each.endsWith('--user rowan')), isEmpty);
    await World.tapInView(tester, 'further-user-go');
    expect(ran.where((each) => each.endsWith(line)), hasLength(1));
    expect(ran.where((each) => each.endsWith('--user rowan')), hasLength(1));
    expect(find.byKey(const Key('further-user-ready')), findsOneWidget);
    await World.tapInView(tester, 'further-user-done');
    final added = World.machines.all.singleWhere((each) => each.name == 'bench as rowan');
    expect(added.host, 'porelo-bench-as-rowan');
    expect(World.machines.current, added);
  });

  group('the encrypted drive', () {
    late _Drive setup;
    late List<FakeTerminal> terminals;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: DriveDialog(
            machine: 'bench',
            openTerminal: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
              terminals.add(FakeTerminal([executable, ...arguments]));
              return terminals.last;
            },
            find: () async => DriveSetup(machine: _machine, alias: _machine.host, workUser: 'anna', setup: setup),
          ),
        ),
      );
      await World.settle(tester);
    }

    setUp(() {
      setup = _Drive();
      terminals = [];
    });

    // Harm: the sign-in is cut off in the middle by a press on Close.
    testWidgets('the dialog stays while its terminal signs in', (tester) async {
      await open(tester);
      await tester.enterText(find.byKey(const Key('drive-email')), 'anna@example.org');
      await tester.pump();
      await World.tapInView(tester, 'open-terminal drive');
      await tester.tap(find.byKey(const Key('drive-close')), warnIfMissed: false);
      await World.settle(tester);
      expect(terminals.single.closed, isFalse);
      expect(find.textContaining('stays open while the terminal runs'), findsOneWidget);
      terminals.single.endsWith(0);
      await World.settle(tester);
      expect(find.textContaining('stays open while the terminal runs'), findsNothing);
      expect(tester.widget<TextButton>(find.byKey(const Key('drive-close'))).onPressed, isNotNull);
    });

    // Harm: a machine that does not answer holds the dialog open.
    testWidgets('the dialog can be left while the machine is only asked', (tester) async {
      final held = setup.held = Completer<void>();
      await open(tester);
      expect(tester.widget<TextButton>(find.byKey(const Key('drive-close'))).onPressed, isNotNull);
      await tester.pumpWidget(const SizedBox());
      held.complete();
      await World.settle(tester);
      expect(setup.asked, hasLength(1), reason: 'nothing more is asked once it was left');
    });

    // Harm: opened again on a machine that has the client, it is installed a second time over a drive in use.
    testWidgets('a machine that has the client is not offered to install it again', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('drive-install')), findsNothing);
      expect(find.byKey(const Key('drive-email')), findsOneWidget);
      expect(setup.asked.first, contains('test -x'));
    });

    testWidgets('one without it is offered to install it', (tester) async {
      setup.there = 'missing';
      await open(tester);
      expect(find.byKey(const Key('drive-install')), findsOneWidget);
    });

    testWidgets('one that does not answer is offered nothing until it does', (tester) async {
      setup.code = 255;
      await open(tester);
      expect(find.byKey(const Key('drive-install')), findsNothing);
      expect(find.textContaining('No route to host'), findsOneWidget);
      setup.code = 0;
      await tester.tap(find.byKey(const Key('drive-again')));
      await World.settle(tester);
      expect(find.byKey(const Key('drive-email')), findsOneWidget);
    });
  });
}
