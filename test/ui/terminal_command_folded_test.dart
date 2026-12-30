import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/vault_unlock.dart';
import 'package:porelo_frontend/src/ui/unlock_terminal.dart';
import 'package:porelo_frontend/src/app/pty.dart';

import '../features/support/world.dart';

/// A program that waits at its prompt until it is closed.
class _Waits implements SessionChannel {
  final _output = StreamController<List<int>>.broadcast();
  final _ended = Completer<int>();

  @override
  Stream<List<int>> get output => _output.stream;

  @override
  void send(String input) {}

  @override
  void resize({required int columns, required int rows}) {}

  @override
  Future<int> get ended => _ended.future;

  @override
  Future<void> close() async {
    if (!_ended.isCompleted) _ended.complete(0);
  }
}

Future<void> _open(WidgetTester tester, Future<void> Function(BuildContext context) run) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(1280, 800);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(onPressed: () => unawaited(run(context)), child: const Text('Open')),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await World.settle(tester);
}

final _command = find.byKey(const Key('unlock-command'));

Future<void> _fold(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('unlock-show-command')));
  await World.settle(tester);
}

void main() {
  final machine = Machine.local(environment: const {});

  // Harm: a person asked for a passphrase reads a script of this window's own and cannot tell what it does.
  testWidgets('opening the vault shows its command only when asked, as a person would type it', (tester) async {
    await _open(
      tester,
      (context) => unlockInATerminal(
        context,
        machine: machine,
        command: unlockCommandFor(machine)!,
        open: (executable, arguments, {columns = 80, rows = 24, echo = true}) => _Waits(),
      ),
    );
    expect(_command, findsNothing);
    expect(find.textContaining('attempt='), findsNothing);

    await _fold(tester);
    expect(tester.widget<SelectableText>(_command).data, 'porelo vault unlock');

    await _fold(tester);
    expect(_command, findsNothing);
  });

  // Harm: a terminal waiting for a passphrase says it is at work, so the person waits as well.
  testWidgets('a terminal says it is at work only where its caller knows that', (tester) async {
    Future<void> run(BuildContext context, {String? working}) => runInATerminal(
      context,
      title: 'Run',
      explanation: 'It runs.',
      machine: machine,
      command: const ['porelo', 'vault', 'init'],
      stillWorking: working,
      open: (executable, arguments, {columns = 80, rows = 24, echo = true}) => _Waits(),
    );
    await _open(tester, run);
    expect(find.byKey(const Key('unlock-working')), findsNothing);
    expect(_command, findsNothing);
    await _fold(tester);
    expect(tester.widget<SelectableText>(_command).data, 'porelo vault init');

    await tester.pumpWidget(const SizedBox());
    await _open(tester, (context) => run(context, working: 'It builds an image.'));
    expect(find.text('It builds an image.'), findsOneWidget);
  });
}
