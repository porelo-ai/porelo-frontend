import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// Gives what is under it a trackpad's scrolling as turns of the mouse wheel, every pixel of it.
///
/// **A wheel can arrive as a trackpad.** macOS marks the scrolling of a trackpad, of a fine wheel and of some remote
/// desktops as a gesture, which Flutter hands on as pan and zoom events, never as a wheel. A list takes such a gesture
/// only once it is longer than a finger's slip, so a wheel whose every notch is a short gesture of its own scrolls
/// nothing. Here the gesture is taken at its start, no scrolling around it takes it as well, and each of its moves goes
/// where the wheel's would: to the program in a terminal, or to the list under the pointer.
class TrackpadAsWheel extends StatefulWidget {
  /// Constructor taking what is scrolled.
  const TrackpadAsWheel({required this.child, super.key});

  /// What is scrolled.
  final Widget child;

  @override
  State<TrackpadAsWheel> createState() => _TrackpadAsWheelState();
}

class _TrackpadAsWheelState extends State<TrackpadAsWheel> with SingleTickerProviderStateMixin {
  /// How much of its speed a scroll keeps each second after the fingers left, as Flutter's own lists on a Mac.
  static const double _drag = 0.135;

  late final AnimationController _after = AnimationController.unbounded(vsync: this)..addListener(_goOn);

  Offset _at = Offset.zero;
  int _view = 0;

  /// Where the scrolling after the gesture last was.
  double _was = 0;

  @override
  void dispose() {
    _after.dispose();
    super.dispose();
  }

  void _start(PointerPanZoomStartEvent event) {
    _after.stop();
    _at = event.position;
    _view = event.viewId;
  }

  /// Fingers moving down pull older lines into view, which is the wheel turned up.
  void _turn(double down) {
    if (down == 0) return;
    GestureBinding.instance.handlePointerEvent(
      PointerScrollEvent(viewId: _view, kind: PointerDeviceKind.trackpad, position: _at, scrollDelta: Offset(0, -down)),
    );
  }

  void _end(double panned, double speed) {
    if (panned.abs() <= kTouchSlop || speed.abs() < kMinFlingVelocity) return;
    _was = 0;
    _after.value = 0;
    _after.animateWith(FrictionSimulation(_drag, 0, speed.clamp(-kMaxFlingVelocity, kMaxFlingVelocity)));
  }

  void _goOn() {
    final now = _after.value;
    final moved = now - _was;
    _was = now;
    if (_after.isAnimating) _turn(moved);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _after.stop(),
    onPointerSignal: (event) {
      if (event is PointerScrollInertiaCancelEvent) _after.stop();
    },
    child: RawGestureDetector(
      excludeFromSemantics: true,
      gestures: <Type, GestureRecognizerFactory>{
        _TrackpadScroll: GestureRecognizerFactoryWithHandlers<_TrackpadScroll>(
          _TrackpadScroll.new,
          (scroll) => scroll
            ..onStart = _start
            ..onMove = _turn
            ..onEnd = _end,
        ),
      },
      child: widget.child,
    ),
  );
}

/// Takes a trackpad's gesture at its start, before anything that waits for it to be long enough.
class _TrackpadScroll extends OneSequenceGestureRecognizer {
  _TrackpadScroll() : super(supportedDevices: const <PointerDeviceKind>{PointerDeviceKind.trackpad});

  /// Told of the gesture's start.
  void Function(PointerPanZoomStartEvent event)? onStart;

  /// Told how far down the fingers moved.
  void Function(double down)? onMove;

  /// Told how far down they moved in all, and how fast at the end.
  void Function(double panned, double speed)? onEnd;

  VelocityTracker? _speed;
  double _panned = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {}

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted);
    _panned = 0;
    _speed = VelocityTracker.withKind(PointerDeviceKind.trackpad)..addPosition(event.timeStamp, Offset.zero);
    onStart?.call(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerPanZoomUpdateEvent) {
      _speed?.addPosition(event.timeStamp, event.pan);
      final moved = event.pan.dy - _panned;
      _panned = event.pan.dy;
      onMove?.call(moved);
    } else if (event is PointerPanZoomEndEvent) {
      onEnd?.call(_panned, _speed?.getVelocity().pixelsPerSecond.dy ?? 0);
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) => _speed = null;

  @override
  String get debugDescription => 'trackpad as wheel';
}
