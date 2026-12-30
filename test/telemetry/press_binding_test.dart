import 'dart:async';
import 'dart:ui' show SemanticsAction, SemanticsActionEvent;

import 'package:flutter/gestures.dart' show kDoubleTapMinTime, kDoubleTapTimeout, kLongPressTimeout, kPressTimeout;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/src/telemetry/apart.dart';
import 'package:porelo_frontend/src/telemetry/press_binding.dart';

/// Stands in for a call to a machine.
void _ask(String name) => Trace.start(name, kind: TraceKind.client).end();

/// Asks in the frame that first shows it, and again a frame later.
class _Page extends StatefulWidget {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with SingleTickerProviderStateMixin {
  late final AnimationController _runs = AnimationController(vsync: this, duration: const Duration(milliseconds: 50));

  @override
  void initState() {
    super.initState();
    _ask('first-read');
    var frames = 0;
    _runs.addListener(() {
      if (++frames == 2) _ask('later-frame');
    });
    unawaited(_runs.forward());
  }

  @override
  void dispose() {
    _runs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Text('the page');
}

void main() {
  /// A test on the fake clock with spans kept, on a page of the kind `work`.
  void kept(String what, Future<void> Function(WidgetTester tester, KeptSpans kept) body) =>
      testWidgets(what, (tester) async {
        final kept = KeptSpans.start();
        PressBinding.page = () => 'work';
        try {
          await body(tester, kept);
        } finally {
          PressBinding.page = null;
          kept.stop();
        }
      });

  Future<void> idle(WidgetTester tester) => tester.pump(Trace.idle + const Duration(milliseconds: 1));

  Future<void> show(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );
    // The first press of all draws, since it turns the focus' look from the keyboard's to the pointer's.
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
  }

  Widget opens({required Key key, bool twice = false, bool long = false, bool either = false}) => Builder(
    builder: (context) {
      void open() {
        _ask('in-the-press');
        unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _Page())));
      }

      return GestureDetector(
        key: key,
        onTap: twice || long ? null : open,
        onDoubleTap: twice
            ? open
            : either
            ? () {}
            : null,
        onLongPress: long ? open : null,
        child: const SizedBox.square(dimension: 80, child: ColoredBox(color: Colors.blue)),
      );
    },
  );

  // Harm: a page's first reads hang on nothing, so a slow page cannot be followed from the press that opened it; or
  // every later look of the page hangs on that press.
  kept('a call the opened page makes as it is first drawn stands in the tap, one of a later frame does not', (
    tester,
    kept,
  ) async {
    await show(tester, opens(key: const Key('repository porelo-secret-task')));
    await tester.tap(find.byKey(const Key('repository porelo-secret-task')));
    await tester.pump();
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await idle(tester);

    final root = kept.named('work/repository');
    expect(root.parent, isNull);
    expect(kept.named('in-the-press').context.traceId, root.context.traceId);
    expect(kept.named('first-read').context.traceId, root.context.traceId);
    expect(kept.named('later-frame').context.traceId, isNot(root.context.traceId));
  });

  // Harm: the name of a task, a machine or a person leaves the window with a press's name.
  kept('a press is named by the first word of the nearest listed key, and by nothing else', (tester, kept) async {
    for (final (key, name) in [
      ('repository porelo-secret', 'work/repository'),
      ('organization.connect/host-secret', 'work/organization.connect'),
      ('porelo-secret', 'work/unknown'),
    ]) {
      kept.spans.clear();
      await show(tester, TextButton(key: Key(key), onPressed: () => _ask('asked'), child: const Text('go')));
      await tester.tap(find.text('go'));
      await idle(tester);
      final root = kept.named(name);
      expect(root.attributes, {TraceKey.action: name, TraceKey.page: 'work'});
      expect(kept.named('asked').parent, root.context.spanId);
      expect(kept.spans.map((each) => '${each.name} ${each.attributes}').join(), isNot(contains('secret')));
    }
  });

  // Harm: a poll that draws the next frame long after a press that changed nothing is told as the person's.
  kept('a frame drawn for something else after a press that drew none is not the press', (tester, kept) async {
    final shown = ValueNotifier(false);
    addTearDown(shown.dispose);
    await show(
      tester,
      Column(
        children: [
          Listener(
            key: const Key('repository'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _ask('asked'),
            child: const SizedBox.square(dimension: 80),
          ),
          ValueListenableBuilder(valueListenable: shown, builder: (_, on, _) => on ? const _Page() : const SizedBox()),
        ],
      ),
    );
    final press = await tester.startGesture(tester.getCenter(find.byKey(const Key('repository'))));
    await press.up();
    await tester.idle();
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'the press drew nothing');
    shown.value = true;
    await tester.pump();
    await tester.pumpAndSettle();
    await idle(tester);
    expect(kept.named('first-read').parent, isNull);
  });

  // Harm: every later look at a machine hangs on the press that once began to watch it.
  kept('a poll that sets itself again is apart from the press that started it', (tester, kept) async {
    Timer? next;
    void poll() {
      _ask('poll');
      next = Timer(const Duration(milliseconds: 500), apart('refresh', poll));
    }

    await show(
      tester,
      TextButton(
        key: const Key('repository'),
        onPressed: () {
          _ask('asked');
          next = Timer(const Duration(milliseconds: 500), apart('refresh', poll));
        },
        child: const Text('go'),
      ),
    );
    await tester.tap(find.text('go'));
    // While the press still goes on, which the poll would join.
    await tester.pump(const Duration(milliseconds: 600));
    next!.cancel();
    await idle(tester);
    expect(kept.named('poll').parent, kept.named('refresh').context.spanId);
    expect(kept.named('poll').context.traceId, isNot(kept.named('asked').context.traceId));
  });

  // Harm: what a person starts with the keyboard cannot be followed, or the key typed is told with it.
  kept('a key pressed opens an action named by what has the focus, never by the key', (tester, kept) async {
    await show(
      tester,
      Focus(
        key: const Key('repository porelo-secret'),
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent) _ask('asked');
          return KeyEventResult.handled;
        },
        child: const Text('here'),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await idle(tester);
    expect(kept.spans.map((each) => each.name), ['asked', 'work/repository']);
    expect(kept.named('asked').parent, kept.named('work/repository').context.spanId);
  });

  // Harm: what Enter in a text field starts cannot be followed, since that press passes no key event.
  kept('Enter in a text field opens an action named by the field', (tester, kept) async {
    await show(
      tester,
      TextField(key: const Key('command-query'), autofocus: true, onSubmitted: (_) => onEnter(() => _ask('asked'))),
    );
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await idle(tester);
    expect(kept.named('asked').parent, kept.named('work/command-query').context.spanId);
  });

  // Harm: what a person does through a screen reader cannot be followed.
  kept('an action a screen reader asks for opens one too', (tester, kept) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      TextButton(key: const Key('repository'), onPressed: () => _ask('asked'), child: const Text('go')),
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.tap,
        viewId: tester.view.viewId,
        nodeId: tester.getSemantics(find.text('go')).id,
      ),
    );
    await idle(tester);
    expect(kept.named('asked').parent, kept.named('work/unknown').context.spanId);
    semantics.dispose();
  });

  // Harm: a command run by a key or from the finder is told as the page's press and not as itself; or it takes what its
  // id carries along.
  kept('a command run without its own button is named by its id', (tester, kept) async {
    onCommand('organization.connect/host-secret', () => _ask('asked'));
    await idle(tester);
    expect(kept.spans.map((each) => each.name), ['asked', 'work/organization.connect']);
  });

  // A double tap fires as its second press comes up, so the page it opens is drawn in that press. A long press and a
  // single tap beside a double one fire from a timer of the press: what they ask at once stands in it, the page they
  // open does not, as the press gave its one frame away before.
  for (final (what, inThePress) in [('double tap', true), ('long press', false), ('tap beside a double one', false)]) {
    kept('a $what asks in its press, and the page it opens ${inThePress ? 'too' : 'does not'}', (tester, kept) async {
      final twice = what == 'double tap';
      final long = what == 'long press';
      await show(tester, opens(key: const Key('repository'), twice: twice, long: long, either: !twice && !long));
      final target = tester.getCenter(find.byKey(const Key('repository')));
      if (twice) {
        await tester.tapAt(target);
        await tester.pump(kDoubleTapMinTime);
      }
      final press = await tester.startGesture(target);
      await tester.idle();
      await tester.pump();
      if (long) await tester.pump(kLongPressTimeout + kPressTimeout);
      await press.up();
      await tester.idle();
      await tester.pump();
      if (!twice) await tester.pump(kDoubleTapTimeout);
      await tester.pumpAndSettle();
      await idle(tester);
      expect(kept.named('in-the-press').parent, isNotNull);
      final roots = {
        for (final each in kept.spans)
          if (each.parent == null) each.context.traceId: each.name,
      };
      expect(roots[kept.named('in-the-press').context.traceId], 'work/repository');
      expect(kept.named('first-read').context.traceId == kept.named('in-the-press').context.traceId, inThePress);
    });
  }

  // Harm: a window nobody measures works out names for every press.
  testWidgets('without a sink no page is asked for and no action opened', (tester) async {
    var asked = 0;
    PressBinding.page = () {
      asked++;
      return 'work';
    };
    TraceContext? current;
    await show(
      tester,
      Listener(
        key: const Key('repository'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => current = Trace.current,
        child: const SizedBox.square(dimension: 80),
      ),
    );
    await tester.tap(find.byKey(const Key('repository')));
    expect(current, isNull);
    expect((tester.binding as PressBinding).pressed('repository', () => Zone.current), same(Zone.current));
    expect(asked, 0);
    PressBinding.page = null;
  });
}
