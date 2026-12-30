import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/svg_guard.dart';
import 'package:porelo_frontend/src/ui/draft_picture.dart';

/// A 1x1 PNG, as real bytes.
final _png = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

const _pngMagic = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

const _ns = 'xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"';

const _refusedKey = ValueKey('draft-picture-refused');
const _svgKey = ValueKey('draft-picture-svg');
const _rasterKey = ValueKey('draft-picture-raster');

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// A PNG's own statement of its size, read from its header.
(int, int) _pngSize(Uint8List png) {
  final header = ByteData.sublistView(png, 16, 24);
  return (header.getUint32(0), header.getUint32(4));
}

/// The PNG signature and a header claiming [side] by [side], with nothing after it.
Uint8List _claimedPng(int side) {
  final header = ByteData(25)
    ..setUint32(0, 13)
    ..setUint8(4, 0x49)
    ..setUint8(5, 0x48)
    ..setUint8(6, 0x44)
    ..setUint8(7, 0x52)
    ..setUint32(8, side)
    ..setUint32(12, side)
    ..setUint8(16, 8)
    ..setUint8(17, 6);
  return Uint8List.fromList([..._pngMagic, ...header.buffer.asUint8List()]);
}

void main() {
  late HttpServer server;
  final requests = <String>[];

  HttpOverrides? testHttp;

  setUpAll(() async {
    // The test binding answers every HttpClient request itself; taken away, a fetch the drawing made would arrive.
    TestWidgetsFlutterBinding.ensureInitialized();
    testHttp = HttpOverrides.current;
    HttpOverrides.global = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      requests.add('${request.method} ${request.uri}');
      request.response
        ..statusCode = HttpStatus.notFound
        ..close();
    });
  });
  tearDownAll(() async {
    HttpOverrides.global = testHttp;
    await server.close(force: true);
  });
  setUp(requests.clear);

  Future<void> show(WidgetTester tester, Widget picture) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: picture)),
      ),
    );
  }

  // Lets a real isolate, a decoder or a socket finish, which the fake clock of a widget test never does.
  Future<void> settleReally(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();
  }

  // Harm: a drawing that the host's cleaning missed runs script or tells an outside server the person looked.
  testWidgets('a hostile drawing shows its refusal in words and is never drawn', (tester) async {
    final outside = 'http://127.0.0.1:${server.port}';
    final html = base64.encode(utf8.encode('<html><script>alert(1)</script></html>'));
    final hostile = [
      '<svg $_ns><script>alert(1)</script></svg>',
      '<svg $_ns onload="alert(1)"/>',
      '<svg $_ns><image href="$outside/a.png" width="5" height="5"/></svg>',
      '<svg $_ns><image xlink:href="$outside/b.png" width="5" height="5"/></svg>',
      '<svg $_ns><rect width="5" height="5" style="fill:url($outside/c)"/></svg>',
      '<svg $_ns><rect width="5" height="5" fill="url($outside/d)"/></svg>',
      '<svg $_ns><use href="$outside/e.svg#x"/></svg>',
      '<svg $_ns><style>@import url($outside/f.css);</style></svg>',
      '<?xml-stylesheet href="$outside/g.css"?><svg $_ns/>',
      '<svg $_ns><foreignObject><img src="$outside/h.png"/></foreignObject></svg>',
      '<svg $_ns><set attributeName="href" to="$outside/i"/></svg>',
      '<svg $_ns><image href="data:image/png;base64,$html" width="5" height="5"/></svg>',
    ];

    for (final svg in hostile) {
      await show(tester, DraftPicture(kind: 'svg', bytes: _bytes(svg)));
      await settleReally(tester);

      expect(find.byKey(_refusedKey), findsOneWidget, reason: svg);
      expect(
        find.descendant(of: find.byKey(_refusedKey), matching: find.textContaining(svgRefused(_bytes(svg))!)),
        findsOneWidget,
        reason: svg,
      );
      expect(find.byKey(_svgKey), findsNothing, reason: svg);
      expect(find.byType(SvgPicture), findsNothing, reason: svg);
    }
    expect(requests, isEmpty);
  });

  // Harm: the guard is the only thing between a drawing and the network, so one rule it misses reaches outside.
  testWidgets('the pinned flutter_svg, drawing from memory, follows no outside reference', (tester) async {
    final outside = 'http://127.0.0.1:${server.port}';
    final svg = _bytes(
      '<svg $_ns width="20" height="20"><image href="$outside/x.png" width="10" height="10"/>'
      '<image xlink:href="$outside/y.png" x="10" width="10" height="10"/>'
      '<rect width="20" height="20" style="fill:url($outside/z)"/>'
      '<rect width="5" height="5" fill="green"/></svg>',
    );

    await show(tester, SvgPicture.memory(svg));
    await settleReally(tester);
    final loaded = await tester.runAsync(() => vg.loadPicture(SvgBytesLoader(svg), null));
    await settleReally(tester);

    expect(loaded!.size, const Size(20, 20), reason: 'the drawing was really read');
    loaded.picture.dispose();
    expect(tester.takeException(), isNull);
    expect(requests, isEmpty);

    // The server does see a request that is really made, so the silence above is the drawing's, not the server's.
    await tester.runAsync(() async {
      final client = HttpClient();
      try {
        await (await client.getUrl(Uri.parse('$outside/control'))).close();
      } finally {
        client.close(force: true);
      }
    });
    expect(requests, ['GET /control']);
  });

  // Harm: a raster picture the task shows never appears.
  testWidgets('a raster picture is drawn', (tester) async {
    await show(tester, DraftPicture(kind: 'png', bytes: _png, width: 1, height: 1));
    await settleReally(tester);

    expect(find.byKey(_rasterKey), findsOneWidget);
    expect(find.text('This picture cannot be read.'), findsNothing);
  });

  // Harm: a picture claiming a huge size is decoded in full and takes the window's memory.
  testWidgets('a raster picture is decoded no larger than its preview', (tester) async {
    for (final (width, height) in <(int?, int?)>[(30000, 30000), (30000, 100), (null, null)]) {
      await show(tester, DraftPicture(kind: 'png', bytes: _claimedPng(30000), width: width, height: height));
      await settleReally(tester);

      final image = tester.widget<Image>(find.byKey(_rasterKey)).image;
      expect(image, isA<ResizeImage>());
      final resized = image as ResizeImage;
      expect(resized.width, isNotNull);
      expect(resized.height, isNotNull);
      expect(resized.width!, lessThanOrEqualTo(96));
      expect(resized.height!, lessThanOrEqualTo(96));
    }
  });

  // Harm: a broken picture leaves an empty box, or an error, where the person expects to read why.
  testWidgets('a raster picture that cannot be read says so', (tester) async {
    await show(tester, DraftPicture(kind: 'png', bytes: _bytes('echo marker')));
    await settleReally(tester);

    expect(find.text('This picture cannot be read.'), findsOneWidget);
  });

  // Harm: a drawing that names no size of its own is not shown.
  testWidgets('a drawing without a width or height is drawn', (tester) async {
    await show(
      tester,
      DraftPicture(kind: 'svg', bytes: _bytes('<svg $_ns viewBox="0 0 10 10"><circle cx="5" cy="5" r="4"/></svg>')),
    );
    await settleReally(tester);

    expect(find.byKey(_svgKey), findsOneWidget);
    expect(find.byKey(_refusedKey), findsNothing);
    expect(tester.getSize(find.byKey(_svgKey)).longestSide, lessThanOrEqualTo(96));
    expect(tester.takeException(), isNull);
  });

  // Harm: a kind the window does not know throws, and the person's whole view breaks.
  testWidgets('a kind the window does not know is said in words', (tester) async {
    await show(tester, DraftPicture(kind: 'tiff', bytes: _png));

    expect(find.textContaining('tiff'), findsOneWidget);
    expect(find.byKey(_rasterKey), findsNothing);
    expect(find.byKey(_svgKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('an SVG as a PNG', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    // Harm: the PNG handed on is not of the size the task named, or not a PNG at all.
    test('takes the size it is given', () async {
      final png = await svgAsPng(
        _bytes('<svg $_ns viewBox="0 0 5 5"><rect width="5" height="5"/></svg>'),
        width: 10,
        height: 20,
      );

      expect(png.sublist(0, 8), _pngMagic);
      expect(_pngSize(png), (10, 20));
    });

    // Harm: a drawing without a named size comes out as some size of nobody's choosing.
    test('takes the drawing\'s own size when none is given', () async {
      final fromViewBox = await svgAsPng(_bytes('<svg $_ns viewBox="0 0 30 40"><rect width="5" height="5"/></svg>'));
      final fromOwn = await svgAsPng(_bytes('<svg $_ns width="12" height="7"><rect width="5" height="5"/></svg>'));

      expect(_pngSize(fromViewBox), (30, 40));
      expect(_pngSize(fromOwn), (12, 7));
    });

    // Harm: a drawing claiming a huge size takes the window's memory when it is rendered.
    test('is scaled down to the longest side the window renders', () async {
      final png = await svgAsPng(_bytes('<svg $_ns width="100000" height="50000"><rect width="5" height="5"/></svg>'));

      expect(_pngSize(png), (mostDraftSide, mostDraftSide ~/ 2));
    });

    // Harm: a hostile drawing is rendered anyway and handed to an outside program as a harmless-looking PNG.
    test('of a hostile drawing is refused before anything is drawn', () async {
      await expectLater(
        svgAsPng(_bytes('<svg $_ns onload="alert(1)"><rect width="5" height="5"/></svg>')),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', isNotEmpty)),
      );
    });
  });
}
