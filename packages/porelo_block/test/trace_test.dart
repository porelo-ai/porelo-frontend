import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_block/trace.dart';

void main() {
  /// A test on the fake clock with spans kept, which leaves nothing going on.
  void kept(String what, Future<void> Function(WidgetTester tester, KeptSpans kept) body) =>
      testWidgets(what, (tester) async {
        final kept = KeptSpans.start();
        try {
          await body(tester, kept);
        } finally {
          kept.stop();
        }
      });

  Future<void> idle(WidgetTester tester) => tester.pump(Trace.idle + const Duration(milliseconds: 1));

  // Harm: the calls of one press stand in several traces, or those of two presses in one, so neither can be followed.
  kept('the trace stays over an await, a stream event and a short timer, and differs between two actions', (
    tester,
    kept,
  ) async {
    final events = StreamController<int>();
    Trace.action('press', () {
      unawaited(() async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        Trace.start('awaited').end();
      }());
      events.stream.listen((_) => Trace.start('event').end());
      Timer(const Duration(milliseconds: 20), () => Trace.start('timed').end());
    });
    Trace.action('other', () => Trace.start('beside').end());
    await tester.pump(const Duration(milliseconds: 30));
    events.add(1);
    await tester.pump();
    await idle(tester);
    final root = kept.named('press');
    expect(root.parent, isNull);
    for (final name in ['awaited', 'event', 'timed']) {
      expect(kept.named(name).context.traceId, root.context.traceId, reason: name);
      expect(kept.named(name).parent, root.context.spanId, reason: name);
    }
    expect(kept.named('beside').context.traceId, kept.named('other').context.traceId);
    expect(kept.named('beside').context.traceId, isNot(root.context.traceId));
    await events.close();
  });

  // Harm: every later look hangs on the press that once opened the page, for as long as the window runs.
  kept('each tick of a repeating timer made in an action, and what it awaits, is a root of its own', (
    tester,
    kept,
  ) async {
    late Timer timer;
    Trace.action('press', () {
      Trace.start('asked').end();
      timer = Timer.periodic(const Duration(seconds: 1), (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        await Trace.run('look', () async {});
      });
    }, attributes: {TraceKey.action: 'press'});
    for (var n = 0; n < 2; n++) {
      // While the action still goes on, which the ticks would join.
      await tester.pump(const Duration(milliseconds: 999));
      await tester.pump(const Duration(milliseconds: 1));
    }
    await tester.pump(const Duration(milliseconds: 1));
    timer.cancel();
    await idle(tester);
    final looks = kept.spans.where((each) => each.name == 'look').toList();
    expect(looks, hasLength(2));
    final traces = {for (final each in looks) each.context.traceId, kept.named('asked').context.traceId};
    expect(traces, hasLength(3));
    final ticks = kept.spans.where((each) => each.name == 'press/tick').toList();
    expect(ticks, hasLength(2));
    expect(ticks.first.attributes, isEmpty, reason: 'no person pressed again');
  });

  // Harm: a repeating timer's error is lost, or its ticks stop.
  kept('an error in a tick is reported as without a trace, and the next tick comes', (tester, kept) async {
    var ticks = 0;
    final errors = <Object>[];
    late Timer timer;
    runZonedGuarded(
      () => Trace.action('press', () {
        timer = Timer.periodic(const Duration(seconds: 1), (_) {
          ticks++;
          throw StateError('tick');
        });
      }),
      (error, _) => errors.add(error),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    timer.cancel();
    expect(ticks, 2);
    expect(errors, hasLength(2));
  });

  // Harm: the call a dialog's answer sets off stands in the trace of the press that opened it, minutes long.
  kept('a call after a dialog belongs to the press that answered it, else to a root that links the old one', (
    tester,
    kept,
  ) async {
    final answered = Completer<void>();
    final later = Completer<void>();
    Trace.action('open', () async {
      Trace.start('before').end();
      await answered.future;
      Trace.start('after').end();
      await later.future;
      Trace.start('much-later').end();
      Trace.start('and-then').end();
    });
    await tester.pump(const Duration(minutes: 5));
    Trace.action('answer', answered.complete);
    await tester.pump();
    await idle(tester);
    expect(kept.named('after').context.traceId, kept.named('answer').context.traceId);
    expect(kept.named('after').context.traceId, isNot(kept.named('before').context.traceId));
    later.complete();
    await tester.pump();
    await idle(tester);
    final again = kept.spans.lastWhere((each) => each.name == 'open');
    expect(kept.named('much-later').parent, again.context.spanId);
    expect(kept.named('and-then').parent, again.context.spanId);
    expect(again.link?.traceId, kept.named('before').context.traceId);
  });

  // Harm: work that never pauses, or a span nobody ends, collects in one trace for ever.
  kept('an action goes on for a minute at most', (tester, kept) async {
    var on = true;
    late TraceSpan open;
    Trace.action('press', () {
      open = Trace.start('never-ended');
      void again() {
        Trace.start('chained').end();
        if (on) Timer(const Duration(seconds: 1), again);
      }

      again();
    });
    for (var n = 0; n < 90; n++) {
      await tester.pump(const Duration(seconds: 1));
    }
    on = false;
    await tester.pump(const Duration(seconds: 1));
    final first = kept.spans.firstWhere((each) => each.name == 'press').context.traceId;
    final chained = kept.spans.where((each) => each.name == 'chained').toList();
    expect(chained.first.context.traceId, first);
    expect(chained.where((each) => each.context.traceId == first).length, inInclusiveRange(59, 61));
    open.end();
    expect(kept.named('never-ended').context.traceId, first);
  });

  // Harm: a watch written as one long run collects every later call in one trace.
  kept('a span outside any action takes no new ones after a minute, and ends where its caller says', (
    tester,
    kept,
  ) async {
    final watch = Trace.start('watch');
    late Zone within;
    watch.run(() => within = Zone.current);
    within.run(() => Trace.start('soon').end());
    await tester.pump(Trace.longest);
    expect(watch.running, isTrue);
    within.run(() => Trace.start('late').end());
    watch.end();
    expect(kept.named('soon').parent, watch.context!.spanId);
    expect(kept.named('late').context.traceId, isNot(watch.context!.traceId));
    expect(kept.spans.where((each) => each.name == 'watch'), hasLength(1));
  });

  // Harm: a watch that starts itself again keeps every earlier round in memory for as long as the window runs.
  kept('work that starts itself again stands no deeper than its first round', (tester, kept) async {
    final depths = <int>[];
    void round() => Trace.apart('watch', () {
      Trace.run('look', () {
        var depth = 0;
        for (Zone? zone = Zone.current; zone != null; zone = zone.parent) {
          depth++;
        }
        depths.add(depth);
        if (depths.length < 20) Timer(const Duration(seconds: 1), round);
      });
    });
    round();
    for (var n = 0; n < 20; n++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(depths, hasLength(20));
    expect(depths.toSet(), hasLength(1));
  });

  // Harm: once traces are switched on again, spans hang on parents that were never sent.
  testWidgets('what began before the listening ended is not told to the next sink', (tester) async {
    final first = KeptSpans.start();
    late TraceSpan open;
    late Zone press;
    Trace.action('press', () {
      press = Zone.current;
      open = Trace.start('open');
    });
    final outside = Trace.start('outside');
    late Zone beside;
    outside.run(() => beside = Zone.current);
    first.stop();
    final second = KeptSpans.start();
    open.end();
    outside.end();
    press.run(() => Trace.start('after').end());
    beside.run(() => Trace.start('beside').end());
    await tester.pump(Trace.idle);
    expect(first.spans, isEmpty);
    expect([for (final each in second.spans) each.name], unorderedEquals(['after', 'beside', 'press']));
    expect(second.spans.where((each) => each.link != null), isEmpty);
    second.stop();
  });

  kept('an action that asks nothing leaves no trace, and its root spans the calls it made', (tester, kept) async {
    Trace.action('nothing', () => expect(Trace.current, isNull));
    await idle(tester);
    expect(kept.spans, isEmpty);
    Trace.action('press', () => Trace.start('call').end(), attributes: {TraceKey.page: 'work'});
    await idle(tester);
    final root = kept.named('press');
    expect(root.end, kept.named('call').end, reason: 'the idle time is no part of it');
    expect(root.attributes, {TraceKey.page: 'work'});
  });

  // Harm: a poll's call is taken for something the person did.
  kept('work apart joins no action, and its calls that follow one another stand together', (tester, kept) async {
    Trace.action('press', () {
      Trace.start('asked').end();
      Trace.apart('refresh', () {
        Trace.start('one').end();
        Trace.start('two').end();
        Timer(const Duration(seconds: 30), () {
          Trace.action('other-press', () {});
          Trace.start('three').end();
        });
      });
    });
    await tester.pump(const Duration(seconds: 30));
    await idle(tester);
    final roots = kept.spans.where((each) => each.name == 'refresh').toList();
    expect(roots, hasLength(2));
    expect(kept.named('one').parent, roots.first.context.spanId);
    expect(kept.named('two').parent, roots.first.context.spanId);
    expect(kept.named('three').parent, roots.last.context.spanId);
    expect(roots.first.context.traceId, isNot(kept.named('asked').context.traceId));
  });

  // Harm: a header names a span that is over, or the wrong one, and the other program's part hangs elsewhere.
  kept('the context is the running span, then the root of its action, then none', (tester, kept) async {
    await Trace.action('press', () async {
      final span = Trace.start('call', kind: TraceKind.client);
      expect(Trace.current, isNot(span.context), reason: 'a span held by hand runs only where it is told to');
      await span.run(() async {
        await Future<void>.value();
        expect(Trace.current, span.context);
        Trace.run('inner', () => expect(Trace.current!.traceId, span.context!.traceId));
        span.end();
        expect(Trace.current, isNot(span.context));
        expect(Trace.current!.traceId, span.context!.traceId);
      });
      expect(kept.named('inner').parent, span.context!.spanId);
    });
    final outside = Trace.start('outside');
    late Zone within;
    outside.run(() => within = Zone.current);
    outside.end();
    within.run(() {
      expect(Trace.current, isNull);
      Trace.start('late').end();
    });
    expect(kept.named('late').link, kept.named('outside').context);
    expect(kept.named('late').parent, isNull);
  });

  // Harm: what was done on one machine is told to another one's collector, or to none.
  kept('a span and those around it name the machines reached, and no other does', (tester, kept) async {
    Trace.action('press', () {
      Trace.reaches('nobody asked');
      Trace.run('outer', () {
        Trace.run('one', () => Trace.reaches('box'));
        Trace.run('two', () => Trace.reaches('host'));
        Trace.run('three', () {});
      });
      Trace.run('beside', () {});
    });
    await idle(tester);
    expect(
      {for (final each in kept.spans) each.name: each.machines},
      {
        'one': {'box'},
        'two': {'host'},
        'three': <String>{},
        'outer': {'box', 'host'},
        'beside': <String>{},
        'press': {'box', 'host'},
      },
    );
  });

  group('what the body does', () {
    // Harm: a failure is swallowed by the span around it, or told twice, or its words leave the window.
    kept('an error is recorded by its type and passed on once', (tester, kept) async {
      expect(() => Trace.run<void>('sync', () => throw StateError('secret words')), throwsStateError);
      await expectLater(Trace.run('later', () async => throw StateError('secret words')), throwsStateError);
      final uncaught = <Object>[];
      runZonedGuarded(() {
        unawaited(Trace.run('nobody-hears', () async => throw StateError('secret words')));
      }, (error, _) => uncaught.add(error));
      await tester.pump();
      expect(uncaught, hasLength(1));
      for (final name in ['sync', 'later', 'nobody-hears']) {
        expect(kept.named(name).failed, isTrue);
        expect(kept.named(name).attributes, {TraceKey.errorType: 'StateError'}, reason: name);
      }
      final named = Trace.start('refused')
        ..set(TraceKey.errorType, 'NoSuchIssue')
        ..end(error: StateError('secret words'));
      named.end();
      expect(kept.named('refused').attributes, {TraceKey.errorType: 'NoSuchIssue'});
    });

    kept('its answer keeps its type', (tester, kept) async {
      final Future<int> later = Trace.run('later', () async => 7);
      expect(await later, 7);
      expect(Trace.run('now', () => 8), 8);
      expect(await Trace.run<Future<int>>('at once', () => SynchronousFuture(9)), 9);
      expect(kept.spans.where((each) => each.failed), isEmpty);
    });
  });

  // Harm: what a person typed, or a token in an address, leaves the window in a name.
  kept('a text that is no short name is unknown', (tester, kept) async {
    Trace.start(
      'what the person typed',
      attributes: {
        TraceKey.action: 'a sentence with words',
        TraceKey.serverAddress: 'https://user:token@host/path',
        TraceKey.urlTemplate: '/boards/{board}/issues',
        TraceKey.httpStatus: 200,
        TraceKey.target: StateError('words'),
      },
    ).end();
    final span = kept.spans.single;
    expect(span.name, 'unknown');
    expect(span.attributes, {
      TraceKey.action: 'unknown',
      TraceKey.serverAddress: 'unknown',
      TraceKey.urlTemplate: '/boards/{board}/issues',
      TraceKey.httpStatus: 200,
      TraceKey.target: 'unknown',
    });
  });

  // Harm: the window behaves otherwise because it is watched, or fails with who watches it.
  testWidgets('without a sink nothing is kept, no zone is made and the body is all that runs', (tester) async {
    final here = Zone.current;
    final future = Future.value(1);
    for (final each in <Object? Function(Object? Function())>[
      (body) => Trace.action('press', body),
      (body) => Trace.apart('poll', body),
      (body) => Trace.run('call', body),
      (body) => Trace.start('held').run(body),
    ]) {
      expect(
        each(() {
          expect(Zone.current, same(here));
          expect(Trace.current, isNull);
          return future;
        }),
        same(future),
      );
    }
    expect(Trace.start('held').context, isNull);
  });

  testWidgets('a sink that fails is reported and the work goes on', (tester) async {
    Trace.sink = _Failing();
    expect(Trace.run('call', () => 5), 5);
    expect(tester.takeException(), isStateError);
    Trace.sink = null;
  });

  // Harm: the other program takes the call for one of no trace, or of a trace that does not exist.
  test('traceparent is written and read by the standard, and a malformed one or zeros are none', () {
    final root = TraceContext.root();
    expect(root.traceparent, matches(RegExp(r'^00-[0-9a-f]{32}-[0-9a-f]{16}-01$')));
    expect(TraceContext.parse(root.traceparent), root);
    expect(TraceContext.root().traceId, isNot(root.traceId));
    final trace = 'a' * 32;
    final span = 'b' * 16;
    expect(TraceContext.parse('00-$trace-$span-00')!.sampled, isFalse);
    expect(TraceContext.parse('00-$trace-$span-01', 'a=b')!.child().tracestate, 'a=b');
    expect(TraceContext.parse('00-$trace-$span-01', 'a=b\r\nX: y')!.tracestate, isNull);
    expect(TraceContext.parse('01-$trace-$span-01-more'), isNotNull, reason: 'a later version may say more');
    for (final bad in [
      null,
      '',
      '00-$trace-$span',
      '00-$trace-$span-01-more',
      'ff-$trace-$span-01',
      '00-${'A' * 32}-$span-01',
      '00-${'0' * 32}-$span-01',
      '00-$trace-${'0' * 16}-01',
      '00-$trace-$span-01\n',
      ' 00-$trace-$span-01',
    ]) {
      expect(TraceContext.parse(bad), isNull, reason: '$bad');
    }
  });
}

class _Failing implements TraceSink {
  @override
  void ended(EndedSpan span) => throw StateError('no room');
}
