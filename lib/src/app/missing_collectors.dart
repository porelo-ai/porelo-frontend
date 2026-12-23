import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../telemetry/telemetry.dart' show TraceChoice;

/// The collectors that do not answer and have to be said to the person: with [TraceChoice.on] alone, each once per
/// start of the window.
class MissingCollectors extends ChangeNotifier {
  /// Takes the person's choice.
  MissingCollectors(this._choice);

  final ValueListenable<TraceChoice> _choice;
  final _said = <String>{};
  final _waiting = Queue<String>();

  /// [collector] does not answer: the address of this computer's, a host's by the machine's name. Called at every
  /// failed look, whatever the choice; one passed over while nothing is said is said once the choice is on.
  void missing(String collector) {
    if (_choice.value != TraceChoice.on || !_said.add(collector)) return;
    _waiting.add(collector);
    notifyListeners();
  }

  /// The next collector to say, taken off what waits; null where there is none, or traces are no longer on.
  String? takeNext() {
    if (_choice.value != TraceChoice.on) {
      // Not said after all, so each may be said once traces are on again.
      _said.removeAll(_waiting);
      _waiting.clear();
    }
    return _waiting.isEmpty ? null : _waiting.removeFirst();
  }
}
