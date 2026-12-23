import 'package:flutter/foundation.dart';

import 'trace_context.dart';

/// A key a span may carry. There are no others, since a collector drops every key it does not know.
enum TraceKey {
  /// What failed, as a name: a refusal's or an error's type, never its words.
  errorType('error.type'),

  /// The method of an HTTP request.
  httpMethod('http.request.method'),

  /// The status of an HTTP answer.
  httpStatus('http.response.status_code'),

  /// The host asked, without a port or a path.
  serverAddress('server.address'),

  /// A request's path with its values left blank.
  urlTemplate('url.template'),

  /// How a call between Porelo's parts is carried.
  rpcSystem('rpc.system'),

  /// The contract a call belongs to.
  rpcService('rpc.service'),

  /// The operation called.
  rpcMethod('rpc.method'),

  /// How a call between Porelo's parts ended.
  callOutcome('porelo.call.outcome'),

  /// The action a person took.
  action('porelo.action'),

  /// The page it was taken on.
  page('porelo.window.page'),

  /// The part of Porelo a call goes to.
  target('porelo.target');

  const TraceKey(this.name);

  /// The key as it is sent.
  final String name;
}

/// Whether a span is work of the window or a call to another program.
enum TraceKind {
  /// Work of the window.
  internal,

  /// A call to another program.
  client,
}

/// A span that ended, as the sink takes it.
@immutable
class EndedSpan {
  /// Takes everything known of the span.
  const EndedSpan({
    required this.name,
    required this.kind,
    required this.context,
    required this.parent,
    required this.link,
    required this.start,
    required this.end,
    required this.attributes,
    this.machines = const {},
  });

  /// What was done.
  final String name;

  /// Whether it was a call.
  final TraceKind kind;

  /// Its trace and its own id.
  final TraceContext context;

  /// The id of the span it is part of, or null for a root.
  final String? parent;

  /// The older trace this root came out of, or null for none.
  final TraceContext? link;

  /// When it began, in UTC.
  final DateTime start;

  /// When it ended, in UTC, never before [start].
  final DateTime end;

  /// Each value a whole number, a truth value or a short name.
  final Map<TraceKey, Object> attributes;

  /// The machines it or a span in it reached, by the window's ids: for the sink to choose who is told, never sent.
  final Set<String> machines;

  /// Whether it failed.
  bool get failed => attributes.containsKey(TraceKey.errorType);
}

/// Takes each span once it ended. It must not wait: it is called where the work was done.
// One method, and still a type of its own: the window and the tests each implement it.
// ignore: one_member_abstracts
abstract interface class TraceSink {
  /// Takes [span].
  void ended(EndedSpan span);
}
