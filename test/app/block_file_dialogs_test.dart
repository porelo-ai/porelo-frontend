import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

/// A frame whose dialogs answer when the test says so.
class _Frame implements BlockFrame {
  final names = <String?>[];
  var answer = Completer<String?>();
  bool Function()? wanted;

  @override
  Future<String?> chooseFile() {
    names.add(null);
    return answer.future;
  }

  @override
  Future<String?> chooseSaveLocation(String suggestedName, {required bool Function() wanted}) {
    names.add(suggestedName);
    this.wanted = wanted;
    return answer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Matcher _refused(String name) => throwsA(isA<BlockRefusal>().having((each) => each.name, 'name', name));

void main() {
  late ShellModel shell;
  late WindowBlockHost host;
  late _Frame frame;
  const page = BlockPlace(place: 'demo');

  setUp(() {
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: FakeTunnels());
    shell = ShellModel();
    host = WindowBlockHost('b', machines: machines, shell: shell, settings: settings);
    host.frame = frame = _Frame();
    addTearDown(machines.dispose);
    addTearDown(host.dispose);
  });

  // Harm: a name from an issue's text reaches the desktop's dialog and leads the file elsewhere.
  test('a name the rule refuses opens no dialog', () async {
    host.go(page);
    for (final name in ['../a', '.profile', 'a${String.fromCharCode(0x202e)}gnp.exe']) {
      await expectLater(host.chooseSaveLocation(name), _refused('FileName'));
    }
    expect(frame.names, isEmpty);
  });

  // Harm: a block nobody looks at has the person choose a file for it.
  test('a block whose page is not on screen may not ask', () async {
    await expectLater(host.chooseFile(), _refused('NotShown'));
    host.go(page);
    shell.goTo(Section.work);
    await expectLater(host.chooseSaveLocation('a.png'), _refused('NotShown'));
    expect(frame.names, isEmpty);
  });

  // Harm: the answer meant for one ask is taken by another.
  test('a second ask is refused while the first stands, and taken after it', () async {
    host.go(page);
    final first = host.chooseFile();
    await expectLater(host.chooseFile(), _refused('DialogOpen'));
    frame.answer.complete('/tmp/a.png');
    expect(await first, '/tmp/a.png');
    frame.answer = Completer()..completeError(const BlockRefusal('DialogFailed', 'no'));
    await expectLater(host.chooseFile(), _refused('DialogFailed'));
    frame.answer = Completer()..complete('/tmp/b.png');
    expect(await host.chooseSaveLocation('b.png'), '/tmp/b.png', reason: 'a failed dialog does not close the way');
  });

  // Harm: a file chosen for a page the person left is sent, or overwritten, without them seeing it.
  test('an answer after the page was left is dropped, also when it was opened again', () async {
    host.go(page);
    final asked = host.chooseSaveLocation('a.png');
    expect(frame.wanted!(), isTrue);
    shell.goTo(Section.work);
    expect(frame.wanted!(), isFalse);
    host.go(page);
    expect(frame.wanted!(), isFalse);
    frame.answer.complete('/tmp/a.png');
    expect(await asked, isNull);
  });

  // Harm: a block the window closed has a file replaced.
  test('an answer after the window let the block go is dropped', () async {
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: FakeTunnels());
    addTearDown(machines.dispose);
    final gone = WindowBlockHost('b', machines: machines, shell: shell, settings: settings)..frame = frame;
    gone.go(page);
    final asked = gone.chooseSaveLocation('a.png');
    gone.dispose();
    expect(frame.wanted!(), isFalse);
    frame.answer.complete('/tmp/a.png');
    expect(await asked, isNull);
  });
}
