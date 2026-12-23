import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ended_span.dart';
import 'trace_context.dart';

/// Opens spans in the trace of the action the running code works for, which it finds in the zone.
///
/// Work begun in a frame, such as a page's first read, runs in the frame's zone and not in the press's: who wants it in
/// the action keeps `Zone.current` at the press and runs it there.
abstract final class Trace {
  /// How long an action without a running span goes on.
  static const idle = Duration(seconds: 2);

  /// How long an action goes on at most, so that work which never ends does not collect in it.
  static const longest = Duration(minutes: 1);

  static TraceSink? _sink;
  static Zone _sinkZone = Zone.root;

  /// Who takes the ended spans, or null for nobody.
  static TraceSink? get sink => _sink;

  /// Without a sink nothing is recorded, and every action still going on is forgotten.
  static set sink(TraceSink? sink) {
    _sink = sink;
    // A sink's own timers and calls belong to no action.
    _sinkZone = Zone.current;
    if (sink == null) _Action.forgetAll();
  }

  static _Place? get _place => Zone.current[_Place] as _Place?;

  /// What a call made now sends along: the running span, else the root of the action going on; null for neither.
  static TraceContext? get current {
    final place = _place;
    if (_sink == null || place == null) return null;
    if (place.span case final span? when span.running) return span.context;
    return place.action.over ? null : place.action.root?.context;
  }

  /// Says that the running span, and with it every span around it, reached [machine], by the id the window gives it. The
  /// sink is told, and no other program.
  static void reaches(String machine) {
    for (TraceSpan? span = _sink == null ? null : _place?.span; span != null; span = span._around) {
      span._machines.add(machine);
    }
  }

  /// Opens an action of a person around [body]. Its root is made with its first span, so one that asks nothing leaves
  /// no trace; it ends once no span of it ran for [idle].
  static R action<R>(String name, R Function() body, {Map<TraceKey, Object> attributes = const {}}) {
    if (_sink == null) return body();
    final action = _Action(name, attributes, _Origin.press)..begin();
    return _zone(_Place(action, null)).run(body);
  }

  /// Runs [body], work nobody asked for now such as a poll or a watch, outside every action. Its spans that follow one
  /// another within [idle] stand under one root called [name].
  static R apart<R>(String name, R Function() body, {Map<TraceKey, Object> attributes = const {}}) =>
      _sink == null ? body() : _zone(_Place(_Action(name, attributes, _Origin.apart), null)).run(body);

  /// Opens a span the caller ends, in the action going on or as a root of its own. It is the running one only for what
  /// [TraceSpan.run] runs.
  static TraceSpan start(
    String name, {
    TraceKind kind = TraceKind.internal,
    Map<TraceKey, Object> attributes = const {},
  }) {
    if (_sink == null) return TraceSpan._nothing();
    final place = _place;
    if (place == null || place.action.origin == _Origin.span && place.action.over) {
      final action = _Action(name, const {}, _Origin.span);
      action
        ..begin()
        ..root = TraceSpan._(
          action,
          name,
          kind,
          attributes,
          link: place == null || place.action.forgotten ? null : place.span?.context,
        );
      return action.root!;
    }
    final action = place.action.goingOn();
    final parent = identical(action, place.action) ? place.span ?? action.rooted() : action.rooted();
    return TraceSpan._(action, name, kind, attributes, parent: parent);
  }

  /// Runs [body] in a span that ends with it, or with the future it answers; an error is recorded by its type alone and
  /// passed on.
  static R run<R>(
    String name,
    R Function() body, {
    TraceKind kind = TraceKind.internal,
    Map<TraceKey, Object> attributes = const {},
  }) {
    if (_sink == null) return body();
    final span = start(name, kind: kind, attributes: attributes);
    final R result;
    try {
      result = span.run(body);
    } on Object catch (error) {
      span.end(error: error);
      rethrow;
    }
    if (result is! Future<Object?>) {
      span.end();
      return result;
    }
    // Heard here first; the error stays unhandled in the future handed on, as it was in the body's.
    result.then<void>((_) => span.end(), onError: (Object error) => span.end(error: error));
    final handedOn = result.whenComplete(() {});
    return handedOn is R ? handedOn as R : result;
  }

  /// A zone for [place] beside the one [from] is in, never inside it: work that starts itself again would otherwise
  /// keep the zone of every earlier round.
  static Zone _zone(_Place place, {Zone? from}) {
    final here = from ?? Zone.current;
    final standing = here[_Place] as _Place?;
    final outer = standing != null && identical(standing.zone, here) ? standing.outer : here;
    place.outer = outer;
    return place.zone = outer.fork(
      specification: outer[_Place] == null ? _ticksApart : null,
      zoneValues: {_Place: place},
    );
  }

  /// The zone whose repeating timer ticks now, until its callback runs.
  static Zone? _ticking;

  /// Runs each tick of a repeating timer made in an action apart from it, else every later look would hang on the press
  /// that once started it.
  ///
  /// The callback comes bound to its zone already, so it is led elsewhere where that zone runs it.
  static final _ticksApart = ZoneSpecification(
    createPeriodicTimer: (self, parent, zone, period, tick) => parent.createPeriodicTimer(zone, period, (timer) {
      _ticking = zone;
      try {
        tick(timer);
      } finally {
        _ticking = null;
      }
    }),
    runUnary: <R, T>(Zone self, ZoneDelegate parent, Zone zone, R Function(T) body, T argument) {
      if (!identical(zone, _ticking)) return parent.runUnary(zone, body, argument);
      _ticking = null;
      final made = zone[_Place] as _Place;
      // Named for where it came from, without what says that a person did it.
      final apart = _Place(_Action('${made.action.name}/tick', const {}, _Origin.apart), null);
      return parent.runUnary(_zone(apart, from: zone), body, argument);
    },
  );
}

/// A span not yet ended, or one that records nothing where nobody listens.
final class TraceSpan {
  TraceSpan._(
    _Action this._action,
    String name,
    this._kind,
    Map<TraceKey, Object> attributes, {
    TraceSpan? parent,
    this._link,
    this._counted = true,
  }) : _name = _short(name),
       _around = parent,
       context = parent?.context?.child() ?? TraceContext.root() {
    attributes.forEach(set);
    if (_counted) _action?.spanBegan();
  }

  TraceSpan._nothing()
    : _action = null,
      _name = '',
      _kind = TraceKind.internal,
      _around = null,
      _link = null,
      _counted = false,
      _ended = true,
      context = null;

  final _Action? _action;
  final String _name;
  final TraceKind _kind;
  final TraceSpan? _around;
  final TraceContext? _link;
  final bool _counted;
  final DateTime _start = DateTime.now().toUtc();
  final _attributes = <TraceKey, Object>{};
  final _machines = <String>{};
  bool _ended = false;

  /// What a call of this span sends along, or null where nothing is recorded.
  final TraceContext? context;

  /// Whether it was not ended yet.
  bool get running => !_ended;

  /// Sets [key]. A text that is no short name, such as a sentence, is recorded as `unknown`.
  void set(TraceKey key, Object value) {
    if (_ended) return;
    _attributes[key] = switch (value) {
      int() || bool() => value,
      String() => _short(value),
      _ => 'unknown',
    };
  }

  /// Runs [body] with this span as the running one; it does not end with it.
  R run<R>(R Function() body) => switch (_action) {
    final action? => Trace._zone(_Place(action, this)).run(body),
    null => body(),
  };

  /// Ends it, once; of [error] only the type is recorded, where [TraceKey.errorType] does not say more already.
  void end({Object? error}) => _end(DateTime.now().toUtc(), error: error);

  void _end(DateTime at, {Object? error}) {
    if (_ended) return;
    if (error != null && !_attributes.containsKey(TraceKey.errorType)) {
      set(TraceKey.errorType, '${error.runtimeType}'.split('<').first);
    }
    _ended = true;
    final span = EndedSpan(
      name: _name,
      kind: _kind,
      context: context!,
      parent: _around?.context?.spanId,
      link: _link,
      start: _start,
      end: at.isBefore(_start) ? _start : at,
      attributes: Map.unmodifiable(_attributes),
      machines: Set.unmodifiable(_machines),
    );
    if (_counted) _action?.spanEnded(span.end);
    final sink = Trace._sink;
    // A sink set since knows nothing of the trace it stood in.
    if (sink == null || (_action?.forgotten ?? false)) return;
    try {
      Trace._sinkZone.run(() => sink.ended(span));
    } on Object catch (error, stack) {
      // The work the span stood around goes on.
      FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack, library: 'porelo trace'));
    }
  }

  static final _shortForm = RegExp(r'^[A-Za-z0-9._/{}:+-]{1,200}$');

  static String _short(String text) => _shortForm.hasMatch(text) ? text : 'unknown';
}

/// Where the running code stands: its action, and the span around it.
class _Place {
  _Place(this.action, this.span);

  final _Action action;
  final TraceSpan? span;

  /// The zone it is the value of, and the one that zone was forked from.
  late final Zone zone;
  late final Zone outer;
}

/// What spans of one trace come out of.
enum _Origin {
  /// A person's press.
  press,

  /// Work nobody asked for now.
  apart,

  /// A span opened outside both, which is the root itself.
  span,
}

class _Action {
  _Action(this.name, this.attributes, this.origin, {this.link, this.renewed = false});

  final String name;
  final Map<TraceKey, Object> attributes;
  final _Origin origin;
  final TraceContext? link;

  /// Whether it goes on for one that is over, so that no other press's work joins it.
  final bool renewed;

  TraceSpan? root;
  bool _over = false;
  final int _listening = _listenings;
  int _running = 0;
  DateTime? _lastEnd;
  Timer? _idle;
  Timer? _longest;
  _Action? _renewed;

  /// Whether nobody listened any longer since it began.
  bool get forgotten => _listening != _listenings;

  bool get over => _over || forgotten;

  /// How often the listening ended.
  static int _listenings = 0;

  /// The presses going on, the newest last; none stays longer than [Trace.longest].
  static final _presses = <_Action>[];

  /// Every action with a timer.
  static final _timed = <_Action>{};

  static void forgetAll() {
    _listenings++;
    for (final each in _timed) {
      each._idle?.cancel();
      each._longest?.cancel();
    }
    _timed.clear();
    _presses.clear();
  }

  void begin() {
    if (_longest != null) return;
    if (origin == _Origin.press && !renewed) _presses.add(this);
    _timed.add(this);
    _longest = _timer(Trace.longest);
    if (origin != _Origin.span) _idle = _timer(Trace.idle);
  }

  Timer _timer(Duration after) => Zone.current.createTimer(after, _finish);

  /// This action, or where it is over the one its later work belongs to: the newest press still going on, such as the
  /// one that answered a dialog, else a fresh one that links this.
  _Action goingOn() {
    if (!over) return this;
    if (origin == _Origin.press && _presses.isNotEmpty) return _presses.last;
    if (_renewed case final renewed? when !renewed.over) return renewed;
    final link = origin == _Origin.press && !forgotten ? root?.context : null;
    return _renewed = _Action(name, attributes, origin, link: link, renewed: true);
  }

  TraceSpan rooted() {
    begin();
    return root ??= TraceSpan._(this, name, TraceKind.internal, attributes, link: link, counted: false);
  }

  void spanBegan() {
    _running++;
    _idle?.cancel();
  }

  void spanEnded(DateTime at) {
    if (_lastEnd == null || at.isAfter(_lastEnd!)) _lastEnd = at;
    if (--_running > 0 || over) return;
    if (origin == _Origin.span) {
      _finish();
    } else {
      _idle = _timer(Trace.idle);
    }
  }

  void _finish() {
    if (over) return;
    _over = true;
    _idle?.cancel();
    _longest?.cancel();
    _timed.remove(this);
    _presses.remove(this);
    // A span opened by hand ends where its caller says.
    if (origin == _Origin.span) return;
    root?._end(_running > 0 ? DateTime.now().toUtc() : _lastEnd ?? DateTime.now().toUtc());
  }
}
