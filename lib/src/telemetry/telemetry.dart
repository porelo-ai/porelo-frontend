import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:porelo_block/trace.dart';

/// Whether the window sends traces, durations and log lines to collectors.
enum TraceChoice {
  /// To each collector that answers, without a word where none does.
  automatic('automatic'),

  /// As [automatic], and it says once per start that a collector does not answer.
  on('on'),

  /// Nothing is recorded, sent or said.
  off('off');

  const TraceChoice(this.word);

  /// How the choice reads in the settings file and in the menu.
  final String word;
}

/// How much a sent log line matters, as OTLP numbers it.
enum SentLevel {
  /// What the window asked and was answered.
  debug(5, 'DEBUG'),

  /// What was done.
  info(9, 'INFO'),

  /// What failed.
  warn(13, 'WARN'),

  /// What the window got wrong.
  error(17, 'ERROR');

  const SentLevel(this.number, this.word);

  /// OTLP's number.
  final int number;

  /// OTLP's word.
  final String word;
}

/// A log line on its way to a collector.
@immutable
class SentLine {
  /// Takes the line's time, level, words, trace, machine and type of error.
  const SentLine({
    required this.at,
    required this.level,
    required this.words,
    this.context,
    this.machine,
    this.errorType,
  });

  /// When it was written, in UTC.
  final DateTime at;

  /// How much it matters.
  final SentLevel level;

  /// What is sent of it; whoever hands it on answers for what stands in it.
  final String words;

  /// The type of the error it tells of, or null for none; never what the error says.
  final String? errorType;

  /// The trace it was written in, or null for none.
  final TraceContext? context;

  /// The machine it is about, by its name in this window: its collector is told, and no other host's.
  final String? machine;
}

/// Takes what the window records and sends it to the collectors; it never throws and nothing waits for it.
abstract interface class Telemetry implements TraceSink {
  /// Takes a log line.
  void line(SentLine line);

  /// The collector of the host [machine] can be asked over [open], one new connection each time, until [hostWent].
  /// [open] throws where no collector is there now.
  void hostCame(String machine, Future<Socket> Function() open);

  /// The way to the collector of [machine] is gone, and what still waited for it is dropped.
  void hostWent(String machine);
}
