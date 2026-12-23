import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:porelo_block/porelo_block.dart' show BlockConnectFailure, BlockConnectRefused;

import '../telemetry/telemetry.dart';
import 'desk.dart';
import 'login_forward.dart' show cardMaster;
import 'machines.dart';
import 'service_forward.dart';
import 'tunnel.dart' show TunnelState;

/// Tells [Telemetry] of the collector of each machine of a host card while its connection is up, and lets the way to it
/// go with that connection, or once traces are off. Not on Windows, where a card's connection carries no forward.
///
/// Nothing here writes to the log, since a line about the sending would itself be sent.
class HostCollectors {
  /// Follows [_machines] from now on, until [letGo].
  HostCollectors(this._machines, this._telemetry, this._choice) {
    if (desk.isWindows) return;
    _machines.addListener(_look);
    _machines.tunnels.addListener(_look);
    _choice.addListener(_look);
    _look();
  }

  final Machines _machines;
  final Telemetry _telemetry;
  final ValueListenable<TraceChoice> _choice;
  final _came = <String, _HostWay>{};
  bool _over = false;

  void _look() {
    if (_over) return;
    final up = <String, (Machine, int)>{
      if (_choice.value != TraceChoice.off)
        for (final machine in _machines.all)
          if (_masterOf(machine) case final master?) machine.name: (machine, master),
    };
    for (final MapEntry(key: name, value: way) in _came.entries.toList()) {
      // Another entry or another master under the same name is another connection.
      if (up[name] != (way.machine, way.master)) unawaited(_drop(name));
    }
    for (final MapEntry(key: name, value: (machine, master)) in up.entries) {
      if (_came.containsKey(name)) continue;
      final way = _came[name] = _HostWay(machine, master);
      _telemetry.hostCame(name, way.open);
    }
  }

  // The pid of the master that holds [machine]'s connection; null where it has no card or its connection is not up.
  int? _masterOf(Machine machine) => switch (machine.hostCard) {
    final card? when _machines.tunnels.of(machine)?.state == TunnelState.up => cardMaster(
      card.controlSocket(machine.sshConfig),
    ),
    _ => null,
  };

  Future<void> _drop(String name) async {
    final way = _came.remove(name);
    if (way == null) return;
    _telemetry.hostWent(name);
    await way.letGo();
  }

  /// Lets every way go and follows nothing more; ends once their forwards are let go.
  Future<void> letGo() async {
    _over = true;
    _machines.removeListener(_look);
    _machines.tunnels.removeListener(_look);
    _choice.removeListener(_look);
    await Future.wait([for (final name in _came.keys.toList()) _drop(name)]);
  }
}

/// The way to one host's collector, raised once somebody asks for a connection.
class _HostWay {
  _HostWay(this.machine, this.master);

  final Machine machine;
  final int master;
  final _dropped = Completer<void>();
  Future<HeldWay>? _way;

  Future<Socket> open() async {
    if (_dropped.isCompleted) {
      throw BlockConnectRefused(
        BlockConnectFailure.unreachable,
        'unreachable',
        'The way to the collector of ${machine.name} was let go.',
      );
    }
    final raising = _way ??= forwardCollector(machine, dropped: _dropped.future);
    final HeldWay way;
    try {
      way = await raising;
    } on Object {
      // The next call asks the machine again, since its collector may be started later.
      if (identical(_way, raising)) _way = null;
      rethrow;
    }
    return way.open();
  }

  Future<void> letGo() async {
    if (!_dropped.isCompleted) _dropped.complete();
    try {
      await (await _way)?.closed();
    } on Object {
      // Nothing was raised, or its forward went before: whoever asked for it was told.
    }
  }
}
