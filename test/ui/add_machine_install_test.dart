import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/pty.dart' show PtyRefused, SessionChannel;
import 'package:porelo_frontend/src/app/root_there.dart' show ToRoot;
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart';
import 'package:porelo_frontend/src/ui/theme.dart';
import 'package:xterm/xterm.dart' show TerminalView;

import '../support/install_stand_in.dart';
import '../support/machine_look_stand_in.dart';
import '../support/real_letters.dart';

void main() {
  setUpAll(loadRealLetters);

  final terminals = <_Terminal>[];
  final refusals = <String>[];
  setUp(() {
    terminals.clear();
    refusals.clear();
  });

  /// Goes on, once nothing moves; the bar of a long work never stops, so this waits for no settling.
  Future<void> press(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// The wizard for a machine over SSH, at *Check and start*.
  Future<Future<Machine?>> toTheReview(WidgetTester tester, InstallStandIn install, {MachineStandIn? there}) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final adding = AddMachine()
      ..address = '203.0.113.10'
      ..login = 'rowan'
      ..name = 'build'
      ..use = MachineUse.workedOn
      ..wantAgent('porelo-agent-pi', wanted: true);
    addTearDown(adding.dispose);
    final machine = there ?? MachineStandIn();
    late Future<Machine?> added;
    await tester.pumpWidget(
      MaterialApp(
        theme: PoreloTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => added = showDialog<Machine>(
              context: context,
              builder: (_) => AddMachineWizard(
                adding: adding,
                desk: LinuxDesk(const {}),
                onMachine: install.onMachine,
                inTheVm: install.inTheVm,
                looking: ({required login, destination}) => machine.look(login: login, destination: destination),
                openTerminal: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
                  if (refusals.isNotEmpty) throw PtyRefused(refusals.removeAt(0));
                  terminals.add(_Terminal([executable, ...arguments], echo: echo));
                  return terminals.last;
                },
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await press(tester, 'wizard-next');
    }
    expect(find.byKey(const Key('wizard-install')), findsOneWidget);
    return added;
  }

  bool canInstall(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('wizard-install'))).onPressed != null;

  testWidgets('from the start to the machine opened, with the passphrase typed in between', (tester) async {
    final install = InstallStandIn()..network = '"state":"UNKNOWN","detail":"no task image is built here yet, so"';
    install.setup
      ..prints(['== the packages Porelo shells out to ==', '== Porelo =='], 0)
      ..held = Completer<void>();
    final added = await toTheReview(tester, install);
    expect(install.asked, isEmpty, reason: 'nothing is asked for before the yes');

    await press(tester, 'wizard-install');
    expect(find.text('The packages Porelo needs are installed'), findsOneWidget);
    expect(find.text('Installing Porelo…'), findsOneWidget);
    expect(find.byKey(const Key('wizard-back')), findsNothing, reason: 'no answer can change any more');
    expect(terminals, isEmpty);

    install.setup.held!.complete();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Porelo is installed'), findsOneWidget);
    expect(terminals.single.command, ['echo', 'marker'], reason: 'the terminal opens by itself, once');

    install.slots = 1;
    terminals.single.end();
    await tester.pumpAndSettle();
    expect(find.text('Porelo runs on build.'), findsOneWidget);
    for (final done in ['Porelo is installed and runs', 'The vault is set up', 'Pi is installed']) {
      expect(find.text(done), findsOneWidget);
    }
    expect(find.textContaining('There is nothing to do now.'), findsOneWidget);
    expect(find.byIcon(Icons.help_outline), findsNothing, reason: 'nothing is asked of the person');
    await tester.tap(find.byKey(const Key('install-open')));
    await tester.pumpAndSettle();
    expect((await added)?.name, 'build');
    expect(install.asked, [(login: 'rowan', toRoot: ToRoot.sudo, password: '')]);
  });

  // Harm: a person who mistyped the passphrase is asked for it again and never learns why.
  testWidgets('a terminal that failed keeps its last words until the person goes on', (tester) async {
    final install = InstallStandIn();
    install.setup.prints([], 0);
    await toTheReview(tester, install);
    await press(tester, 'wizard-install');
    await tester.pumpAndSettle();
    terminals.single
      ..says('the two did not match - no vault was created\r\n')
      ..end(70);
    await tester.pumpAndSettle();
    final shown = find.byKey(const Key('typed-terminal vault'));
    expect(shown, findsOneWidget);
    expect(tester.widget<TerminalView>(shown).terminal.buffer.getText(), contains('the two did not match'));
    expect(find.byKey(const Key('open-terminal vault')), findsOneWidget);
    final howToType = find.textContaining(RegExp('^(Paste with|What you type)'));
    expect(howToType, findsNothing, reason: 'nothing can be typed there any more');

    await press(tester, 'open-terminal vault');
    await tester.pumpAndSettle();
    expect(terminals, hasLength(2));
    expect(find.byKey(const Key('install-passphrase-check')), findsNothing, reason: 'it runs');
    expect(howToType, findsNWidgets(2));
    terminals.last.end(70);
    await tester.pumpAndSettle();
    await press(tester, 'install-passphrase-check');
    await tester.pumpAndSettle();
    expect(shown, findsNothing);
    expect(find.text('There is no vault yet. Choose its passphrase in the terminal.'), findsOneWidget);
  });

  // Harm: a machine without a vault passes for ready, or its terminal opens again and again.
  testWidgets('a terminal closed without a passphrase leaves the machine not ready, to be asked again', (tester) async {
    final install = InstallStandIn();
    install.setup.prints([], 0);
    await toTheReview(tester, install);
    await press(tester, 'wizard-install');
    await tester.pumpAndSettle();
    terminals.single.end();
    await tester.pumpAndSettle();
    expect(find.text('There is no vault yet. Choose its passphrase in the terminal.'), findsOneWidget);
    expect(find.byKey(const Key('install-open')), findsNothing);
    expect(terminals, hasLength(1));

    await press(tester, 'install-passphrase-again');
    await tester.pumpAndSettle();
    expect(terminals, hasLength(2));
    install.slots = 1;
    terminals.last.end();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-open')), findsOneWidget);
  });

  // Harm: a passphrase pasted while the connection is made stands on the screen, and in what can be scrolled back to.
  testWidgets('the terminal for the passphrase draws nothing typed before its program asks', (tester) async {
    final install = InstallStandIn();
    install.setup.prints([], 0);
    await toTheReview(tester, install);
    await press(tester, 'wizard-install');
    await tester.pumpAndSettle();
    expect(terminals.single.echo, isFalse);
  });

  // Harm: the installation waits for ever on a terminal that never opened, and nobody learns why.
  testWidgets('a terminal that cannot be started says why, and can be tried again', (tester) async {
    refusals.add('the machine would not open a terminal');
    final install = InstallStandIn();
    install.setup.prints([], 0);
    await toTheReview(tester, install);
    await press(tester, 'wizard-install');
    await tester.pumpAndSettle();
    expect(find.textContaining('the machine would not open a terminal'), findsOneWidget);
    expect(terminals, isEmpty);

    await press(tester, 'install-reach-again');
    await tester.pumpAndSettle();
    install.slots = 1;
    terminals.single.end();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-open')), findsOneWidget);
  });

  testWidgets('a lost connection is said, and gone on with, without starting anew', (tester) async {
    final install = InstallStandIn();
    install.setup
      ..prints(['== Porelo =='], null)
      ..prints([], 0);
    await toTheReview(tester, install);
    await press(tester, 'wizard-install');
    expect(find.textContaining('The setup goes on there without this window.'), findsOneWidget);
    await press(tester, 'install-reconnect');
    await tester.pumpAndSettle();
    expect(terminals, hasLength(1));
    expect(install.setup.started, hasLength(1));
  });

  testWidgets('a setup that failed shows why with its output, and can be tried again', (tester) async {
    final install = InstallStandIn();
    install.setup
      ..prints(['== Porelo ==', 'E: a package is broken'], 5)
      ..prints([], 0);
    await toTheReview(tester, install);
    await press(tester, 'wizard-install');
    expect(find.byKey(const Key('install-problem')), findsOneWidget);
    expect(find.textContaining('E: a package is broken'), findsOneWidget, reason: 'the output opens by itself');
    await press(tester, 'install-again');
    await tester.pumpAndSettle();
    expect(install.setup.started, hasLength(2));
    expect(terminals, hasLength(1));
  });

  // Harm: the reason of a stop stands some hundred lines below what a person sees.
  testWidgets('the output of a setup that failed opens at its end', (tester) async {
    final install = InstallStandIn();
    install.setup.prints([for (var i = 0; i < 300; i++) 'Reading $i', 'E: a package is broken'], 5);
    await toTheReview(tester, install);
    await press(tester, 'wizard-install');
    final shown = tester.getRect(find.byKey(const Key('following-output')));
    final lines = tester.getRect(find.textContaining('E: a package is broken'));
    expect(lines.height, greaterThan(shown.height));
    expect(lines.bottom, inInclusiveRange(shown.bottom - 20, shown.bottom));
    expect(find.byKey(const Key('install-problem')).hitTestable(), findsOneWidget);
  });

  // Harm: a person who came in over a VPN is told only that something failed, and the way out, another address or
  // another use, cannot be taken any more.
  testWidgets('a refusal of the setup script stands there whole, and what was answered can be changed', (tester) async {
    const why =
        "you came in through 'wg0', a tunnel that ends on this server; closed, it would let nobody in any more, you "
        "included. Log in through the server's own address and run this again";
    final install = InstallStandIn();
    install.setup
      ..prints(['== whether this server can be closed ==', 'porelo-setup: $why', 'The server was not closed.'], 5)
      ..prints([], 0);
    await toTheReview(tester, install);
    await press(tester, 'wizard-install');
    expect(find.textContaining(why), findsWidgets);
    for (final (step, change) in [('review', null), ('gets', null), ('use', 'machine-use ownServer')]) {
      await press(tester, 'wizard-back');
      await tester.pumpAndSettle();
      if (change != null) await press(tester, change);
      expect(find.byKey(const Key('wizard-install')), step == 'review' ? findsOneWidget : findsNothing);
    }
    await press(tester, 'wizard-next');
    await press(tester, 'wizard-next');
    await press(tester, 'wizard-install');
    await tester.pumpAndSettle();
    expect(install.setup.started, hasLength(2), reason: 'a run of its own, not the one that was refused');
    expect(terminals, hasLength(1));
  });

  // Harm: the installation starts, waits for a password nobody is asked for, and says only that it failed.
  testWidgets('where sudo asks for a password, the person is asked before anything runs', (tester) async {
    final install = InstallStandIn();
    install.setup.prints([], 0);
    await toTheReview(tester, install, there: MachineStandIn(sudo: (1, 'sudo: a password is required')));
    expect(canInstall(tester), isFalse);
    final field = find.byKey(const Key('sudo-password'));
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.enterText(field, 'marker');
    await tester.pump();
    await press(tester, 'wizard-install');
    await tester.pumpAndSettle();
    expect(install.asked, [(login: 'rowan', toRoot: ToRoot.sudoWithPassword, password: 'marker')]);
    expect(field, findsNothing, reason: 'it is not needed any more');
  });

  // Harm: the password of one machine is handed to the sudo of another.
  testWidgets('a password typed for one login is gone once another is named', (tester) async {
    final install = InstallStandIn();
    await toTheReview(tester, install, there: MachineStandIn(sudo: (1, 'sudo: a password is required')));
    await tester.enterText(find.byKey(const Key('sudo-password')), 'marker');
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await press(tester, 'wizard-back');
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byKey(const Key('machine-login')), 'ubuntu');
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await press(tester, 'wizard-next');
      await tester.pumpAndSettle();
    }
    expect(tester.widget<TextField>(find.byKey(const Key('sudo-password'))).controller!.text, isEmpty);
    expect(canInstall(tester), isFalse);
  });
}

/// A terminal whose command ends when a test says so.
class _Terminal implements SessionChannel {
  _Terminal(this.command, {required this.echo});

  final List<String> command;
  final bool echo;
  final _output = StreamController<List<int>>.broadcast();
  final _ended = Completer<int>();

  void end([int code = 0]) => _ended.complete(code);

  void says(String text) => _output.add(utf8.encode(text));

  @override
  Stream<List<int>> get output => _output.stream;

  @override
  void send(String input) {}

  @override
  void resize({required int columns, required int rows}) {}

  @override
  Future<int> get ended => _ended.future;

  @override
  Future<void> close() async {}
}
