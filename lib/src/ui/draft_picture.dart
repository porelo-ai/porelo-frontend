import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../app/svg_guard.dart';

/// The longest side, in pixels, of a PNG rendered from an SVG.
const mostDraftSide = 4096;

// Without a size of its own a drawing is rendered at this side.
const _fallbackSide = 1024;

const _rasterKinds = {'png', 'jpeg', 'webp', 'gif'};

/// A task's picture, drawn in a box of [extent]: a raster decoded no larger than the box, an SVG only once
/// [svgRefused] lets it through, and anything else as words.
class DraftPicture extends StatelessWidget {
  /// A picture of [kind] from [bytes].
  const DraftPicture({required this.kind, required this.bytes, this.width, this.height, this.extent = 96, super.key});

  /// png, jpeg, webp, gif or svg.
  final String kind;

  /// The picture's bytes.
  final Uint8List bytes;

  /// The width the daemon named, if it did.
  final int? width;

  /// The height the daemon named, if it did.
  final int? height;

  /// The side of the preview box, in logical pixels.
  final double extent;

  @override
  Widget build(BuildContext context) {
    if (_rasterKinds.contains(kind)) return _raster(context);
    if (kind == 'svg') return _drawing();
    return _words('A picture of kind "$kind" cannot be shown here.');
  }

  Widget _raster(BuildContext context) {
    final side = math.max(1, (extent * MediaQuery.devicePixelRatioOf(context)).ceil());
    // Both bounds with the fit policy keep the proportions, whatever size the bytes claim, so nothing larger than the
    // box is ever decoded.
    return SizedBox.square(
      dimension: extent,
      child: Image(
        key: const ValueKey('draft-picture-raster'),
        image: ResizeImage(MemoryImage(bytes), width: side, height: side, policy: ResizeImagePolicy.fit),
        fit: BoxFit.contain,
        errorBuilder: (context, error, stack) => _words('This picture cannot be read.'),
      ),
    );
  }

  Widget _drawing() {
    final refusal = _refusalOf(bytes);
    if (refusal != null) return _words(refusal, key: const ValueKey('draft-picture-refused'));
    return SizedBox.square(
      dimension: extent,
      child: SvgPicture.memory(
        bytes,
        key: const ValueKey('draft-picture-svg'),
        width: extent,
        height: extent,
        errorBuilder: (context, error, stack) => _words('This drawing cannot be read.'),
      ),
    );
  }

  Widget _words(String words, {Key? key}) =>
      SizedBox(key: key, width: math.max(extent, 160), child: Text(words, softWrap: true));
}

// The guard's verdict on each drawing's bytes, so a list that rebuilds parses each drawing once.
final _verdicts = Expando<({String? refusal})>();

String? _refusalOf(Uint8List bytes) => (_verdicts[bytes] ??= (refusal: svgRefused(bytes))).refusal;

/// A PNG rendered inside the window from [svg], so an SVG never reaches an outside program.
///
/// It takes [width] and [height] when given, else the drawing's own size, else a square of 1024, scaled down so neither
/// side exceeds [mostDraftSide]. Throws a [FormatException] carrying the refusal when [svgRefused] refuses the drawing.
Future<Uint8List> svgAsPng(Uint8List svg, {int? width, int? height}) async {
  final refusal = svgRefused(svg);
  if (refusal != null) throw FormatException(refusal);
  final info = await vg.loadPicture(SvgBytesLoader(svg), null);
  ui.Image? image;
  try {
    final own = info.size;
    final named = _pngSize(width, height, own);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    if (!own.isEmpty) canvas.scale(named.width / own.width, named.height / own.height);
    canvas.drawPicture(info.picture);
    final scene = recorder.endRecording();
    try {
      image = await scene.toImage(named.width.round(), named.height.round());
    } finally {
      scene.dispose();
    }
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('The drawing could not be encoded as a PNG.');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    info.picture.dispose();
    image?.dispose();
  }
}

Size _pngSize(int? width, int? height, Size own) {
  final w = (width != null && width > 0) ? width.toDouble() : null;
  final h = (height != null && height > 0) ? height.toDouble() : null;
  var size = switch ((w, h)) {
    (final double w, final double h) => Size(w, h),
    (final double w, null) => own.isEmpty ? Size.square(w) : Size(w, w * own.height / own.width),
    (null, final double h) => own.isEmpty ? Size.square(h) : Size(h * own.width / own.height, h),
    _ => own.isEmpty ? const Size.square(_fallbackSide * 1.0) : own,
  };
  final longest = size.longestSide;
  if (longest > mostDraftSide) size = size * (mostDraftSide / longest);
  return Size(math.max(1, size.width.roundToDouble()), math.max(1, size.height.roundToDouble()));
}
