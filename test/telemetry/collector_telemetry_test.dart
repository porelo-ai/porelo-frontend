// The stand-in for a host's collector listens on a unix socket.
@Tags(['linux'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/src/telemetry/collector.dart';
import 'package:porelo_frontend/src/telemetry/collector_telemetry.dart';
import 'package:porelo_frontend/src/telemetry/collector_way.dart';
import 'package:porelo_frontend/src/telemetry/local_collector.dart';
import 'package:porelo_frontend/src/telemetry/otlp_json.dart';
import 'package:porelo_frontend/src/telemetry/telemetry.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';

import 'stand_in_collector.dart';

/// Waits until [done] holds.
Future<void> until(bool Function() done, {Duration within = const Duration(seconds: 20)}) async {
  final waited = Stopwatch()..start();
  while (!done()) {
    if (waited.elapsed > within) fail('it did not happen within $within');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// Longer than two rounds of sending.
Future<void> twoRounds() => Future<void>.delayed(const Duration(milliseconds: 1300));

SentLine lineAbout(String? machine, String words) =>
    SentLine(at: DateTime.utc(2030), level: SentLevel.info, words: words, machine: machine, errorType: 'Refused');

void main() {
  late ValueNotifier<TraceChoice> choice;
  late List<String> missing;
  late Directory folder;

  setUp(() {
    // A tenth of every wait: sending every 0.5 s, totals every 3 s, a look every 6 s, 1 s for a request.
    final fast = LimitFactors.parse('services=0.1,polling=0.1');
    machineLimits.local = 'here';
    for (final machine in ['here', 'alpha', 'beta']) {
      machineLimits.keep(machine, fast.line, fast);
      addTearDown(() => machineLimits.forget(machine));
    }
    addTearDown(() => machineLimits.local = null);
    choice = ValueNotifier(TraceChoice.automatic);
    missing = [];
    folder = Directory.systemTemp.createTempSync('otlp');
    addTearDown(() => folder.deleteSync(recursive: true));
  });

  CollectorTelemetry telemetry(String endpoint) {
    final made = CollectorTelemetry(
      choice: choice,
      environment: {LocalCollector.variable: endpoint},
      version: '1.2.3',
      computer: 'desk',
      missing: (collector) => missing.add(collector),
    );
    addTearDown(made.dispose);
    return made;
  }

  Future<StandInCollector> local({int port = 0, FutureOr<void> Function(HttpResponse)? answer}) async {
    final made = await StandInCollector.onLoopback(port: port, answer: answer);
    addTearDown(made.close);
    return made;
  }

  Future<(StandInCollector, Future<Socket> Function())> host(String name) async {
    final path = '${folder.path}/$name';
    final made = await StandInCollector.onSocket(path);
    addTearDown(made.close);
    return (made, () => Socket.connect(InternetAddress(path, type: InternetAddressType.unix), 0));
  }

  /// A port nobody listens on.
  Future<int> freePort() async {
    final held = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = held.port;
    await held.close();
    return port;
  }

  // Harm: a collector drops every key and measure it does not know without a word, and nobody learns what is missing.
  test('every key and measure sent stands in the common lists', () async {
    final here = await local();
    final sender = telemetry(here.endpoint);
    await until(() => identical(Trace.sink, sender));
    sender
      ..ended(aCall('machine/Info'))
      ..ended(anAction('home/open'))
      ..line(lineAbout(null, 'done'));
    await until(() => here.measures.isNotEmpty && here.lines.isNotEmpty);

    final known = File('test/telemetry/attribute-keys.txt').readAsLinesSync().toSet();
    expect(known, hasLength(greaterThan(40)));
    final keys = here.found('key').toSet();
    expect(
      keys,
      containsAll(<String>{
        for (final key in TraceKey.values) key.name,
        'service.name',
        'service.version',
        'service.instance.id',
        'host.name',
      }),
    );
    expect(keys.difference(known), isEmpty);

    final measures = {
      for (final each in here.measures)
        '${each['name']} ${each['unit']} ${each.containsKey('histogram') ? 'histogram' : 'counter'}',
    };
    expect(measures, hasLength(3));
    expect(File('test/telemetry/metric-names.txt').readAsLinesSync(), containsAll(measures));
    // Other steps than the rest of Porelo's would make the dashboards' figures wrong without a word.
    const steps = [0.005, 0.01, 0.025, 0.05, 0.075, 0.1, 0.25, 0.5, 0.75, 1, 2.5, 5, 7.5, 10, 30, 60, 300];
    expect(here.found('explicitBounds'), hasLength(greaterThanOrEqualTo(2)));
    expect(here.found('explicitBounds'), everyElement(steps));
    expect(here.asked.map((each) => each.$1).toSet(), {'/v1/traces', '/v1/logs', '/v1/metrics'});
  });

  // Harm: who runs one host reads what a person does on another, or on their own computer.
  test("a host's collector is sent what reached that host and nothing else", () async {
    final here = await local();
    final (alpha, toAlpha) = await host('alpha');
    final (beta, toBeta) = await host('beta');
    final sender = telemetry(here.endpoint)
      ..hostCame('alpha', toAlpha)
      ..hostCame('beta', toBeta);
    await until(() => identical(Trace.sink, sender));
    await twoRounds();
    sender
      ..ended(aCall('on-alpha', machines: {'alpha'}))
      ..ended(aCall('on-beta', machines: {'beta'}))
      ..ended(anAction('on-both', machines: {'alpha', 'beta'}))
      ..ended(aCall('on-none'))
      ..line(lineAbout('alpha', 'about alpha'))
      ..line(lineAbout('beta', 'about beta'))
      ..line(lineAbout(null, 'about none'));
    await until(() => [here, alpha, beta].every((each) => each.measures.isNotEmpty && each.lines.isNotEmpty));

    expect(alpha.spans, ['on-alpha', 'on-both']);
    expect(alpha.lines, ['about alpha']);
    expect(beta.spans, ['on-beta', 'on-both']);
    expect(beta.lines, ['about beta']);
    expect(here.spans, ['on-alpha', 'on-beta', 'on-both', 'on-none']);
    expect(here.lines, ['about alpha', 'about beta', 'about none']);
    String calls(StandInCollector of) =>
        '${of.measures.firstWhere((each) => each['name'] == 'porelo.window.call.duration')}';
    expect(calls(alpha), contains('count: 1,'));
    expect(calls(here), contains('count: 3,'));
  });

  // Harm: what waited for one host is handed to whatever answers under its name next.
  test('what waited for a host goes with its connection', () async {
    final here = await local();
    final (first, toFirst) = await host('first');
    final (second, toSecond) = await host('second');
    final sender = telemetry(here.endpoint)..hostCame('alpha', toFirst);
    await until(() => identical(Trace.sink, sender));
    await twoRounds();
    sender
      ..ended(aCall('waiting', machines: {'alpha'}))
      ..hostCame('alpha', toSecond);
    await twoRounds();
    sender.ended(aCall('later', machines: {'alpha'}));
    await until(() => second.spans.isNotEmpty);
    expect(second.spans, ['later']);
    expect(first.spans, isEmpty);
    sender
      ..hostWent('alpha')
      ..ended(aCall('gone', machines: {'alpha'}));
    await until(() => here.spans.contains('gone'));
    await twoRounds();
    expect(second.spans, ['later']);
  });

  // Harm: a person who starts the collector after the window never sees a trace, or is told of its absence unasked.
  test('a collector started later is found, and automatic says nothing', () async {
    final port = await freePort();
    final sender = telemetry('http://127.0.0.1:$port');
    await twoRounds();
    expect(Trace.sink, isNull, reason: 'nothing is recorded for nobody');
    final here = await local(port: port);
    await until(() => identical(Trace.sink, sender));
    sender.ended(aCall('found'));
    await until(() => here.spans.isNotEmpty);
    expect(missing, isEmpty);
  });

  // Harm: the person waits a minute to hear why no trace arrives, or is told the password their endpoint holds.
  test('on tells at once of each collector that does not answer, by a name without secrets', () async {
    final port = await freePort();
    telemetry('http://user:hidden@127.0.0.1:$port/otlp/?token=hidden#hidden')
        .hostCame('alpha', () async => throw const SocketException('none there'));
    await twoRounds();
    expect(missing, isEmpty);
    choice.value = TraceChoice.on;
    await until(() => missing.length == 2, within: const Duration(seconds: 2));
    expect(missing, unorderedEquals(['http://127.0.0.1:$port/otlp', 'alpha']));
  });

  // Harm: ssh takes every connection; a host without a collector would count as one and hold what is recorded for it.
  test('a way whose far side closes at once is no collector', () async {
    final forward = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(forward.close);
    var came = 0;
    forward.listen((each) {
      came++;
      each.destroy();
    });
    telemetry('http://127.0.0.1:${forward.port}');
    await until(() => came > 0);
    await twoRounds();
    expect(Trace.sink, isNull);
  });

  // Harm: a person who turned it off goes on being recorded, or what waited is sent once it is on again.
  test('off records nothing, drops what waits and asks nobody', () async {
    final here = await local();
    final sender = telemetry(here.endpoint);
    await until(() => identical(Trace.sink, sender));
    sender.ended(aCall('before'));
    choice.value = TraceChoice.off;
    expect(Trace.sink, isNull);
    sender
      ..ended(aCall('while off'))
      ..line(lineAbout(null, 'while off'));
    await twoRounds();
    choice.value = TraceChoice.automatic;
    await until(() => identical(Trace.sink, sender));
    sender.ended(aCall('after'));
    await until(() => here.spans.isNotEmpty);
    expect(here.spans, ['after']);
    expect(here.lines, isEmpty);
  });

  // Harm: every sending is recorded and sent again, for ever.
  test('sending makes nothing to send', () async {
    final here = await local();
    final sender = telemetry(here.endpoint);
    await until(() => identical(Trace.sink, sender));
    sender.ended(aCall('one'));
    await until(() => here.spans.isNotEmpty);
    await twoRounds();
    await twoRounds();
    expect(here.spans, ['one']);
    expect(here.lines, isEmpty);
  });

  // Harm: credentials in the address are sent, or what the window records is led on to another address.
  test('no credentials are sent and no redirect is followed', () async {
    final elsewhere = await local();
    final here = await local(
      answer: (answer) => answer
        ..statusCode = HttpStatus.seeOther
        ..headers.set(HttpHeaders.locationHeader, '${elsewhere.endpoint}/v1/traces'),
    );
    final sender = telemetry('http://user:hidden@127.0.0.1:${here.port}');
    await until(() => identical(Trace.sink, sender));
    sender.ended(aCall('one'));
    await until(() => here.spans.isNotEmpty);
    await twoRounds();
    expect('${here.headers}', isNot(anyOf(contains('authorization'), contains('hidden'))));
    expect(elsewhere.headers, isEmpty);
  });

  group('one collector', () {
    Collector collector(StandInCollector at) {
      final here = LocalCollector.of({LocalCollector.variable: at.endpoint});
      final made = Collector(
        way: CollectorWay(open: here.open, endpoint: here.endpoint!),
        window: const SendingWindow(version: '1', host: 'desk', instance: 'i'),
        looked: (_) {},
      );
      addTearDown(made.close);
      return made;
    }

    // Harm: a collector that takes a connection and never answers fills the window's memory.
    test('that never answers is asked one thing at a time, and what waits is bounded', () async {
      final never = Completer<void>();
      final here = await local(answer: (_) => never.future);
      addTearDown(never.complete);
      final asked = collector(here);
      await until(() => asked.there);
      for (var i = 0; i < 10000; i++) {
        asked.span(aCall('call-$i'));
      }
      expect(asked.waiting, Collector.mostWaiting);
      expect(asked.dropped, 10000 - Collector.batch - Collector.mostWaiting);
      await until(() => here.asked.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(here.asked, hasLength(1));
      expect(here.spans, hasLength(Collector.batch));
    });

    // Harm: one batch a collector refuses is sent for ever, and nothing after it gets through.
    test('that refuses a batch gets it once more and then never again', () async {
      final here = await local(answer: (answer) => answer.statusCode = HttpStatus.internalServerError);
      final asked = collector(here);
      await until(() => asked.there);
      asked.span(aCall('refused'));
      await until(() => asked.dropped == 1);
      await twoRounds();
      expect(here.spans, ['refused', 'refused']);
      expect(asked.waiting, 0);
    });

    // Harm: an answer without an end holds the sending, or fills the memory.
    test('whose answer has no end is still sent the next batch', () async {
      final here = await local(
        answer: (answer) => answer.addStream(
          Stream<List<int>>.periodic(const Duration(milliseconds: 1), (_) => List<int>.filled(16 * 1024, 32)),
        ),
      );
      final asked = collector(here);
      await until(() => asked.there);
      asked.span(aCall('first'));
      await until(() => here.spans.length == 1);
      asked.span(aCall('second'));
      await until(() => here.spans.contains('second'));
      expect(here.spans, ['first', 'second'], reason: 'the first one was taken');
      expect(asked.dropped, 0);
    });
  });

  // Harm: the window stays open, or a request goes on, for a collector that does not answer.
  test('disposing closes a request under way at once and sends nothing more', () async {
    final came = Completer<void>();
    final closed = Completer<void>();
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(silent.close);
    silent.listen((each) {
      each.listen(
        (_) {
          if (!came.isCompleted) came.complete();
        },
        onError: (Object _) {},
        onDone: () {
          each.destroy();
          if (came.isCompleted && !closed.isCompleted) closed.complete();
        },
      );
    });
    // The request itself may take its full time, so that only the closing can end it.
    machineLimits.keep('here', '', LimitFactors.parse('polling=0.1'));
    final sender = telemetry('http://127.0.0.1:${silent.port}');
    await until(() => identical(Trace.sink, sender));
    sender.ended(aCall('one'));
    await came.future;
    sender
      ..ended(aCall('two'))
      ..dispose();
    expect(Trace.sink, isNull);
    await closed.future.timeout(const Duration(seconds: 2));
    sender
      ..ended(aCall('three'))
      ..line(lineAbout(null, 'three'))
      ..hostCame('alpha', () => fail('nothing is asked any more'));
    await twoRounds();
  });

  // Harm: each look at such an address leaves a connection open, until the window can open none.
  test('while a connection waits for its encryption, no further one is opened', () async {
    final came = <Socket>[];
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(silent.close);
    silent.listen((each) => came.add(each..listen((_) {}, onError: (Object _) {})));
    final collector = LocalCollector.of({LocalCollector.variable: 'https://127.0.0.1:${silent.port}'});
    await expectLater(collector.open(), throwsA(isA<TimeoutException>()));
    await expectLater(collector.open(), throwsA(isA<SocketException>()));
    expect(came, hasLength(1));
    came.single.destroy();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await expectLater(collector.open(), throwsA(isA<TimeoutException>()), reason: 'the first one ended');
    expect(came, hasLength(2));
    came.last.destroy();
  });
}
