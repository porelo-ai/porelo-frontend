import 'dart:convert';

import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart';

/// What [read] makes of an answer that says [given]: a member the contract always sends and [given] leaves out gets a
/// plain value of its type, and one that may be left out stays absent.
///
/// A task, and a push and its review, of which [given] says nothing about the protection is an ordinary one, which a
/// machine names as such: where that word is left out, it reads as weaker.
///
/// A member of [given] the contract cannot read is never mended: it throws, as it does for the window.
T said<T>(T Function(Object? document) read, [Map<String, Object?> given = const <String, Object?>{}]) {
  final sent = jsonDecode(jsonEncode(given)) as Map<String, Object?>;
  if (const {contract.Task, contract.PendingPush, contract.ReviewAnswer}.contains(T) &&
      !_ordinary.keys.any(sent.containsKey)) {
    sent.addAll(_ordinary);
  }
  while (true) {
    try {
      return read(sent);
    } on BrokenAnswer catch (broken) {
      if (!_filled(read, sent, broken.place ?? '')) rethrow;
    }
  }
}

const _ordinary = <String, Object?>{'weaker': false, 'runtime': 'standard', 'lacks': <String>[]};

/// Whether the member missing at [place] got a value with which the reading comes further.
bool _filled(Object? Function(Object?) read, Map<String, Object?> sent, String place) {
  final (holders, name) = _holdersOf(sent, place);
  for (final group in holders) {
    final without = group.where((each) => !each.containsKey(name)).toList();
    if (without.isEmpty) continue;
    for (final plain in <Object? Function()>[
      () => null,
      () => '',
      () => 0,
      () => false,
      () => <Object?>[],
      () => <String, Object?>{},
    ]) {
      for (final each in without) {
        each[name] = plain();
      }
      if (_brokenAt(read, sent) != place) return true;
    }
    for (final each in without) {
      each.remove(name);
    }
  }
  return false;
}

String? _brokenAt(Object? Function(Object?) read, Map<String, Object?> sent) {
  try {
    read(sent);
    return null;
  } on BrokenAnswer catch (broken) {
    return broken.place ?? '';
  }
}

/// The objects that may lack the last member of [place], and its name. An entry of a map is named by the map's place
/// alone, so its entries are looked at beside the map itself.
(List<List<Map<String, Object?>>>, String) _holdersOf(Map<String, Object?> sent, String place) {
  final parts = place.split('.');
  var holders = <List<Map<String, Object?>>>[
    [sent],
  ];
  for (final part in parts.take(parts.length - 1)) {
    final name = part.split('[').first;
    final places = [for (final each in RegExp(r'\[(\d+)\]').allMatches(part)) int.parse(each.group(1)!)];
    final next = <List<Map<String, Object?>>>[];
    for (final holder in holders.expand((each) => each)) {
      Object? value = holder[name];
      for (final at in places) {
        value = value is List<Object?> && at < value.length ? value[at] : null;
      }
      if (value is! Map<String, Object?>) continue;
      next
        ..add([value])
        ..add(value.values.whereType<Map<String, Object?>>().toList());
    }
    holders = next;
  }
  return (holders, parts.last);
}
