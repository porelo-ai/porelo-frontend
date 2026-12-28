import 'dart:async';
import 'dart:ui' show SemanticsActionEvent;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:porelo_block/trace.dart';

import '../ui/button_names.dart';
import '../ui/hidden_text.dart';
import 'press_words.dart';

/// Opens an action of [Trace] around each press of a person: a pointer that goes down or up, a key that goes down, and
/// what a screen reader asks for. The next frame drawn after a press runs in it too, since a page it opened makes its
/// first reads there.
///
/// Without a sink of [Trace] every event goes on as it comes, and no name is worked out.
mixin PressBinding on WidgetsBinding {
  /// The kind of page the window shows, never the name of what is on it; null while there is no window.
  static String Function()? page;

  /// The zone of the newest press whose frame is still to come.
  Zone? _pressed;

  /// The zone of the frame that is being drawn.
  Zone? _drawing;

  @override
  void initInstances() {
    super.initInstances();
    // The framework sets its own handler once it was answered the same question, so this one comes after it. Every key
    // of Linux ends in this handler; what the engine makes up by itself, which nobody pressed, ends in another.
    unawaited(keyboard.syncKeyboardState().then((_) => SystemChannels.keyEvent.setMessageHandler(_onKey)));
  }

  Future<Object?> _onKey(Object? message) {
    // The framework offers no other way to hand a key on.
    // ignore: deprecated_member_use
    Future<Object?> handle() => keyEventManager.handleRawKeyMessage(message);
    return Trace.sink != null && message is Map && message['type'] == 'keydown'
        ? pressed(_focusedWord(), handle)
        : handle();
  }

  @override
  void dispatchEvent(PointerEvent event, HitTestResult? hitTestResult) {
    void dispatch() => super.dispatchEvent(event, hitTestResult);
    if (Trace.sink == null || hitTestResult == null || event is! PointerDownEvent && event is! PointerUpEvent) {
      return dispatch();
    }
    pressed(_wordAt(hitTestResult), dispatch);
  }

  @override
  void performSemanticsAction(SemanticsActionEvent action) {
    void perform() => super.performSemanticsAction(action);
    // The node it names leads to no widget.
    Trace.sink == null ? perform() : pressed(PressWords.unknown, perform);
  }

  /// Runs [body] in an action named by [word] on the page shown.
  R pressed<R>(String word, R Function() body) {
    if (Trace.sink == null) return body();
    final on = page?.call() ?? PressWords.unknown;
    final name = '$on/$word';
    return Trace.action(name, () {
      final zone = _pressed = Zone.current;
      try {
        return body();
      } finally {
        // A press that changed nothing on screen would else take the frame of a later poll for its own.
        scheduleMicrotask(() {
          if (!hasScheduledFrame && identical(_pressed, zone)) _pressed = null;
        });
      }
    }, attributes: {TraceKey.action: name, TraceKey.page: on});
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    void begin() => super.handleBeginFrame(rawTimeStamp);
    final zone = _drawing = _pressed;
    _pressed = null;
    zone == null ? begin() : zone.run(begin);
  }

  @override
  void handleDrawFrame() {
    void draw() => super.handleDrawFrame();
    final zone = _drawing;
    _drawing = null;
    zone == null ? draw() : zone.run(draw);
  }

  String _focusedWord() => _wordOf(FocusManager.instance.primaryFocus?.context);

  String _wordAt(HitTestResult hit) {
    final target = hit.path.map((each) => each.target).whereType<RenderObject>().firstOrNull;
    Element? found;
    void look(Element each) {
      if (found != null) return;
      if (each is RenderObjectElement && identical(each.renderObject, target)) {
        found = each;
      } else {
        each.visitChildren(look);
      }
    }

    if (target != null) rootElement?.visitChildren(look);
    return _wordOf(found);
  }

  /// The word of the nearest key at or above [context] that has one.
  static String _wordOf(BuildContext? context) {
    if (context == null || !context.mounted) return PressWords.unknown;
    var word = _wordOfKey(context.widget.key);
    if (word == null) {
      context.visitAncestorElements((above) => (word = _wordOfKey(above.widget.key)) == null);
    }
    return word ?? PressWords.unknown;
  }

  static String? _wordOfKey(Key? key) => key is ValueKey<String> ? PressWords.of(key.value) : null;
}

/// Runs [body], what Enter in a text field does, in an action of its own: that press comes from the system's text input
/// and passes no binding.
R onEnter<R>(R Function() body) => switch (WidgetsBinding.instance) {
  final PressBinding binding when Trace.sink != null => binding.pressed(binding._focusedWord(), body),
  _ => body(),
};

/// Runs [body], what the command [id] does, in an action named by the command: one run by a key or found by its name was
/// pressed nowhere that says which it is.
R onCommand<R>(String id, R Function() body) => switch (WidgetsBinding.instance) {
  final PressBinding binding when Trace.sink != null => binding.pressed(PressWords.of(id) ?? PressWords.unknown, body),
  _ => body(),
};

/// The window's binding.
class WindowBinding extends WidgetsFlutterBinding with PressBinding, ButtonNames, HiddenText {
  WindowBinding._();

  static WindowBinding? _made;

  /// Makes it, once.
  static void ensureInitialized() => _made ??= WindowBinding._();
}
