import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:porelo_block/trace.dart';

import 'collector.dart';
import 'collector_way.dart';
import 'local_collector.dart';
import 'otlp_json.dart';
import 'telemetry.dart';

/// Told that [collector] does not answer: a host's by the machine's name, this computer's own by its address.
typedef CollectorMissing = void Function(String collector);

/// Sends what the window records over OTLP: everything to this computer's collector, and to a host's own what reached
/// that host.
///
/// It is the window's [Trace.sink] only while a collector is there, so that nothing is recorded for nobody.
class CollectorTelemetry implements Telemetry {
  /// Starts at once where [choice] is not off, and follows it. [missing] is told at every look that finds
  /// no collector while the choice is on; who is told keeps it to one word per start.
  CollectorTelemetry({
    required this.choice,
    required Map<String, String> environment,
    required String version,
    required String computer,
    required this.missing,
  }) : _here = LocalCollector.of(environment),
       _window = SendingWindow(version: version, host: computer, instance: TraceContext.root().traceId) {
    choice.addListener(_chosen);
    _chosen();
  }

  /// Whether anything is sent, and whether a missing collector is told.
  final ValueListenable<TraceChoice> choice;

  /// Told that a collector does not answer.
  final CollectorMissing missing;

  final LocalCollector _here;
  final SendingWindow _window;
  final _hosts = <String, Future<Socket> Function()>{};

  /// By the host's name, and this computer's own under null.
  final _collectors = <String?, Collector>{};

  /// A collector's timers belong to no action a host happened to come in.
  final _zone = Zone.current;
  bool _disposed = false;

  /// How many records for the collector of [machine], or this computer's own for null, were dropped.
  int dropped(String? machine) => _collectors[machine]?.dropped ?? 0;

  void _chosen() {
    if (choice.value == TraceChoice.off) {
      _collectors.keys.toList().forEach(_drop);
      return _listen();
    }
    for (final machine in [null, ..._hosts.keys]) {
      if (_collectors[machine] case final standing?) {
        unawaited(standing.look());
      } else {
        _start(machine);
      }
    }
  }

  void _start(String? machine) {
    final way = machine == null
        ? CollectorWay(open: _here.open, endpoint: _here.endpoint ?? _forward)
        : CollectorWay(open: _hosts[machine]!, endpoint: _forward, machine: machine);
    _collectors[machine] = _zone.run(
      () => Collector(way: way, window: _window, looked: (collector) => _looked(machine, collector)),
    );
  }

  /// What a request over a host's forward names, where no address leads.
  static final _forward = Uri(scheme: 'http', host: 'localhost');

  void _looked(String? machine, Collector collector) {
    _listen();
    if (!collector.there && choice.value == TraceChoice.on) missing(machine ?? _here.shown);
  }

  void _drop(String? machine) => _collectors.remove(machine)?.close();

  void _listen() {
    final anyThere = _collectors.values.any((each) => each.there);
    if (anyThere && Trace.sink == null) {
      Trace.sink = this;
    } else if (!anyThere && identical(Trace.sink, this)) {
      Trace.sink = null;
    }
  }

  @override
  void ended(EndedSpan span) {
    _collectors[null]?.span(span);
    for (final machine in span.machines) {
      _collectors[machine]?.span(span);
    }
  }

  @override
  void line(SentLine line) {
    _collectors[null]?.line(line);
    if (line.machine case final machine?) _collectors[machine]?.line(line);
  }

  @override
  void hostCame(String machine, Future<Socket> Function() open) {
    if (_disposed) return;
    _drop(machine);
    _hosts[machine] = open;
    if (choice.value != TraceChoice.off) _start(machine);
    _listen();
  }

  @override
  void hostWent(String machine) {
    _hosts.remove(machine);
    _drop(machine);
    _listen();
  }

  /// Sends nothing more and closes every connection at once.
  void dispose() {
    _disposed = true;
    choice.removeListener(_chosen);
    _hosts.clear();
    _collectors.keys.toList().forEach(_drop);
    _listen();
  }
}
