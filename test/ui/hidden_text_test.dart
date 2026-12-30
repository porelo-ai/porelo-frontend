import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/hidden_values.dart';
import 'package:porelo_frontend/src/ui/hidden_text.dart';
import 'package:xterm/xterm.dart';

/// Harm: a recording of the window shows a server's address, if only for one frame. Two addresses of the same length are
/// played through the same steps, and every frame has to be the same picture: then nothing of the address is in it.
void main() {
  const one = '203.0.113.10';
  const other = '198.7.100.55';

  HiddenText binding() => TestWidgetsFlutterBinding.instance as HiddenText;

  final addresses = HiddenValues()..keep([one, other]);

  setUpAll(() async {
    var sdk = Platform.environment['FLUTTER_ROOT'] ?? '';
    if (sdk.isEmpty) sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
    final font = File('$sdk/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf').readAsBytesSync();
    await (FontLoader('Real')..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  Future<Uint8List> picture(WidgetTester tester) async {
    final view = tester.binding.renderViews.first;
    // ignore: invalid_use_of_protected_member
    final layer = view.layer! as OffsetLayer;
    return (await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & const Size(800, 600));
      final bytes = await image.toByteData();
      image.dispose();
      return bytes!.buffer.asUint8List();
    }))!;
  }

  bool same(Uint8List a, Uint8List b) =>
      a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

  Widget app(Widget home) => MaterialApp(
    theme: ThemeData(fontFamily: 'Real'),
    home: Scaffold(body: home),
  );

  /// The frames of [steps] with [address].
  Future<List<Uint8List>> frames(
    WidgetTester tester,
    String address,
    Future<void> Function(String address, Future<void> Function() shot) steps,
  ) async {
    final taken = <Uint8List>[];
    await steps(address, () async => taken.add(await picture(tester)));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    return taken;
  }

  Future<void> tellsNothing(
    WidgetTester tester,
    Future<void> Function(String address, Future<void> Function() shot) steps, {
    bool on = true,
  }) async {
    addTearDown(() => binding().hiding = null);
    binding().hiding = null;
    final open = await frames(tester, one, steps);
    final openOther = await frames(tester, other, steps);
    expect(
      [for (var i = 0; i < open.length; i++) same(open[i], openOther[i])],
      contains(false),
      reason: 'the two addresses have to look different while nothing is hidden, or this test sees nothing',
    );
    if (on) binding().hiding = addresses;
    final hidden = await frames(tester, one, steps);
    if (!on) binding().hiding = null;
    final hiddenOther = await frames(tester, other, steps);
    for (var i = 0; i < hidden.length; i++) {
      expect(same(hidden[i], hiddenOther[i]), isTrue, reason: 'frame $i shows something of the address');
    }
  }

  test('the two addresses are of one length', () {
    expect(one.length, other.length);
  });

  testWidgets('a text, a span in a sentence, a tooltip and a cut text show no address', (tester) async {
    await tellsNothing(tester, (address, shot) async {
      await tester.pumpWidget(
        app(
          Column(
            children: [
              Text(address),
              Text('A long sentence about the server at $address that wraps. ' * 4),
              SelectableText('ssh root@$address'),
              SizedBox(width: 120, child: Text('ssh root@$address', maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text.rich(
                TextSpan(
                  text: 'at ',
                  children: [
                    TextSpan(
                      text: address.substring(0, 5),
                      style: const TextStyle(color: Colors.red),
                    ),
                    TextSpan(text: address.substring(5)),
                  ],
                ),
              ),
              Tooltip(message: 'Open $address', child: const Icon(Icons.abc)),
            ],
          ),
        ),
      );
      await shot();
      await tester.longPress(find.byIcon(Icons.abc));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await shot();
      }
    });
  });

  testWidgets('a text that comes with a dialog, scrolls and is made during layout shows no address', (tester) async {
    await tellsNothing(tester, (address, shot) async {
      await tester.pumpWidget(
        app(
          ListView(
            children: [
              for (var i = 0; i < 60; i++)
                RepaintBoundary(child: LayoutBuilder(builder: (context, _) => Text('$i $address'))),
            ],
          ),
        ),
      );
      await shot();
      for (var i = 0; i < 4; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -90));
        await tester.pump(const Duration(milliseconds: 16));
        await shot();
      }
      showDialog<void>(
        context: tester.element(find.byType(ListView)),
        builder: (_) => AlertDialog(content: Text('Trust $address?')),
      ).ignore();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 30));
        await shot();
      }
    });
  });

  testWidgets('a field for an address shows nothing of it from the first character on', (tester) async {
    final typed = TextEditingController();
    await tellsNothing(tester, (address, shot) async {
      typed.clear();
      await tester.pumpWidget(
        app(
          HidesFields(
            child: TextField(
              controller: typed,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(EditableText).first);
      await tester.pump();
      for (var i = 1; i <= address.length; i++) {
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: address.substring(0, i),
            selection: TextSelection.collapsed(offset: i),
          ),
        );
        await tester.pump();
        await shot();
      }
      expect(typed.text, address, reason: 'the field still holds what was typed');
      typed.selection = TextSelection(baseOffset: 0, extentOffset: address.length);
      await tester.pump();
      await shot();
    });
  });

  // A letter is drawn past the box its text is given: the "j" to the left, the "f" to the right, and any by a smoothed
  // pixel, by how the system draws letters and where between two pixels the text stands.
  testWidgets('letters that reach out of their place show nothing beside the block', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => binding().hiding = null);
    final hiding = HiddenValues()..keep(['ja.example', 'aj.example', 'example.af', 'example.fa', one, other]);
    final typed = TextEditingController();
    final node = FocusNode();
    addTearDown(typed.dispose);
    addTearDown(node.dispose);
    const style = TextStyle(fontFamily: 'Real', fontSize: 16, color: Colors.black);

    Future<Uint8List> drawn(String name, double shift, {required bool field, required bool hide}) async {
      binding().hiding = hide ? hiding : null;
      typed.text = name;
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Stack(
              children: [
                Positioned(
                  left: 10 + shift,
                  top: 10,
                  child: field
                      ? SizedBox(
                          width: 300,
                          child: HidesFields(
                            child: EditableText(
                              controller: typed,
                              focusNode: node,
                              style: style,
                              cursorColor: Colors.red,
                              backgroundCursorColor: Colors.red,
                            ),
                          ),
                        )
                      : Text('at $name now', style: style),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      return picture(tester);
    }

    final telling = <String>[];
    for (final (first, second) in [('ja.example', 'aj.example'), ('example.af', 'example.fa'), (one, other)]) {
      for (final field in [true, false]) {
        for (final shift in [0.0, 0.3, 0.5, 0.7]) {
          Future<bool> alike({required bool hide}) async => same(
            await drawn(first, shift, field: field, hide: hide),
            await drawn(second, shift, field: field, hide: hide),
          );
          expect(await alike(hide: false), isFalse, reason: 'the two look different while nothing is hidden');
          if (!await alike(hide: true)) telling.add('$first, ${field ? 'typed' : 'in a sentence'}, moved by $shift');
        }
      }
    }
    expect(telling, isEmpty);
  });

  testWidgets('what stood before hiding was switched on is hidden in the next frame', (tester) async {
    addTearDown(() => binding().hiding = null);
    final shots = <Uint8List>[];
    for (final address in [one, other]) {
      binding().hiding = null;
      await tester.pumpWidget(
        app(
          Column(
            children: [
              RepaintBoundary(child: Text(address)),
              Text(address),
            ],
          ),
        ),
      );
      await tester.pump();
      binding().hiding = addresses;
      await tester.pump();
      shots.add(await picture(tester));
    }
    expect(same(shots.first, shots.last), isTrue);
  });

  testWidgets('a text whose color fades is hidden in each frame', (tester) async {
    await tellsNothing(tester, (address, shot) async {
      for (final color in [Colors.red, Colors.blue]) {
        await tester.pumpWidget(
          app(
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 100),
              style: TextStyle(color: color, fontFamily: 'Real'),
              child: Text(address),
            ),
          ),
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 30));
          await shot();
        }
      }
    });
  });

  testWidgets('a text painted by hand is hidden whole', (tester) async {
    await tellsNothing(tester, (address, shot) async {
      await tester.pumpWidget(app(CustomPaint(size: const Size(300, 40), painter: _ByHand(address))));
      await shot();
    });
  });

  testWidgets('hiding changes nothing where nothing is hidden, a field and a terminal included', (tester) async {
    addTearDown(() => binding().hiding = null);
    final typed = TextEditingController(text: 'a long line that runs out of its field ' * 6);
    final terminal = Terminal()..write('ssh root@$one\r\nmore');
    final shots = <Uint8List>[];
    for (final on in [false, true]) {
      binding().hiding = on ? HiddenValues() : null;
      typed.selection = const TextSelection.collapsed(offset: 0);
      await tester.pumpWidget(
        app(
          Column(
            children: [
              TextField(controller: typed),
              const SelectableText('Some words to read'),
              const Text('Words', style: TextStyle(fontSize: 30)),
              SizedBox(height: 200, child: TerminalView(terminal)),
            ],
          ),
        ),
      );
      await tester.showKeyboard(find.byType(EditableText).first);
      typed.selection = const TextSelection(baseOffset: 2, extentOffset: 200);
      await tester.pumpAndSettle();
      shots.add(await picture(tester));
      typed.selection = TextSelection.collapsed(offset: typed.text.length);
      await tester.pumpAndSettle();
      shots.add(await picture(tester));
      await tester.pumpWidget(const SizedBox());
    }
    expect(same(shots[0], shots[1]), isFalse);
    expect(same(shots[0], shots[2]), isTrue, reason: 'with the selection');
    expect(same(shots[1], shots[3]), isTrue, reason: 'scrolled to its end');
  });

  testWidgets('a screen reader still gets the address', (tester) async {
    addTearDown(() => binding().hiding = null);
    final semantics = tester.ensureSemantics();
    binding().hiding = addresses;
    await tester.pumpWidget(app(const Text('at $one')));
    expect(tester.getSemantics(find.text('at $one')).label, 'at $one');
    semantics.dispose();
  });
}

class _ByHand extends CustomPainter {
  _ByHand(this.text);

  final String text;

  @override
  void paint(Canvas canvas, Size size) {
    TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(fontFamily: 'Real', color: Colors.black),
        ),
        textDirection: TextDirection.ltr,
      )
      ..layout()
      ..paint(canvas, Offset.zero);
  }

  @override
  bool shouldRepaint(_ByHand old) => old.text != text;
}
