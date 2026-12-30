// Lima runs on a Mac alone, and its stand-in answers with a POSIX system's paths.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/session.dart' show copyToClipboard;
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart';

import '../features/support/world.dart';
import '../support/install_stand_in.dart';
import '../support/lima_stand_in.dart';
import '../support/real_letters.dart';

/// The step *The VM* of *Add a machine*, against a `limactl` that does what it is told.
void main() {
  setUpAll(loadRealLetters);

  late Directory home;
  late LimaStandIn mac;
  final answered = <Machine?>[];
  setUp(() {
    home = Directory.systemTemp.createTempSync('porelo-lima-');
    mac = LimaStandIn(home.path);
    answered.clear();
  });
  tearDown(() => home.deleteSync(recursive: true));

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await World.settle(tester);
  }

  Future<void> show(
    WidgetTester tester, {
    List<String> taken = const <String>[],
    Set<String> watched = const <String>{},
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final adding = AddMachine(place: MachinePlace.here, taken: taken);
    addTearDown(adding.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            key: const Key('open'),
            onPressed: () async => answered.add(
              await showDialog<Machine>(
                context: context,
                builder: (_) => AddMachineWizard(
                  adding: adding,
                  onMachine: InstallStandIn().onMachine,
                  inTheVm: InstallStandIn().inTheVm,
                  desk: MacDesk(const {}),
                  limaSetup: mac.setup,
                  watchedVms: watched,
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tap(tester, 'open');
    await tap(tester, 'wizard-next');
  }

  bool canGoOn(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('wizard-next'))).onPressed != null;
  bool isAsked(String key) => find.byKey(Key(key)).evaluate().isNotEmpty;
  Iterable<String> changing() => mac.ran.where((line) => RegExp('^(create|start|stop|delete)').hasMatch(line));

  // Harm: a VM made before the person said yes to it, or with memory they did not leave or type.
  testWidgets('half of the memory is proposed, a refused number is not gone on with, and nothing is made', (
    tester,
  ) async {
    await show(tester);
    expect(tester.widget<TextField>(find.byKey(const Key('lima-memory'))).controller!.text, '16');
    await tester.enterText(find.byKey(const Key('lima-memory')), '64');
    await World.settle(tester);
    expect(find.text('This Mac has 32 GB.'), findsOneWidget);
    expect(canGoOn(tester), isFalse);
    await tester.enterText(find.byKey(const Key('lima-memory')), '12');
    await World.settle(tester);
    await tap(tester, 'lima-show-definition');
    expect(find.textContaining('memory: 12GiB'), findsOneWidget);
    await tap(tester, 'wizard-next');
    expect(isAsked('lima-memory'), isFalse, reason: 'the next step');
    expect(changing(), isEmpty);
    await tap(tester, 'wizard-back');
    expect(tester.widget<TextField>(find.byKey(const Key('lima-memory'))).controller!.text, '12');
  });

  // Harm: two machines that share one connection, since their names make the same path.
  testWidgets('the next free name is proposed, and one on the list is refused', (tester) async {
    await show(tester, taken: ['Porelo', 'Porelo 2']);
    expect(find.text('Porelo 3'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('machine-name')), 'Porelo-2');
    await World.settle(tester);
    expect(find.text('A machine called Porelo 2 is on the list already.'), findsOneWidget);
    expect(canGoOn(tester), isFalse);
  });

  testWidgets('without Lima the line that installs it is shown, and it is looked for again', (tester) async {
    mac.installed = false;
    await show(tester);
    expect(find.text('brew install lima'), findsOneWidget);
    expect(isAsked('wizard-next'), isFalse);
    mac.installed = true;
    await tap(tester, 'setup-look-again');
    expect(isAsked('lima-memory'), isTrue);
  });

  // Harm: Porelo set up a second time over one that runs, or a VM of the person's changed by being looked at.
  testWidgets('a VM Porelo runs in is only added, with its key', (tester) async {
    mac
      ..status['work'] = 'Running'
      ..status['old'] = 'Running'
      ..porelo = true
      ..isSetUp = true
      ..daemon = true;
    await show(tester, watched: {'old'});
    expect(isAsked('setup-vm old'), isFalse, reason: 'it is on the list already');
    await tap(tester, 'setup-vm work');
    await tap(tester, 'wizard-next');
    await tap(tester, 'wizard-add');
    expect(changing(), isEmpty);
    final machine = answered.single!;
    expect((machine.name, machine.vm, machine.hostKey.isNotEmpty), ('Porelo', 'work', true));
  });

  testWidgets('a VM without a Porelo is gone on with, a stopped one says why it is not', (tester) async {
    mac
      ..status['work'] = 'Running'
      ..status['off'] = 'Stopped';
    await show(tester);
    await tap(tester, 'setup-vm off');
    await tap(tester, 'wizard-next');
    expect(isAsked('lima-finding runs'), isTrue);
    expect(isAsked('wizard-next'), isFalse);
    await tap(tester, 'setup-vm work');
    await tap(tester, 'wizard-next');
    expect(isAsked('setup-vm work'), isFalse, reason: 'the next step');
    expect(changing(), isEmpty);
  });

  // Harm: a person who runs the lines themselves makes a VM nobody showed, or has no way back into the wizard.
  testWidgets('the lines can be run by the person, and the VM is then only added', (tester) async {
    String? copied;
    final before = copyToClipboard;
    copyToClipboard = (text) async => copied = text;
    addTearDown(() => copyToClipboard = before);
    await show(tester);
    await tap(tester, 'wizard-next');
    await tap(tester, 'setup-agent porelo-agent-pi');
    await tap(tester, 'wizard-next');
    expect(isAsked('setup-copy'), isFalse, reason: 'folded');
    await tap(tester, 'review-show-lines');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('setup-copy')));
      for (var i = 0; i < 100 && copied == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await World.settle(tester);
    expect(copied, contains('limactl start porelo &&'));
    expect(copied, contains('--with porelo-agent-pi'));
    expect(
      File('${home.path}/Library/Application Support/porelo/lima/porelo.yaml').readAsStringSync(),
      contains('memory: 16GiB'),
      reason: 'the first line reads it there',
    );
    expect(changing(), isEmpty, reason: 'the person runs them');
    expect(isAsked('wizard-install'), isFalse);
    mac
      ..status['porelo'] = 'Running'
      ..porelo = true
      ..isSetUp = true
      ..daemon = true;
    await tap(tester, 'setup-check-again');
    await tap(tester, 'wizard-add');
    expect(answered.single?.vm, 'porelo');
  });
}
