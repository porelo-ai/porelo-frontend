import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';

/// A window whose page a test takes off the screen.
class _Host extends FakeBlockHost {
  var shown = true;

  @override
  BlockPlace? get place => shown ? super.place : null;

  void show(bool on) {
    shown = on;
    notifyListeners();
  }
}

Matcher _refused(String name) => throwsA(isA<BlockRefusal>().having((each) => each.name, 'name', name));

void main() {
  // Harm: a name from an issue's text writes outside the chosen folder, hides the file, or reads as another one.
  test('a name that leads elsewhere, hides the file or hides what it says may not be suggested', () {
    final hidden = [
      0x00, 0x0a, 0x1f, 0x7f, 0x9f, 0x61c, //
      for (var code = 0x200b; code <= 0x200f; code++) code,
      0x2028, 0x2029,
      for (var code = 0x202a; code <= 0x202e; code++) code,
      for (var code = 0x2066; code <= 0x206f; code++) code,
      0xad,
      0x34f,
      0x17b4,
      0x180b,
      0x2060,
      0x2063,
      0xfeff,
      0xfff9,
      0x1bca0,
      0x1d173,
      0xe0100,
      0x115f,
      0x1160,
      0x3164,
      0xffa0,
      0xe0001,
      0xe0041,
      0xe007f,
      0xd800,
      0xdc00,
    ];
    for (final code in hidden) {
      expect(whyNotFileName('a${String.fromCharCode(code)}b.txt'), isNotNull, reason: code.toRadixString(16));
    }
    for (final name in ['', '.', '..', '.bashrc', '../a', '/etc/passwd', 'a/b', r'a\b', 'C:a', 'a:b', 'ä' * 128]) {
      expect(whyNotFileName(name), isNotNull, reason: name);
    }
    for (final name in ['a.png', 'Bericht für März.pdf', 'a..b', '${'ä' * 127}b', '図.png']) {
      expect(whyNotFileName(name), isNull, reason: name);
    }
  });

  // Harm: a block's test passes on an ask the window refuses.
  test('the stand-in refuses a bad name, an ask off the page and a second ask, and offers nothing by itself', () async {
    final host = _Host();
    addTearDown(host.dispose);
    final notOffered = throwsA(isA<BlockRefusal>().having((each) => each.notOffered, 'notOffered', isTrue));
    await expectLater(host.chooseFile(), notOffered);
    await expectLater(host.chooseSaveLocation('a.png'), notOffered);

    final asked = <String>[];
    var answer = Completer<String?>();
    host
      ..choosing = ((_) async => '/tmp')
      ..choosingFile = (() => answer.future)
      ..choosingSaveLocation = (name) async {
        asked.add(name);
        return '/tmp/$name';
      };
    await expectLater(host.chooseFile(), _refused('NotShown'));
    host.go(const BlockPlace(place: 'demo'));
    await expectLater(host.chooseSaveLocation('../a'), _refused('FileName'));
    expect(asked, isEmpty);
    expect(await host.chooseSaveLocation('a.png'), '/tmp/a.png');

    final first = host.chooseFile();
    await expectLater(host.chooseSaveLocation('b.png'), _refused('DialogOpen'));
    answer.complete('/tmp/in.png');
    expect(await first, '/tmp/in.png');

    answer = Completer();
    final left = host.chooseFile();
    await expectLater(host.chooseDirectory(), _refused('DialogOpen'));
    host
      ..show(false)
      ..show(true);
    answer.complete('/tmp/late.png');
    expect(await left, isNull, reason: 'a page opened again is another visit');
  });
}
