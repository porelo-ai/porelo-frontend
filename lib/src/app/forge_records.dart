import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_host/porelo_host.dart' show forgeAddress;

import '../client/models.dart' show AdapterInfo, AdapterInstance, PoreloFunction;
import '../client/porelo_client.dart' show FeatureNotSupported;
import '../wire/limit_factors.dart';
import '../wire/daemon_exception.dart';
import 'forge_connection.dart';
import 'fleet_backend.dart' show FleetBackend, offeredBy;
import 'lost_contact.dart';
import 'quiet_after_dispose.dart';
import 'window_log.dart';

/// A watched machine whose list of work was read, as [ForgeRecords] reaches it.
typedef ForgeMachine = ({String name, Object backend});

/// How a watched machine's forges stand: what was read of them, or why nothing was.
enum KeptStanding {
  /// The machine answered; its forges are the review instances of the answer, which may be none.
  read,

  /// The machine refused to list its adapters, in its words.
  unreadable,

  /// The machine's Porelo is older than its adapters, and cannot list them.
  older,

  /// Nothing was read yet, or the machine could not be reached.
  notReached,
}

/// The forges a watched machine's adapters serve, as its `Adapters` last answered, and how it stands.
@immutable
class KeptForges {
  /// Constructor taking the standing, the forges where they were read, and the words where they were not.
  const KeptForges(this.standing, {this.forges = const <KeptForge>[], this.words});

  /// How it stands.
  final KeptStanding standing;

  /// Each review instance the machine's adapters serve, only where [standing] is [KeptStanding.read].
  final List<KeptForge> forges;

  /// The machine's words or the window's, where nothing was read.
  final String? words;
}

/// A review instance one of a machine's adapters serves: the forge its tasks reach there.
@immutable
class KeptForge {
  /// Constructor taking the adapter and its instance.
  const KeptForge(this.adapter, this.instance);

  /// The adapter that serves it.
  final String adapter;

  /// The instance, as the machine named it.
  final AdapterInstance instance;

  /// The host the instance is at, lowercased, with its port where it names one; null where its address names none.
  String? get host {
    final uri = Uri.tryParse(instance.address);
    if (uri == null || uri.host.isEmpty) return null;
    return uri.hasPort ? '${uri.host.toLowerCase()}:${uri.port}' : uri.host.toLowerCase();
  }

  /// How its tasks read its comments, in words; the machine's silence is said as that, never as a reading.
  String get commentsWords => switch (instance.comments) {
    'TRUSTED' => 'comments trusted',
    'EXTENDED' => 'comments extended',
    '' => 'comments not said',
    final other => 'comments $other',
  };

  /// The review instances among [adapters]: a git instance at the same host is no forge.
  static List<KeptForge> allIn(List<AdapterInfo> adapters) => [
    for (final adapter in adapters)
      for (final instance in adapter.instances)
        if (instance.service == 'review') KeptForge(adapter.adapter, instance),
  ];
}

/// Reads which forges each watched machine's adapters serve, and how their comments are read, from its `Adapters`:
/// once for each connection to it, again on a refresh, and again a minute after it could not be read. A project file
/// on the machine names its forges, and this window writes none of them.
class ForgeRecords extends ChangeNotifier with QuietAfterDispose {
  /// Takes the person's forges and the watched machines whose list of work was read.
  ForgeRecords({required this.forges, required this.machines, this.now = DateTime.now});

  /// The person's forges.
  final ForgeConnection forges;

  /// The watched machines whose list of work was read.
  final Iterable<ForgeMachine> Function() machines;

  /// The time now.
  final DateTime Function() now;

  /// How long a machine not read is left before it is asked again.
  static const _again = Duration(minutes: 1);

  /// The connection each machine was read through: a machine answering through another connection, one restarted or
  /// upgraded among them, is read again.
  final _read = <String, Object>{};

  /// When a machine last could not be read, so it is asked again only after [_again].
  final _notDone = <String, DateTime>{};

  /// The one look each machine not read waits for, so it is read again by itself once [_again] has passed.
  final _retries = <String, Timer>{};

  /// Sets [machine]'s one retry anew, or takes it away.
  void _retry(String machine, {required bool again}) {
    _retries.remove(machine)?.cancel();
    if (again) _retries[machine] = Timer(pollEvery(_again), look);
  }

  /// The machines a call goes to now, so none is asked twice at once.
  final _asking = <String>{};

  bool _gone = false;

  /// The hosts of the forges set up here when they were last looked at.
  String? _hosts;

  /// What each watched machine last answered, by name; a machine absent here was not asked yet.
  Map<String, KeptForges> get kept => Map.unmodifiable(_kept);
  final _kept = <String, KeptForges>{};

  void _keep(String machine, KeptForges now) {
    _kept[machine] = now;
    notifyListeners();
  }

  /// Why a forge set up here is not reached from a machine, by machine and host: a machine that was read and whose
  /// adapters serve no review instance at the forge's host. Empty where every one is reached.
  Map<(String, String), String> get problems {
    final hosts = {for (final entry in forges.entries) ?keptHostOf(entry)};
    final watched = {for (final machine in machines()) machine.name};
    return {
      for (final MapEntry(key: machine, value: keeps) in _kept.entries)
        // One without a gate serves none, and that is no fault of its adapters.
        if (watched.contains(machine) &&
            keeps.standing == KeptStanding.read &&
            offeredBy(_read[machine], PoreloFunction.gate))
          for (final host in hosts)
            if (!keeps.forges.any((each) => each.host == host))
              (machine, host):
                  "$machine's adapters serve no forge at $host, so its tasks cannot reach it. A project file on "
                  '$machine names the forges its tasks reach.',
    };
  }

  @override
  void dispose() {
    _gone = true;
    for (final retry in _retries.values) {
      retry.cancel();
    }
    _retries.clear();
    super.dispose();
  }

  /// Asks every watched machine anew, so a project file changed on a machine shows after a refresh.
  void askAgain() {
    if (_gone) return;
    _read.clear();
    _notDone.clear();
    look();
  }

  /// Looks at every watched machine and reads each one not read through its connection yet.
  void look() {
    if (_gone) return;
    final watched = machines().toList();
    // What is kept only of a machine still watched.
    final gone = _kept.keys.where((name) => !watched.any((each) => each.name == name)).toList();
    for (final name in gone) {
      _kept.remove(name);
    }
    // A machine watched again later starts afresh, not behind a failure of before.
    for (final name in {..._retries.keys, ..._notDone.keys, ..._read.keys}) {
      if (watched.any((each) => each.name == name)) continue;
      _retry(name, again: false);
      _notDone.remove(name);
      _read.remove(name);
    }
    // A forge set up or removed here changes what [problems] says.
    final hosts = forges.entries.map(keptHostOf).join(' ');
    if (gone.isNotEmpty || hosts != _hosts) {
      _hosts = hosts;
      notifyListeners();
    }
    for (final machine in watched) {
      final backend = machine.backend;
      if (backend is! FleetBackend) continue;
      if (_read[machine.name] case final through? when identical(through, backend)) continue;
      if (_notDone[machine.name] case final at? when now().difference(at) < pollEvery(_again)) {
        // A clock set back since the failure has its retry come early: it waits for the rest.
        if (!(_retries[machine.name]?.isActive ?? false)) {
          _retries[machine.name] = Timer(pollEvery(_again) - now().difference(at), look);
        }
        continue;
      }
      if (!_asking.add(machine.name)) continue;
      unawaited(
        _readFrom(machine.name, backend).whenComplete(() {
          _asking.remove(machine.name);
          // The machine may answer through another connection by now: that one is read next.
          look();
        }),
      );
    }
  }

  Future<void> _readFrom(String machine, FleetBackend backend) async {
    try {
      // A machine without a gate serves no forge.
      final adapters = offeredBy(backend, PoreloFunction.gate) ? await backend.adapters() : const <AdapterInfo>[];
      if (_gone) return;
      _read[machine] = backend;
      _notDone.remove(machine);
      _retry(machine, again: false);
      _keep(machine, KeptForges(KeptStanding.read, forges: KeptForge.allIn(adapters)));
    } on FeatureNotSupported {
      if (_gone) return;
      // Nothing to read through this connection, and nothing wrong.
      _read[machine] = backend;
      _notDone.remove(machine);
      _retry(machine, again: false);
      _keep(machine, const KeptForges(KeptStanding.older));
    } on DaemonRefusal catch (refusal) {
      if (_gone) return;
      _notDone[machine] = now();
      _retry(machine, again: true);
      _keep(machine, KeptForges(KeptStanding.unreadable, words: '$machine refused to list its adapters: $refusal'));
    } on UnreadableAnswer catch (unread) {
      if (_gone) return;
      _notDone[machine] = now();
      _retry(machine, again: true);
      _keep(machine, KeptForges(KeptStanding.unreadable, words: lostContact(unread, machine)));
    } on Object catch (error) {
      if (_gone) return;
      _notDone[machine] = now();
      _retry(machine, again: true);
      windowLog.warn('The forges of $machine could not be read: $error', machine: machine);
      _keep(machine, KeptForges(KeptStanding.notReached, words: '$machine was not reached: $error'));
    }
  }
}

/// One machine's forge, as its adapters serve it.
@immutable
class KeptOn {
  /// Constructor taking the machine and the forge it serves.
  const KeptOn(this.machine, this.forge);

  /// The machine's name.
  final String machine;

  /// The forge, as the machine's adapters serve it.
  final KeptForge forge;

  /// How the machine serves it, in words: the adapter, and how its tasks read its comments.
  String get words => '$machine: ${forge.adapter}, ${forge.commentsWords}';
}

/// The host of a forge set up here, as a machine's instance names it; null where its address names none.
String? keptHostOf(ForgeEntry entry) {
  if (entry.isHost) return null;
  try {
    return forgeAddress(entry.address).toLowerCase();
  } on FormatException {
    return null;
  }
}

/// The forges the machines named in [order] serve, by host in the order first met: only a machine whose answer was
/// read has any here; one not read, unreadable or older serves none that are known.
Map<String, List<KeptOn>> forgesKeptByMachines(Map<String, KeptForges> kept, Iterable<String> order) {
  final byHost = <String, List<KeptOn>>{};
  for (final name in order) {
    final keeps = kept[name];
    if (keeps == null || keeps.standing != KeptStanding.read) continue;
    for (final forge in keeps.forges) {
      if (forge.host case final host?) byHost.putIfAbsent(host, () => <KeptOn>[]).add(KeptOn(name, forge));
    }
  }
  return byHost;
}

/// The hosts of [listed], lowercased: a forge set up here, or one only a machine declares a credential for.
Set<String> listedHosts(List<ListedForge> listed) => {
  for (final each in listed)
    if (each.entry == null) each.address.toLowerCase() else ?keptHostOf(each.entry!),
};

/// How many forges machines keep that are not already listed in [listed]: the machines' own, counted apart.
int forgesOnlyMachinesKeep(Map<String, List<KeptOn>> byHost, List<ListedForge> listed) {
  final own = listedHosts(listed);
  return byHost.keys.where((host) => !own.contains(host)).length;
}

/// The watched machines among [watched] whose forges are not known: not asked yet, not reached, unreadable or older.
List<String> machinesNotRead(Map<String, KeptForges> kept, Iterable<String> watched) => [
  for (final name in watched)
    if (kept[name]?.standing != KeptStanding.read) name,
];
