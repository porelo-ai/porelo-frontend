import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show FlutterErrorDetails;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' show SingleChildRenderObjectWidget, BuildContext;

import '../app/hidden_values.dart';

/// Draws plain blocks over what a person hides, wherever the window writes it, and changes nothing else: the text itself,
/// what is copied and what a screen reader gets stay.
///
/// Each frame, between layout and painting, every text on screen is asked for what it is about to draw, and where that
/// holds something hidden, its place is noted. The canvas then leaves these places out and draws blocks instead. Done in
/// the frame that paints, so no frame shows a value first and hides it afterwards.
mixin HiddenText on RendererBinding {
  /// What is hidden, or null while nothing is.
  HiddenValues? get hiding => _hiding;
  HiddenValues? _hiding;
  set hiding(HiddenValues? hiding) {
    if (identical(hiding, _hiding)) return;
    _hiding = hiding;
    _again = true;
    ensureVisualUpdate();
  }

  /// Whether everything is painted anew, since what stands was painted under another choice.
  bool _again = false;

  /// What each paragraph of the engine leaves out, noted before it is drawn.
  Expando<_Blocks> _noted = Expando<_Blocks>();

  /// What each text was last painted with.
  Expando<List<TextRange>> _painted = Expando<List<TextRange>>();

  @override
  PipelineOwner createRootPipelineOwner() => _BeforePaint(_note);

  @override
  Canvas createCanvas(PictureRecorder recorder) {
    final canvas = super.createCanvas(recorder);
    return _hiding == null ? canvas : _HidingCanvas(canvas, (paragraph) => _noted[paragraph]);
  }

  void _note() {
    final hiding = _hiding?..gather();
    final again = _again;
    _again = false;
    if (hiding == null && !again) return;
    if (again) {
      _noted = Expando<_Blocks>();
      _painted = Expando<List<TextRange>>();
    }
    for (final view in renderViews) {
      _visit(view, hiding, again: again, whole: false);
    }
  }

  void _visit(RenderObject object, HiddenValues? hiding, {required bool again, required bool whole}) {
    if (again) object.markNeedsPaint();
    if (hiding != null && object is RenderBox && object.hasSize) {
      final span = switch (object) {
        RenderParagraph(:final text) => text,
        RenderEditable(:final text) => text,
        _ => null,
      };
      if (span != null) _noteText(object, span, hiding, whole: whole);
    }
    final under = whole || object is _RenderHidesFields;
    object.visitChildren((child) => _visit(child, hiding, again: again, whole: under));
  }

  void _noteText(RenderBox object, InlineSpan span, HiddenValues hiding, {required bool whole}) {
    final text = span.toPlainText(includeSemanticsLabels: false);
    final ranges = whole && object is RenderEditable
        ? [if (text.isNotEmpty) TextRange(start: 0, end: text.length)]
        : hiding.rangesIn(text);
    final probe = _Probe();
    // The real painting, onto nothing: the only way to the very paragraph that is drawn next.
    try {
      object.paint(_ProbeContext(probe), Offset.zero);
    } on Object catch (error, stack) {
      // Its paragraph is then one nobody noted, and is hidden whole; the frame is painted all the same.
      FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack, library: 'hiding addresses'));
    }
    for (final paragraph in probe.drawn) {
      _noted[paragraph] = _Blocks(
        ranges,
        span.style?.color ?? const Color(0xFF808080),
        whole: ranges.any((range) => range.start == 0 && range.end == text.length),
      );
    }
    if (!_same(_painted[object] ?? const [], ranges)) object.markNeedsPaint();
    _painted[object] = ranges;
  }

  static bool _same(List<TextRange> one, List<TextRange> other) =>
      one.length == other.length && Iterable<int>.generate(one.length).every((i) => one[i] == other[i]);
}

/// Hides what is typed into the fields under [child] whole, from its first character on, while something is hidden: what
/// is half typed is no value yet that could be found.
class HidesFields extends SingleChildRenderObjectWidget {
  /// Creates it.
  const HidesFields({required super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHidesFields();
}

class _RenderHidesFields extends RenderProxyBox {}

class _Blocks {
  _Blocks(this.ranges, this.color, {required this.whole});

  final List<TextRange> ranges;
  final Color color;

  /// Whether nothing of the text is shown.
  final bool whole;
}

/// The root of the pipeline owners, which runs [_before] once everything is laid out and before anything is painted.
base class _BeforePaint extends PipelineOwner {
  _BeforePaint(this._before) : super(onSemanticsUpdate: _never);

  static void _never(SemanticsUpdate _) => throw StateError('This owner has no root node.');

  final void Function() _before;

  @override
  void flushPaint() {
    _before();
    super.flushPaint();
  }
}

/// Runs what a text paints and keeps nothing of it but the paragraphs. No layer and no child is painted.
class _ProbeContext extends PaintingContext {
  _ProbeContext(this._probe) : super(ContainerLayer(), Rect.zero);

  final _Probe _probe;

  @override
  Canvas get canvas => _probe;

  @override
  void paintChild(RenderObject child, Offset offset) {}

  @override
  void addLayer(Layer layer) {}

  @override
  void pushLayer(ContainerLayer childLayer, PaintingContextCallback painter, Offset offset, {Rect? childPaintBounds}) {}

  @override
  ClipRectLayer? pushClipRect(
    bool needsCompositing,
    Offset offset,
    Rect clipRect,
    PaintingContextCallback painter, {
    Clip clipBehavior = Clip.hardEdge,
    ClipRectLayer? oldLayer,
  }) {
    painter(this, offset);
    // The layer on screen stays the one it was.
    return oldLayer;
  }

  @override
  TransformLayer? pushTransform(
    bool needsCompositing,
    Offset offset,
    Matrix4 transform,
    PaintingContextCallback painter, {
    TransformLayer? oldLayer,
  }) => oldLayer;
}

class _Probe implements Canvas {
  final drawn = <Paragraph>[];

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) => drawn.add(paragraph);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _HidingCanvas implements Canvas {
  _HidingCanvas(this._canvas, this._blocksOf);

  final Canvas _canvas;
  final _Blocks? Function(Paragraph paragraph) _blocksOf;

  /// From how many characters on a paragraph nobody noted is hidden whole: a terminal's cells are shorter.
  static const _least = 4;

  /// How far a hidden letter may reach out of its box to the side: its own overhang and the smoothed pixel at its edge.
  static const _reach = 2.0;

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) {
    final noted = _blocksOf(paragraph);
    final List<Rect> boxes;
    if (noted == null) {
      final first = paragraph.getLineBoundary(const TextPosition(offset: 0));
      if (paragraph.numberOfLines <= 1 && first.end - first.start < _least) {
        return _canvas.drawParagraph(paragraph, offset);
      }
      boxes = [for (final line in paragraph.computeLineMetrics()) _lineBox(line)];
    } else {
      if (noted.ranges.isEmpty) return _canvas.drawParagraph(paragraph, offset);
      boxes = [
        for (final range in noted.ranges)
          for (final box in paragraph.getBoxesForRange(range.start, range.end, boxHeightStyle: BoxHeightStyle.max))
            box.toRect(),
      ];
    }
    // What is hidden whole is not drawn at all: a clip lets through what reaches out of the boxes.
    if (noted != null && !noted.whole) {
      _canvas.save();
      for (final box in boxes) {
        final place = box.shift(offset);
        _canvas.clipRect(
          Rect.fromLTRB(place.left - _reach, place.top, place.right + _reach, place.bottom),
          clipOp: ClipOp.difference,
        );
      }
      _canvas.drawParagraph(paragraph, offset);
      _canvas.restore();
    }
    final paint = Paint()..color = noted?.color ?? const Color(0xFF808080);
    for (final box in boxes) {
      _canvas.drawRect(box.shift(offset).deflate(1), paint);
    }
  }

  static Rect _lineBox(LineMetrics line) =>
      Rect.fromLTWH(line.left, line.baseline - line.ascent, line.width, line.ascent + line.descent);

  @override
  void save() => _canvas.save();

  @override
  void saveLayer(Rect? bounds, Paint paint) => _canvas.saveLayer(bounds, paint);

  @override
  void restore() => _canvas.restore();

  @override
  void restoreToCount(int count) => _canvas.restoreToCount(count);

  @override
  int getSaveCount() => _canvas.getSaveCount();

  @override
  void translate(double dx, double dy) => _canvas.translate(dx, dy);

  @override
  void scale(double sx, [double? sy]) => _canvas.scale(sx, sy);

  @override
  void rotate(double radians) => _canvas.rotate(radians);

  @override
  void skew(double sx, double sy) => _canvas.skew(sx, sy);

  @override
  void transform(Float64List matrix4) => _canvas.transform(matrix4);

  @override
  Float64List getTransform() => _canvas.getTransform();

  @override
  void clipRect(Rect rect, {ClipOp clipOp = ClipOp.intersect, bool doAntiAlias = true}) =>
      _canvas.clipRect(rect, clipOp: clipOp, doAntiAlias: doAntiAlias);

  @override
  void clipRRect(RRect rrect, {bool doAntiAlias = true}) => _canvas.clipRRect(rrect, doAntiAlias: doAntiAlias);

  @override
  void clipRSuperellipse(RSuperellipse rsuperellipse, {bool doAntiAlias = true}) =>
      _canvas.clipRSuperellipse(rsuperellipse, doAntiAlias: doAntiAlias);

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) => _canvas.clipPath(path, doAntiAlias: doAntiAlias);

  @override
  Rect getLocalClipBounds() => _canvas.getLocalClipBounds();

  @override
  Rect getDestinationClipBounds() => _canvas.getDestinationClipBounds();

  @override
  void drawColor(Color color, BlendMode blendMode) => _canvas.drawColor(color, blendMode);

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => _canvas.drawLine(p1, p2, paint);

  @override
  void drawPaint(Paint paint) => _canvas.drawPaint(paint);

  @override
  void drawRect(Rect rect, Paint paint) => _canvas.drawRect(rect, paint);

  @override
  void drawRRect(RRect rrect, Paint paint) => _canvas.drawRRect(rrect, paint);

  @override
  void drawDRRect(RRect outer, RRect inner, Paint paint) => _canvas.drawDRRect(outer, inner, paint);

  @override
  void drawRSuperellipse(RSuperellipse rsuperellipse, Paint paint) => _canvas.drawRSuperellipse(rsuperellipse, paint);

  @override
  void drawOval(Rect rect, Paint paint) => _canvas.drawOval(rect, paint);

  @override
  void drawCircle(Offset c, double radius, Paint paint) => _canvas.drawCircle(c, radius, paint);

  @override
  void drawArc(Rect rect, double startAngle, double sweepAngle, bool useCenter, Paint paint) =>
      _canvas.drawArc(rect, startAngle, sweepAngle, useCenter, paint);

  @override
  void drawPath(Path path, Paint paint) => _canvas.drawPath(path, paint);

  @override
  void drawImage(Image image, Offset offset, Paint paint) => _canvas.drawImage(image, offset, paint);

  @override
  void drawImageRect(Image image, Rect src, Rect dst, Paint paint) => _canvas.drawImageRect(image, src, dst, paint);

  @override
  void drawImageNine(Image image, Rect center, Rect dst, Paint paint) =>
      _canvas.drawImageNine(image, center, dst, paint);

  @override
  void drawPicture(Picture picture) => _canvas.drawPicture(picture);

  @override
  void drawPoints(PointMode pointMode, List<Offset> points, Paint paint) =>
      _canvas.drawPoints(pointMode, points, paint);

  @override
  void drawRawPoints(PointMode pointMode, Float32List points, Paint paint) =>
      _canvas.drawRawPoints(pointMode, points, paint);

  @override
  void drawVertices(Vertices vertices, BlendMode blendMode, Paint paint) =>
      _canvas.drawVertices(vertices, blendMode, paint);

  @override
  void drawAtlas(
    Image atlas,
    List<RSTransform> transforms,
    List<Rect> rects,
    List<Color>? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) => _canvas.drawAtlas(atlas, transforms, rects, colors, blendMode, cullRect, paint);

  @override
  void drawRawAtlas(
    Image atlas,
    Float32List rstTransforms,
    Float32List rects,
    Int32List? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) => _canvas.drawRawAtlas(atlas, rstTransforms, rects, colors, blendMode, cullRect, paint);

  @override
  void drawShadow(Path path, Color color, double elevation, bool transparentOccluder) =>
      _canvas.drawShadow(path, color, elevation, transparentOccluder);
}
